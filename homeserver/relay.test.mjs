// node --test homeserver/relay.test.mjs   (Node 22: uses the built-in WebSocket client)
import assert from 'node:assert/strict';
import {after, test} from 'node:test';
import {mkdtempSync, readFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createServer} from 'node:http';
import {authVerifier, createRelay, createStats, LIMITS} from './relay.mjs';

// Stand-in for the BHworks verify endpoint: two known tokens, one that cannot be checked.
const accounts = {'token-alice': 'alice', 'token-bob': 'bob'};
const verify = async token => { if (token === 'token-down') throw new Error('offline'); return accounts[token] ?? null; };
const statePath = join(mkdtempSync(join(tmpdir(), 'chao-relay-')), 'stats.json');
const server = createRelay({limits: {...LIMITS, hostGraceMs: 300, helloMs: 500, startEveryMs: 0}, trustProxy: false, verify, stats: createStats(statePath)});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${server.address().port}`;
const url = `ws://127.0.0.1:${server.address().port}/relay`;
after(() => server.close());

/** A test client: queues text (parsed) and binary messages and lets the test await the next one. */
function client(target = url) {
  const socket = new WebSocket(target);
  socket.binaryType = 'arraybuffer';
  const queue = [], waiters = [];
  const push = item => { const waiter = waiters.shift(); if (waiter) waiter(item); else queue.push(item); };
  socket.onmessage = event => push(typeof event.data === 'string' ? JSON.parse(event.data) : Buffer.from(event.data));
  socket.onclose = () => push({op: 'closed'});
  const next = () => queue.length ? Promise.resolve(queue.shift()) : new Promise(resolve => waiters.push(resolve));
  const open = new Promise(resolve => { socket.onopen = resolve; });
  return {socket, next, open, send: value => socket.send(typeof value === 'string' ? value : JSON.stringify(value))};
}
const packet = (target, text) => { const data = Buffer.alloc(6 + text.length); data.writeInt32LE(target, 0); data[4] = 0; data[5] = 2; data.write(text, 6); return data; };
const PROTOCOL = 'frontline-lan-49';

test('host and guests exchange packets through a room code', async () => {
  const host = client(); await host.open;
  host.send({op: 'host', protocol: PROTOCOL});
  const hosted = await host.next();
  assert.equal(hosted.op, 'hosted');
  assert.match(hosted.room, /^[A-Z2-9]{6}$/);
  const guest = client(); await guest.open;
  guest.send({op: 'join', protocol: PROTOCOL, room: hosted.room.toLowerCase()});
  const joined = await guest.next();
  assert.equal(joined.op, 'joined');
  assert.deepEqual(await host.next(), {op: 'peer', id: joined.id, name: null});
  guest.socket.send(packet(12345, 'hello host'));
  const atHost = await host.next();
  assert.equal(atHost.readInt32LE(0), joined.id, 'the relay stamps the real sender');
  assert.equal(atHost.subarray(6).toString(), 'hello host');
  const watcher = client(); await watcher.open;
  watcher.send({op: 'join', protocol: PROTOCOL, room: hosted.room});
  const watching = await watcher.next();
  await host.next();
  host.socket.send(packet(joined.id, 'only you'));
  const direct = await guest.next();
  assert.equal(direct.readInt32LE(0), 1);
  assert.equal(direct.subarray(6).toString(), 'only you');
  host.socket.send(packet(-joined.id, 'everyone else'));
  assert.equal((await watcher.next()).subarray(6).toString(), 'everyone else');
  host.socket.send(packet(0, 'everyone'));
  assert.equal((await guest.next()).subarray(6).toString(), 'everyone');
  assert.equal((await watcher.next()).subarray(6).toString(), 'everyone');
  host.send({op: 'kick', id: watching.id});
  assert.equal((await watcher.next()).message, '已被房主移出房间。');
  assert.deepEqual(await host.next(), {op: 'left', id: watching.id});
  guest.socket.close();
  assert.deepEqual(await host.next(), {op: 'left', id: joined.id});
  host.socket.close();
});

test('wrong codes and different versions are refused with a reason', async () => {
  const host = client(); await host.open;
  host.send({op: 'host', protocol: PROTOCOL});
  const {room} = await host.next();
  const stranger = client(); await stranger.open;
  stranger.send({op: 'join', protocol: PROTOCOL, room: 'ZZZZZZ'});
  assert.equal((await stranger.next()).message, '找不到这个房间号。');
  const old = client(); await old.open;
  old.send({op: 'join', protocol: 'frontline-lan-48', room});
  assert.match((await old.next()).message, /版本不同/);
  const silent = client(); await silent.open;
  assert.equal((await silent.next()).message, '连接准备超时。');
  host.socket.close();
});

test('a host that drops can reclaim its room; otherwise the room closes', async () => {
  const host = client(); await host.open;
  host.send({op: 'host', protocol: PROTOCOL});
  const hosted = await host.next();
  const guest = client(); await guest.open;
  guest.send({op: 'join', protocol: PROTOCOL, room: hosted.room});
  await guest.next(); await host.next();
  host.socket.close();
  assert.equal((await guest.next()).message, '房主连接中断。');
  const back = client(); await back.open;
  back.send({op: 'host', protocol: PROTOCOL, room: hosted.room, secret: 'wrong'});
  assert.match((await back.next()).message, /房间已失效/);
  const again = client(); await again.open;
  again.send({op: 'host', protocol: PROTOCOL, room: hosted.room, secret: hosted.secret});
  assert.equal((await again.next()).room, hosted.room);
  again.socket.close();
  await new Promise(resolve => setTimeout(resolve, 5600));
  assert.equal(server.rooms.has(hosted.room), false, 'the room closes after the grace period');
});

test('accounts: verified names reach the host, refused tokens fall back to guest', async () => {
  const host = client(); await host.open;
  host.send({op: 'host', protocol: PROTOCOL, token: 'token-alice'});
  const hosted = await host.next();
  assert.equal(hosted.name, 'alice');
  assert.equal(hosted.auth, undefined);
  const guest = client(); await guest.open;
  guest.send({op: 'join', protocol: PROTOCOL, room: hosted.room, token: 'token-bob'});
  const joined = await guest.next();
  assert.equal(joined.name, 'bob');
  assert.deepEqual(await host.next(), {op: 'peer', id: joined.id, name: 'bob'});
  const forged = client(); await forged.open;
  forged.send({op: 'join', protocol: PROTOCOL, room: hosted.room, token: 'stolen'});
  const refused = await forged.next();
  assert.equal(refused.op, 'joined');
  assert.equal(refused.name, null);
  assert.equal(refused.auth, 'invalid');
  assert.deepEqual(await host.next(), {op: 'peer', id: refused.id, name: null});
  const offline = client(); await offline.open;
  offline.send({op: 'join', protocol: PROTOCOL, room: hosted.room, token: 'token-down'});
  assert.equal((await offline.next()).auth, 'unavailable');
  await host.next();
  for (const c of [forged, offline, guest, host]) c.socket.close();
});

test('statistics: online count, counted matches and the per-account table', async () => {
  const host = client(); await host.open;
  host.send({op: 'host', protocol: PROTOCOL, token: 'token-alice'});
  const hosted = await host.next();
  const guest = client(); await guest.open;
  guest.send({op: 'join', protocol: PROTOCOL, room: hosted.room, token: 'token-bob'});
  const joined = await guest.next(); await host.next();
  const health = await (await fetch(base + '/relay/health')).json();
  assert.ok(health.online >= 2);
  assert.ok(health.accounts_online >= 2);
  assert.ok(health.rooms >= 1);
  guest.send({op: 'start', opponent: 1});          // only the host may report
  host.send({op: 'start', opponent: 999});         // the opponent must be in the room
  host.send({op: 'start', opponent: joined.id});
  await new Promise(resolve => setTimeout(resolve, 100));
  let stats = await (await fetch(base + '/relay/stats')).json();
  assert.equal(stats.matches_live, 1);
  assert.deepEqual(stats.live[0].players, [{name: 'alice'}, {name: 'bob'}]);
  assert.equal(stats.live[0].room, undefined, 'room codes stay private');
  host.send({op: 'end', winner: 7});               // ignored
  host.send({op: 'end', winner: 1, turns: 12});
  await new Promise(resolve => setTimeout(resolve, 100));
  stats = await (await fetch(base + '/relay/stats')).json();
  assert.equal(stats.matches_live, 0);
  assert.equal(stats.totals.finished, 1);
  assert.equal(stats.recent[0].winner, 1);
  assert.equal(stats.recent[0].turns, 12);
  assert.deepEqual(stats.leaderboard.map(row => [row.name, row.wins, row.losses]), [['bob', 1, 0], ['alice', 0, 1]]);
  const alice = await (await fetch(base + '/relay/stats/player/ALICE')).json();
  assert.equal(alice.name, 'alice', 'names are matched without case');
  assert.equal(alice.ranked.losses, 1);
  assert.equal(alice.ranked.rank, 2);
  assert.deepEqual([alice.recent[0].opponent, alice.recent[0].result, alice.recent[0].seat, alice.recent[0].ranked], ['bob', 'loss', 0, true]);
  assert.equal((await fetch(base + '/relay/stats/player/no%20spaces')).status, 400);
  const nobody = await (await fetch(base + '/relay/stats/player/nobody')).json();
  assert.deepEqual([nobody.ranked.played, nobody.recent.length, nobody.ranked.rank], [0, 0, null]);
  // A second match the host never finishes counts as abandoned once the room closes.
  host.send({op: 'start', opponent: joined.id});
  await new Promise(resolve => setTimeout(resolve, 100));
  guest.socket.close(); host.socket.close();
  await new Promise(resolve => setTimeout(resolve, 5600));
  stats = await (await fetch(base + '/relay/stats')).json();
  assert.equal(stats.totals.abandoned, 1);
  assert.equal(stats.totals.matches, 2);
  assert.equal(stats.matches_today, 2);
  const bob = await (await fetch(base + '/relay/stats/player/bob')).json();
  assert.deepEqual(bob.recent.map(item => item.result), ['abandoned', 'win']);
  server.stats.flush();
  assert.equal(JSON.parse(readFileSync(statePath, 'utf8')).totals.finished, 1, 'statistics survive a restart');
});

test('login required: guests, refused tokens and accounts without game_access are turned away', async () => {
  // A stand-in for the site's verify endpoint, so authVerifier's reading of game_access is tested too.
  const site = createServer((request, response) => {
    const token = new URL(request.url, 'http://x').searchParams.get('token');
    const known = {'token-alice': {name: 'alice', game_access: true}, 'token-carol': {name: 'carol', game_access: false}, 'token-old': {name: 'olduser'}};
    if (token === 'token-down') { response.writeHead(502); response.end(); return; }
    response.writeHead(known[token] ? 200 : 401, {'content-type': 'application/json'});
    response.end(JSON.stringify(known[token] ?? {error: 'invalid'}));
  });
  await new Promise(resolve => site.listen(0, '127.0.0.1', resolve));
  const strict = createRelay({limits: {...LIMITS, helloMs: 500}, trustProxy: false, requireAccount: true,
    verify: authVerifier(`http://127.0.0.1:${site.address().port}/verify`)});
  await new Promise(resolve => strict.listen(0, '127.0.0.1', resolve));
  const strictUrl = `ws://127.0.0.1:${strict.address().port}/relay`;
  const open = async () => { const c = client(strictUrl); await c.open; return c; };
  try {
    const guest = await open();
    guest.send({op: 'host', protocol: PROTOCOL});
    assert.deepEqual(await guest.next(), {op: 'error', message: '联网对战需要先登录 BHworks 账户（旧版本请先更新游戏）。', code: 'login_required'});
    const forged = await open();
    forged.send({op: 'host', protocol: PROTOCOL, token: 'stolen'});
    assert.equal((await forged.next()).code, 'auth_invalid');
    const carol = await open();
    carol.send({op: 'host', protocol: PROTOCOL, token: 'token-carol'});
    assert.deepEqual(await carol.next(), {op: 'error', message: '账户没有联机权限。', code: 'no_permission'});
    const host = await open();
    host.send({op: 'host', protocol: PROTOCOL, token: 'token-alice'});
    const hosted = await host.next();
    assert.equal(hosted.name, 'alice');
    const watcher = await open();
    watcher.send({op: 'join', protocol: PROTOCOL, room: hosted.room});
    assert.equal((await watcher.next()).code, 'login_required', 'watching needs an account too');
    const carolJoin = await open();
    carolJoin.send({op: 'join', protocol: PROTOCOL, room: hosted.room, token: 'token-carol'});
    assert.equal((await carolJoin.next()).code, 'no_permission');
    const old = await open();
    old.send({op: 'join', protocol: PROTOCOL, room: hosted.room, token: 'token-old'});
    assert.equal((await old.next()).name, 'olduser', 'a site that does not send game_access lets the account in');
    await host.next();
    const offline = await open();
    offline.send({op: 'join', protocol: PROTOCOL, room: hosted.room, token: 'token-down'});
    const fallback = await offline.next();
    assert.deepEqual([fallback.op, fallback.name, fallback.auth], ['joined', null, 'unavailable'], 'while the site is down a player gets in as a guest');
    await host.next();
    for (const c of [offline, old, host]) c.socket.close();
  } finally {
    strict.close(); site.close();
  }
});

test('without --require-account an account without game_access is still refused', async () => {
  const lenient = createRelay({trustProxy: false, verify: async token => token === 'token-carol' ? {name: 'carol', gameAccess: false} : null});
  await new Promise(resolve => lenient.listen(0, '127.0.0.1', resolve));
  try {
    const carol = client(`ws://127.0.0.1:${lenient.address().port}/relay`); await carol.open;
    carol.send({op: 'host', protocol: PROTOCOL, token: 'token-carol'});
    assert.equal((await carol.next()).code, 'no_permission');
    const guest = client(`ws://127.0.0.1:${lenient.address().port}/relay`); await guest.open;
    guest.send({op: 'host', protocol: PROTOCOL});
    assert.equal((await guest.next()).op, 'hosted');
    guest.socket.close();
  } finally { lenient.close(); }
});

test('lobby lists public rooms and random matching pairs two players', async () => {
  const host = client(); await host.open;
  host.send({op: 'host', protocol: PROTOCOL, public: true, title: '一起来'});
  const hosted = await host.next();
  const privateHost = client(); await privateHost.open;
  privateHost.send({op: 'host', protocol: PROTOCOL});
  await privateHost.next();
  const lobby = await (await fetch(base + '/relay/lobby')).json();
  const listed = lobby.rooms.map(room => room.code);
  assert.ok(listed.includes(hosted.room), 'the public room is listed');
  assert.equal(lobby.rooms.find(room => room.code === hosted.room).title, '一起来');
  assert.equal(listed.length, 1, 'private rooms stay unlisted');
  host.socket.close(); privateHost.socket.close();

  const first = client(); await first.open;
  first.send({op: 'queue', protocol: PROTOCOL, token: 'token-alice'});
  assert.deepEqual(await first.next(), {op: 'waiting', paired: false});
  const second = client(); await second.open;
  second.send({op: 'queue', protocol: PROTOCOL, token: 'token-bob'});
  assert.deepEqual(await first.next(), {op: 'matched', role: 'host'});
  assert.deepEqual(await second.next(), {op: 'waiting', paired: true});
  // The matched host opens an ordinary room and passes its code on.
  const room = client(); await room.open;
  room.send({op: 'host', protocol: PROTOCOL, token: 'token-alice'});
  const opened = await room.next();
  first.send({op: 'room', code: opened.room});
  assert.deepEqual(await second.next(), {op: 'matched', role: 'join', code: opened.room});
  assert.equal((await first.next()).op, 'closed', 'queue connections close once matched');
  assert.equal((await second.next()).op, 'closed');
  room.socket.close();
});
