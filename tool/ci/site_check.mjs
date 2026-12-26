// Checks that a host serves the site the way the game and the search engines
// need it:
//   node tool/ci/site_check.mjs https://pastragame.com
// Every address must answer by itself (no redirect: the site map and the
// canonical links name these addresses) with the right kind of content.

const base = (process.argv[2] ?? '').replace(/\/$/, '');
if (!/^https?:\/\//.test(base)) {
  console.error('usage: node tool/ci/site_check.mjs <address of the site>');
  process.exit(2);
}

const html = 'text/html';
const pages = [
  ['/', html, '<title>Pastra'],
  ['/rules.html', html, 'How to play Pastra'],
  ['/rules-el.html', html, 'Πώς παίζεται η Πάστρα'],
  ['/about.html', html, 'About Pastra'],
  ['/about-el.html', html, 'Σχετικά με την Πάστρα'],
  ['/privacy.html', html, 'Privacy'],
  ['/pages.css', 'text/css', '@font-face'],
  ['/robots.txt', 'text/plain', 'Sitemap: https://pastragame.com/sitemap.xml'],
  ['/ads.txt', 'text/plain', 'google.com, pub-'],
  ['/ads.js', 'javascript', 'pastraAds'],
  ['/sitemap.xml', 'xml', 'https://pastragame.com/rules-el.html'],
  ['/manifest.json', 'json', 'Pastra'],
  ['/flutter_bootstrap.js', 'javascript', 'flutter'],
  ['/main.dart.js', 'javascript'],
  ['/main.dart.wasm', 'application/wasm'],
  ['/canvaskit/skwasm.wasm', 'application/wasm'],
  ['/assets/assets/fonts/Outfit-Medium.ttf', 'font'],
  ['/og-image.jpg', 'image/jpeg'],
  ['/preview/', html, '<title>Pastra'],
  ['/preview/main.dart.js', 'javascript'],
];
// The work in progress stays out of the search engines.
const hidden = ['/preview/', '/preview/shots/'];

const problems = [];
await Promise.all([
  ...pages.map(async ([path, type, text]) => {
    const r = await fetch(base + path, { redirect: 'manual' });
    const kind = r.headers.get('content-type') ?? '';
    if (r.status !== 200) problems.push(`${path}: ${r.status} ${r.headers.get('location') ?? ''}`);
    else if (!kind.includes(type)) problems.push(`${path}: is "${kind}", not ${type}`);
    else if (text && !(await r.text()).includes(text)) problems.push(`${path}: "${text}" is missing`);
  }),
  ...hidden.map(async (path) => {
    const r = await fetch(base + path, { redirect: 'manual' });
    if (r.status === 404 && path !== '/preview/') return; // the pictures are optional
    const noindex = /noindex/.test(r.headers.get('x-robots-tag') ?? '') || /name="robots"[^>]*noindex/.test(await r.text());
    if (!noindex) problems.push(`${path}: search engines may list it`);
  }),
  (async () => {
    // The trial address on workers.dev stays out too, the real one must not.
    const r = await fetch(`${base}/`, { redirect: 'manual' });
    const noindex = /noindex/.test(r.headers.get('x-robots-tag') ?? '');
    const trial = new URL(base).hostname.endsWith('.workers.dev');
    if (noindex !== trial) problems.push(`/: search engines ${noindex ? 'are kept out' : 'may list it'}`);
  })(),
  (async () => {
    const r = await fetch(`${base}/no-such-page.html`, { redirect: 'manual' });
    if (r.status !== 404) problems.push(`/no-such-page.html: ${r.status}, not 404`);
  })(),
]);

for (const p of problems.sort()) console.error(`- ${p}`);
console.log(problems.length ? `${base}: ${problems.length} problem(s)` : `${base}: all ${pages.length} addresses are right`);
process.exit(problems.length ? 1 : 0);
