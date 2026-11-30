// node --test homeserver/relay.test.mjs   (Node 22: uses the built-in WebSocket client)
import assert from 'node:assert/strict';
import {after, test} from 'node:test';
import {createRelay, LIMITS} from './relay.mjs';

const server = createRelay({limits: {...LIMITS, hostGraceMs: 300, helloMs: 500}, trustProxy: false});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const url = `ws://127.0.0.1:${server.address().port}/relay`;
after(() => server.close());

/** A test client: queues text (parsed) and binary messages and lets the test await the next one. */
function client() {
  const socket = new WebSocket(url);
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
  assert.deepEqual(await host.next(), {op: 'peer', id: joined.id});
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
