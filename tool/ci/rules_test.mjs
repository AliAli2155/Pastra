// Tests database.rules.json against the Realtime Database emulator, with the
// writes the app really makes (rooms, seats, profiles, leaderboard, cups) and
// with what a cheater would try instead:
//
//   firebase emulators:exec --only database --project pastra-95bc5 "node tool/ci/rules_test.mjs"
//
// Never touches the live database: it talks to the emulator only.
const host = process.env.FIREBASE_DATABASE_EMULATOR_HOST ?? '127.0.0.1:9000';
// The namespace the rules are loaded into (the app's database, see firebase_options.dart).
const ns = 'pastra-95bc5-default-rtdb';
if (!/^(127\.0\.0\.1|localhost):/.test(host)) throw new Error(`not an emulator: ${host}`);

// Requests as the admin ("owner"), acting as a user through
// auth_variable_override, as the Admin SDK does: the rules see auth.uid.
async function req(method, uid, path, body) {
  let url = `http://${host}/${path}.json?ns=${ns}`;
  if (uid !== 'admin') {
    const auth = uid ? { uid, provider: 'anonymous', token: { sub: uid } } : null;
    url += `&auth_variable_override=${encodeURIComponent(JSON.stringify(auth))}`;
  }
  const headers = { 'Content-Type': 'application/json', Authorization: 'Bearer owner' };
  const r = await fetch(url, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  return r.status;
}
const put = (uid, path, body) => req('PUT', uid, path, body);
const patch = (uid, path, body) => req('PATCH', uid, path, body);
const del = (uid, path) => req('DELETE', uid, path);
const now = { '.sv': 'timestamp' };

let failed = 0;
async function expect(what, status, ok) {
  const passed = ok ? status === 200 : status !== 200;
  if (!passed) failed++;
  console.log(`${passed ? 'ok  ' : 'FAIL'} ${ok ? 'allowed' : 'refused'}: ${what} (${status})`);
}

await del('admin', '');
const hour = 3600 * 1000;
const day = 24 * hour;
const big = 'x'.repeat(100000);
const me = { pic: 'boat', frame: 'gold', back: 'ruby' };
const seat = (uid, more = {}) => ({ uid, name: 'Eleni', online: true, ...me, ...more });
const metaOf = (host, more = {}) => ({
  host, players: 2, status: 'lobby', hostOnline: true, level: 'medium', turn: 15, stake: 0, created: Date.now(), ...more,
});
// A player holds a code first (claims/<uid>/r1 or r2), then opens the room.
async function open(host, code, more = {}, slot = 'r1') {
  await put(host, `claims/${host}/${slot}`, code);
  return put(host, `rooms/${code}/meta`, metaOf(host, more));
}

console.log('-- rooms and seats');
const room = 'rooms/1234';
await expect('a room without holding its code first', await put('host', `${room}/meta`, metaOf('host', { players: 4 })), false);
await expect('host creates the room', await open('host', '1234', { players: 4 }), true);
await expect('host sits on seat 0', await put('host', `${room}/seats/s0`, seat('host')), true);
await expect('guest takes a free seat', await put('g1', `${room}/seats/s1`, seat('g1')), true);
await expect('guest sets their online flag', await put('g1', `${room}/seats/s1/online`, false), true);
await expect('another player takes a taken seat', await put('g2', `${room}/seats/s1`, seat('g2')), false);
await expect('guest hands their seat to someone else', await put('g1', `${room}/seats/s1`, seat('g2')), false);
await expect('guest takes a second seat', await put('g1', `${room}/seats/s2`, seat('g1')), false);
await expect('guest moves to a free seat (both at once)', await patch('g1', `${room}/seats`, { s2: seat('g1'), s1: null }), true);
await expect('host moves the guest to seat 3', await patch('host', `${room}/seats`, { s3: seat('g1'), s2: null }), true);
await expect('host puts a bot on seat 1', await put('host', `${room}/seats/s1`, { bot: true, name: '', online: true, botIndex: 4 }), true);
await expect('a 40-letter seat name', await put('g2', `${room}/seats/s2`, seat('g2', { name: 'x'.repeat(40) })), false);
await expect('a huge avatar name', await put('g2', `${room}/seats/s2`, seat('g2', { pic: 'x'.repeat(500) })), false);
await expect('anything else in a seat', await put('g2', `${room}/seats/s2`, seat('g2', { junk: big })), false);
await expect('a seat that does not exist', await put('g2', `${room}/seats/s9`, seat('g2')), false);
await expect('a seat in a room that does not exist', await put('g2', 'rooms/7777/seats/s1', seat('g2')), false);
await expect('guest sends a move from their seat', await put('g1', `${room}/moves/s3`, { n: 1, card: 19 }), true);
await expect('guest is ready for the next round', await put('g1', `${room}/moves/s3`, { n: 2, ready: 1 }), true);
await expect('guest sends a move for another seat', await put('g1', `${room}/moves/s1`, { n: 1, card: 19 }), false);
await expect('a card that does not exist', await put('g1', `${room}/moves/s3`, { n: 3, card: 90 }), false);
await expect('a huge move', await put('g1', `${room}/moves/s3`, { n: 3, card: 1, junk: big }), false);
await expect('host writes a view', await put('host', `${room}/views/s3`, { v: 1, s: '{}', e: '{}' }), true);
await expect('guest reads their own view', await req('GET', 'g1', `${room}/views/s3`), true);
await expect('guest reads another seat\'s view', await req('GET', 'g1', `${room}/views/s0`), false);
await expect('guest writes a view', await put('g1', `${room}/views/s3`, { v: 2, s: '{}' }), false);
await expect('guest chats', await put('g1', `${room}/chat/s3`, { n: 1, m: 'e:x' }), true);
await expect('a huge chat message', await put('g1', `${room}/chat/s3`, { n: 2, m: 'e:x', junk: big }), false);
await expect('guest wants a rematch', await put('g1', `${room}/rematch/s3`, true), true);
await expect('host starts', await put('host', `${room}/meta/status`, 'playing'), true);
await expect('host shows who is played by a bot', await put('host', `${room}/meta/bots`, [1, 3]), true);
await expect('host takes the bots away', await del('host', `${room}/meta/bots`), true);
await expect('host turns the choice of seats off', await put('host', `${room}/meta/seatChoice`, false), true);
await expect('host offers a rematch', await put('host', `${room}/meta/next`, '4321'), true);
await expect('somebody sits down in a running game', await put('g2', `${room}/seats/s2`, seat('g2')), false);
await expect('guest closes the room', await patch('g1', `${room}/meta`, { status: 'closed' }), false);
await expect('host gives the room to somebody else', await put('host', `${room}/meta/host`, 'g1'), false);
await expect('anything else in the room\'s data', await patch('host', `${room}/meta`, { junk: big }), false);
await open('h2', '1300');
await expect('seats 2 and 3 at a table for two', await put('g2', 'rooms/1300/seats/s2', seat('g2')), false);
await expect('the host\'s seat', await put('g2', 'rooms/1300/seats/s0', seat('g2')), false);

console.log('-- two rooms per player');
await expect('the first room', await open('many', '2001'), true);
await expect('a second room (the rematch)', await open('many', '2002', {}, 'r2'), true);
await expect('letting go of a code while the room is there', await put('many', 'claims/many/r1', '2003'), false);
await expect('a third room', await put('many', 'rooms/2003/meta', metaOf('many')), false);
await expect('a third slot', await put('many', 'claims/many/r3', '2003'), false);
await expect('a code for somebody else', await put('g2', 'claims/many/r1', '2003'), false);
await expect('one room is over', await del('many', 'rooms/2001'), true);
await expect('then the next room', await open('many', '2003'), true);
await expect('a room with a strange code', await open('odd', 'hello'), false);
await expect('a room from the future (it would never grow old)', await open('odd', '2010', { created: Date.now() + 2 * day }), false);
await expect('a room without a date', await open('odd', '2010', { created: null }), false);

console.log('-- clearing rooms away: the host when the game is over, anybody after a day');
const old = 'rooms/2345';
await open('host', '2345', { status: 'lobby', created: Date.now() - 2 * day }, 'r2');
await put('g1', `${old}/seats/s1`, seat('g1'));
await expect('a guest clears a room of today', await del('g1', room), false);
await expect('a stranger clears a room of today', await del('g2', room), false);
await expect('the host clears their room', await del('host', room), true);
await expect('a guest\'s online flag brings a cleared room back', await put('g1', `${room}/seats/s3/online`, false), false);
await expect('the host\'s online flag brings a cleared room back', await put('host', `${room}/meta/hostOnline`, false), false);
await expect('a late view brings a cleared room back', await put('host', `${room}/views/s3`, { v: 9 }), false);
await expect('signed out: clears an old room', await del(null, old), false);
await expect('a stranger rewrites an old room instead', await put('g2', old, { meta: { host: 'g2' } }), false);
await expect('a stranger clears a room of two days ago', await del('g2', old), true);
await expect('the code is free again', await open('g2', '2345', { created: now }), true);

console.log('-- open tables');
const table = (host, more = {}) => ({ host, name: 'Ali', players: 2, joined: 1, level: 'easy', stake: 100, created: Date.now(), ...more });
await expect('the host lists their room', await put('h2', 'lobby/1300', table('h2')), true);
await expect('somebody joined', await put('h2', 'lobby/1300/joined', 2), true);
await expect('a table without a room', await put('g1', 'lobby/8000', table('g1')), false);
await expect('a table for somebody else\'s room', await put('g1', 'lobby/1300', table('g1')), false);
for (const [what, wrong] of [
  ['players that are text', { players: 'x' }], ['three players', { players: 3 }], ['joined that is text', { joined: 'x' }], ['a level that is a number', { level: 5 }],
  ['a fee that is text', { stake: 'x' }], ['a fee below nothing', { stake: -5 }], ['a huge name', { name: big }], ['a date in the future', { created: Date.now() + 2 * day }], ['anything else', { junk: big }],
]) await expect(`a table with ${what}`, await put('h2', 'lobby/1300', table('h2', wrong)), false);
await expect('a stranger takes a table off the list', await del('g1', 'lobby/1300'), false);
await put('admin', 'lobby/1301', table('gone', { created: Date.now() - 2 * day }));
await expect('anybody takes a table of two days ago off the list', await del('g1', 'lobby/1301'), true);
await expect('the host takes their table off the list', await del('h2', 'lobby/1300'), true);

console.log('-- profiles and player codes');
await expect('own profile', await put('g1', 'users/g1', { name: 'Eleni', tag: '1234', frame: 'gold', pic: 'boat', lvl: 12 }), true);
await expect('online flag on the profile', await patch('g1', 'users/g1', { online: true, seen: now }), true);
await expect('someone else\'s profile', await put('g2', 'users/g1', { name: 'X', tag: '1111' }), false);
await expect('a huge frame name', await patch('g1', 'users/g1', { frame: 'x'.repeat(500) }), false);
await expect('a level that is text', await patch('g1', 'users/g1', { lvl: 'lots' }), false);
await expect('anything else in the profile', await patch('g1', 'users/g1', { junk: big }), false);
async function handle(uid, key, slot = 'h1') {
  await put(uid, `claims/${uid}/${slot}`, key);
  return put(uid, `handles/${encodeURIComponent(key)}`, uid);
}
await expect('a player code', await handle('g1', 'eleni~1234'), true);
await expect('a Greek one', await handle('g3', 'ελένη~1234'), true);
await expect('somebody else\'s code', await handle('g2', 'eleni~1234'), false);
await expect('a new name: the new code first', await handle('g1', 'maria~1234', 'h2'), true);
await expect('then the old one goes', await del('g1', 'handles/eleni~1234'), true);
await expect('the next name', await handle('g1', 'anna~1234', 'h1'), true);
await expect('a third code at once', await handle('g1', 'zoe~1234', 'h2'), false);
await expect('a code that is not one', await handle('g2', 'eleni', 'h2'), false);

console.log('-- invitations and friend requests');
const invite = (more = {}) => ({ name: 'Eleni', code: '1234', t: now, ...more });
await expect('an invitation', await put('g1', 'invites/g2/g1', invite()), true);
await expect('an invitation from somebody else', await put('g1', 'invites/g2/host', invite()), false);
await expect('a huge invitation', await put('g1', 'invites/g2/g1', invite({ junk: big })), false);
await expect('the receiver writes one', await put('g2', 'invites/g2/g1', invite()), false);
await expect('the receiver closes it', await del('g2', 'invites/g2/g1'), true);
await expect('a friend request', await put('g1', 'friendAdds/g2/g1', { t: now }), true);
await expect('a huge friend request', await put('g1', 'friendAdds/g2/g1', { t: now, junk: big }), false);
await expect('the answer', await del('g2', 'friendAdds/g2/g1'), true);

console.log('-- leaderboard and seasons');
const today = Date.now() - (Date.now() % day);
const row = (more = {}) => ({ name: 'Eleni', xp: 900, wins: 3, games: 5, frame: 'gold', pic: 'boat', tag: '1234', d: today, dx: 0, updated: now, ...more });
for (const board of ['leaderboard', 'seasons/202612']) {
  const lvl = board === 'leaderboard' ? {} : { lvl: 12 };
  await del('admin', board);
  await expect(`${board}: own row`, await put('g1', `${board}/g1`, row(lvl)), true);
  await expect(`${board}: again at once`, await put('g1', `${board}/g1`, row(lvl)), false);
  await expect(`${board}: a tag that is not 4 digits`, await put('g2', `${board}/g2`, row({ tag: 'abc' })), false);
  await expect(`${board}: more XP than the games give`, await put('g2', `${board}/g2`, row({ xp: 4900 })), false);
  await expect(`${board}: a first row with a billion XP`, await put('g2', `${board}/g2`, row({ xp: 1e9, games: 1e8 })), false);
  await expect(`${board}: a first row with more than a day's XP`, await put('g2', `${board}/g2`, row({ xp: 5001, games: 100 })), false);
  await expect(`${board}: a first row that says it had XP before`, await put('g2', `${board}/g2`, row({ xp: 9000, dx: 8000, games: 100 })), false);
  await expect(`${board}: a first row of a day's XP`, await put('g2', `${board}/g2`, row({ xp: 5000, games: 100 })), true);
  await expect(`${board}: anything else in the row`, await put('g3', `${board}/g3`, row({ junk: big })), false);
  await expect(`${board}: somebody else's row`, await put('g2', `${board}/g1`, row()), false);
  const before = (more) => put('admin', `${board}/g4`, { ...row(), updated: Date.now() - 60000, ...more });
  await before({ xp: 20000, games: 200, d: today, dx: 19000 });
  await expect(`${board}: one more game`, await put('g4', `${board}/g4`, row({ xp: 20200, games: 201, dx: 19000 })), true);
  await before({ xp: 20000, games: 200, d: today, dx: 19000 });
  await expect(`${board}: 2000 XP at once`, await put('g4', `${board}/g4`, row({ xp: 22000, games: 201, dx: 19000 })), false);
  await expect(`${board}: the day starts again`, await put('g4', `${board}/g4`, row({ xp: 20200, games: 201, dx: 20000 })), false);
  await before({ xp: 23900, games: 200, d: today, dx: 19000 });
  await expect(`${board}: more than 5000 XP in a day`, await put('g4', `${board}/g4`, row({ xp: 24100, games: 201, dx: 19000 })), false);
  await before({ xp: 23900, games: 200, d: today - day, dx: 19000 });
  await expect(`${board}: the next day goes on`, await put('g4', `${board}/g4`, row({ xp: 24100, games: 201, dx: 23900 })), true);
  await put('admin', `${board}/g4`, { name: 'Old', xp: 800, wins: 1, games: 9, updated: Date.now() - 60000 });
  await expect(`${board}: a row from before the daily limit goes on`, await put('g4', `${board}/g4`, row({ xp: 900, games: 10, dx: 800 })), true);
  await expect(`${board}: taking the own row away`, await del('g4', `${board}/g4`), true);
  await expect(`${board}: and coming back higher`, await put('g4', `${board}/g4`, row({ xp: 9000, games: 100 })), false);
}

console.log('-- cups');
const start = Math.ceil(Date.now() / 900000) * 900000;
const cup = `cups/q1x51_${start}`;
await expect('signing up for the next cup', await put('g1', `${cup}/players/g1`, { name: 'Eleni', t: now, s: start }), true);
await expect('leaving it before it starts', await del('g1', `${cup}/players/g1`), true);
await expect('signing up without its start', await put('g1', `${cup}/players/g1`, { name: 'Eleni', t: now }), false);
await expect('signing up for somebody else', await put('g1', `${cup}/players/g2`, { name: 'Eleni', t: now, s: start }), false);
await expect('anything else in a registration', await put('g1', `${cup}/players/g1`, { name: 'Eleni', t: now, s: start, junk: big }), false);
await expect('a cup that does not exist', await put('g1', 'cups/zzz/players/g1', { name: 'Eleni', t: now, s: start }), false);
await expect('somebody owns a scheduled cup', await put('g1', `${cup}/meta`, { host: 'g1', created: now, teams: 1, target: 51 }), false);
await expect('there', await put('g1', `${cup}/online/g1`, true), true);
await expect('gone (written by the server when the connection drops)', await put('g1', `${cup}/online/g1`, now), true);
await expect('gone at another time', await put('g1', `${cup}/online/g1`, 5), false);
await expect('there for somebody else', await put('g1', `${cup}/online/g2`, true), false);
const running = `cups/q1x51_${start - 900000}`;
const past = { name: 'A', t: start - 950000, s: start - 900000 };
await put('admin', running, { players: { g1: past, g2: past, g3: past }, online: { g1: true, g2: Date.now() - 5000, g3: Date.now() - 100000 } });
await expect('leaving a running cup (every bracket would change)', await del('g1', `${running}/players/g1`), false);
await expect('signing up again in a running cup', await put('g1', `${running}/players/g1`, { name: 'A', t: now, s: start }), false);
await expect('signing up for a cup that has started', await put('g4', `${running}/players/g4`, { name: 'A', t: now, s: start - 900000 }), false);
await expect('a player reports a match', await put('g1', `${running}/reports/g0r0m0/g1`, { w: 3, t: now }), true);
await expect('and changes the report', await put('g1', `${running}/reports/g0r0m0/g1`, { w: 2, t: now }), false);
await expect('and takes it back', await del('g1', `${running}/reports/g0r0m0/g1`), false);
await expect('a report in another name', await put('g1', `${running}/reports/g0r0m0/g2`, { w: 3, t: now }), false);
await expect('a report by somebody who does not play', await put('g4', `${running}/reports/g0r0m0/g4`, { w: 3, t: now }), false);
await expect('the old way: one result for everybody', await put('g1', `${running}/results/g0r2m0`, { w: 3, t: now }), false);
await expect('a report about no match', await put('g1', `${running}/reports/final/g1`, { w: 3, t: now }), false);
await expect('a huge report', await put('g1', `${running}/reports/g0r1m0/g1`, { w: 3, t: now, junk: big }), false);
const gone = `${running}/gone/g0r0m0`;
await expect('a player who is there is called absent', await put('g2', `${gone}/g1/g2`, now), false);
await expect('a player who was there seconds ago', await put('g1', `${gone}/g2/g1`, now), false);
await expect('a player who left a while ago', await put('g1', `${gone}/g3/g1`, now), true);
await expect('the same again', await put('g1', `${gone}/g3/g1`, now), false);
await expect('another witness', await put('g2', `${gone}/g3/g2`, now), true);
await expect('in the name of another witness', await put('g1', `${running}/gone/g0r1m0/g3/g2`, now), false);
await expect('a stranger says who is absent', await put('g4', `${running}/gone/g0r1m0/g3/g4`, now), false);
const friends = 'cups/f12345';
await expect('signing up before there is a friends cup', await put('g1', `${friends}/players/g1`, { name: 'Eleni', t: now }), false);
await expect('a friends cup', await put('host', `${friends}/meta`, { host: 'host', created: now, teams: 2, target: 101 }), true);
await expect('signing up for it', await put('g1', `${friends}/players/g1`, { name: 'Eleni', t: now }), true);
await expect('somebody else starts it', await put('g1', `${friends}/meta/start`, now), false);
await expect('its creator starts it', await put('host', `${friends}/meta/start`, now), true);
await expect('its creator starts it again', await put('host', `${friends}/meta/start`, now), false);
await expect('leaving it after the start', await del('g1', `${friends}/players/g1`), false);

console.log('-- the room of a cup match');
const uid = 'hostUid0000000000000000000001';
const match = `q1x51_${start}_g0r0m0_${uid}`;
await expect('its first player opens it', await open(uid, match, { seatsFor: { s1: 'g1' } }), true);
await expect('somebody else opens it before', await open('g2', match.replace('m0', 'm1')), false);
await expect('a stranger sits down', await put('g2', `rooms/${match}/seats/s1`, seat('g2')), false);
await expect('the opponent sits down', await put('g1', `rooms/${match}/seats/s1`, seat('g1')), true);

console.log(failed ? `${failed} rule check(s) failed` : 'all rule checks passed');
process.exit(failed ? 1 : 0);
