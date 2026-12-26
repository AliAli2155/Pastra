// Tests web/ads.js with a made-up page and a made-up Google:
//   node tool/ci/ads_test.mjs
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';

const source = readFileSync(new URL('../../web/ads.js', import.meta.url), 'utf8');

/** Runs ads.js on a page. `change` rewrites its settings first. */
function page(change = (s) => s, { path = '/', places = [] } = {}) {
  const scripts = [], pushed = [], held = [];
  const element = (tag) => ({ tag, dataset: {}, style: {}, children: [], attributes: {},
    setAttribute(k, v) { this.attributes[k] = v; }, appendChild(c) { this.children.push(c); } });
  const boxes = places.map((name) => Object.assign(element('div'), { dataset: { ad: name } }));
  const window = {
    location: { pathname: path }, setTimeout, clearTimeout,
    adsbygoogle: { push: (o) => pushed.push(o) },
    pastraSfx: { hold: (on) => held.push(on) },
    document: { createElement: element, head: { appendChild: (s) => scripts.push(s) }, querySelectorAll: () => boxes },
  };
  window.window = window;
  vm.runInNewContext(change(source), window);
  return { window, scripts, pushed, held, boxes };
}
const swap = (s, from, to) => { assert.ok(s.includes(from), `ads.js has no "${from}"`); return s.replace(from, to); };
const on = (s) => swap(s, 'var on = false;', 'var on = true;');
const games = (s) => swap(on(s), 'var games = false;', 'var games = true;');
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

const tests = {
  'switched off, nothing is loaded and the game sees no ads'() {
    const p = page((s) => s.replace('var on = true;', 'var on = false;'), { places: ['rules'] });
    assert.equal(p.scripts.length + p.pushed.length + p.boxes[0].children.length, 0);
    assert.equal(p.window.pastraAds, undefined);
  },
  'the preview never has ads'() {
    const p = page(games, { path: '/preview/', places: ['rules'] });
    assert.equal(p.scripts.length + p.pushed.length, 0);
    assert.equal(p.window.pastraAds, undefined);
  },
  'switched on, the written pages fill the places that have a unit'() {
    const p = page((s) => swap(on(s), "rules: ''", "rules: '123'"), { path: '/rules.html', places: ['rules', 'about'] });
    assert.match(p.scripts[0].src, /^https:\/\/pagead2\.googlesyndication\.com\/pagead\/js\/adsbygoogle\.js\?client=ca-pub-5206291492275788$/);
    assert.equal(p.boxes[0].children.at(-1).attributes['data-ad-slot'], '123');
    assert.equal(p.boxes[1].children.length, 0);
    assert.equal(p.pushed.length, 1);
    assert.equal(p.window.pastraAds, undefined);
  },
  'the written pages prepare no ads for between games'() {
    const p = page(games, { path: '/rules.html', places: ['rules'] });
    assert.equal(p.pushed.length, 0);
    assert.equal(p.window.pastraAds, undefined);
  },
  'between games: ready only when Google says so'() {
    const p = page(games);
    assert.equal(p.window.pastraAds.ready(), false);
    p.pushed[0].onReady();
    assert.equal(p.window.pastraAds.ready(), true);
  },
  'an ad: the game is silent while it runs and goes on once'() {
    const p = page(games), ends = [];
    p.window.pastraAds.show(false, (shown) => ends.push(shown));
    assert.equal(p.pushed.at(-2).sound, 'off');
    const ad = p.pushed.at(-1);
    assert.equal(ad.type, 'next');
    ad.beforeAd();
    assert.deepEqual(p.held, [true]);
    assert.deepEqual(ends, []);
    ad.adBreakDone({});
    ad.adBreakDone({});
    assert.deepEqual(p.held, [true, false]);
    assert.deepEqual(ends, [true]);
  },
  'no ad to show: the game goes on at once, its sound untouched'() {
    const p = page(games), ends = [];
    p.window.pastraAds.show(true, (shown) => ends.push(shown));
    p.pushed.at(-1).adBreakDone({ breakStatus: 'noAdPreloaded' });
    assert.deepEqual(ends, [false]);
    assert.deepEqual(p.held, []);
  },
  async 'no answer from Google: the game goes on by itself'() {
    const p = page((s) => swap(games(s), 'var patience = 2000;', 'var patience = 20;')), ends = [];
    p.window.pastraAds.show(true, (shown) => ends.push(shown));
    await wait(60);
    assert.deepEqual(ends, [false]);
  },
};

let failed = 0;
for (const [name, run] of Object.entries(tests)) {
  try { await run(); console.log(`ok   ${name}`); } catch (e) { failed++; console.log(`FAIL ${name}: ${e.message}`); }
}
process.exit(failed ? 1 : 0);
