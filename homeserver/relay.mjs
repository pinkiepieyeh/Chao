// Online match relay for 巢战 (homeserver, behind Caddy at wss://chao.xiangwu.cc/relay).
// A match still runs on the host's own game exactly like a LAN match; the relay only passes the host's packets to the
// other players and theirs to the host, so no port forwarding is needed. Rooms are named by a short code, no accounts.
// Dependency-free (Node 18+): node relay.mjs [--port 24680]
//
// Text frames carry JSON control messages, binary frames carry game packets:
//   client -> relay  [int32le target][u8 channel][u8 mode][payload]   (from a guest the target is always the host)
//   relay  -> client [int32le source][u8 channel][u8 mode][payload]
// Control: {op:"host",protocol[,room,secret]} -> {op:"hosted",room,secret}; {op:"join",protocol,room} -> {op:"joined",id}
//          relay -> host {op:"peer",id} / {op:"left",id}; host -> relay {op:"kick",id}; {op:"error",message}
import {createServer} from 'node:http';
import {createHash, randomBytes, randomInt} from 'node:crypto';

export const LIMITS = {
  maxFrame: 4 * 1024 * 1024,      // one game packet (snapshots with full decks stay far below this)
  peersPerRoom: 8,                // host, opponent, four spectators, two reconnecting
  rooms: 1000,
  connectionsPerAddress: 16,
  roomsPerAddressPerMinute: 20,
  helloMs: 10000,
  hostGraceMs: 60000,             // a host that drops keeps the room this long to reconnect
  idleMs: 6 * 3600 * 1000,
  bytesPerSecond: 8 * 1024 * 1024,
  framesPerSecond: 600,
};
const CODE_LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

export function createRelay({limits = LIMITS, log = () => {}, trustProxy = true} = {}) {
  const rooms = new Map();          // code -> {code, secret, protocol, host: conn|null, peers: Map<id, conn>, hostLeftAt, touched}
  const perAddress = new Map();     // address -> open connections
  const created = new Map();        // address -> [timestamps]

  const address = request => {
    const socket = request.socket.remoteAddress ?? '';
    // Caddy on the same machine appends the real client address; nobody else is trusted to set it.
    if (trustProxy && ['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(socket)) {
      const forwarded = String(request.headers['x-forwarded-for'] ?? '').split(',').map(part => part.trim()).filter(Boolean);
      if (forwarded.length) return forwarded[forwarded.length - 1];
    }
    return socket;
  };

  const newCode = () => {
    for (;;) {
      let code = '';
      for (let i = 0; i < 6; i++) code += CODE_LETTERS[randomInt(CODE_LETTERS.length)];
      if (!rooms.has(code)) return code;
    }
  };

  function closeRoom(room, reason) {
    rooms.delete(room.code);
    for (const peer of room.peers.values()) peer.fail(reason);
    if (room.host) room.host.fail(reason);
    log(`room ${room.code} closed: ${reason}`);
  }

  function hello(conn, message) {
    if (!message || typeof message !== 'object') return conn.fail('无效的请求。');
    const protocol = String(message.protocol ?? '');
    if (!/^frontline-lan-\d{1,4}$/.test(protocol)) return conn.fail('客户端版本不支持联机，请更新游戏。');
    if (message.op === 'host') {
      if (message.room !== undefined) {
        const room = rooms.get(String(message.room).toUpperCase());
        if (!room || room.secret !== message.secret || room.host) return conn.fail('房间已失效，请重新建房。');
        room.host = conn; room.hostLeftAt = 0; room.touched = Date.now();
        conn.room = room; conn.id = 1;
        conn.text({op: 'hosted', room: room.code, secret: room.secret});
        return;
      }
      if (rooms.size >= limits.rooms) return conn.fail('服务器房间已满，请稍后再试。');
      const now = Date.now(), recent = (created.get(conn.address) ?? []).filter(at => now - at < 60000);
      if (recent.length >= limits.roomsPerAddressPerMinute) return conn.fail('建房过于频繁，请稍后再试。');
      created.set(conn.address, [...recent, now]);
      const room = {code: newCode(), secret: randomBytes(18).toString('base64url'), protocol, host: conn, peers: new Map(), hostLeftAt: 0, touched: now};
      rooms.set(room.code, room);
      conn.room = room; conn.id = 1;
      conn.text({op: 'hosted', room: room.code, secret: room.secret});
      log(`room ${room.code} hosted (${protocol})`);
      return;
    }
    if (message.op === 'join') {
      const room = rooms.get(String(message.room ?? '').trim().toUpperCase());
      if (!room) return conn.fail('找不到这个房间号。');
      if (room.protocol !== protocol) return conn.fail('你和房主的游戏版本不同，请都更新到最新版本。');
      if (!room.host) return conn.fail('房主暂时离线，请稍后重试。');
      if (room.peers.size + 1 >= limits.peersPerRoom) return conn.fail('房间人数已满。');
      let id;
      do id = randomInt(2, 2147483647); while (room.peers.has(id));
      room.peers.set(id, conn); room.touched = Date.now();
      conn.room = room; conn.id = id;
      conn.text({op: 'joined', id});
      room.host.text({op: 'peer', id});
      return;
    }
    conn.fail('无效的请求。');
  }

  function control(conn, message) {
    const room = conn.room;
    if (!room) return hello(conn, message);
    if (conn.id === 1 && message?.op === 'kick') {
      const peer = room.peers.get(Number(message.id));
      if (peer) peer.fail('已被房主移出房间。');
    }
  }

  function packet(conn, data) {
    const room = conn.room;
    if (!room || data.length < 6) return;
    room.touched = Date.now();
    const target = data.readInt32LE(0);
    const out = Buffer.from(data);
    out.writeInt32LE(conn.id, 0);
    if (conn.id !== 1) {
      // Guests only ever talk to the host, as in Godot's server topology without relaying.
      if (room.host) room.host.binary(out);
      return;
    }
    if (target > 0) room.peers.get(target)?.binary(out);
    else for (const [id, peer] of room.peers) if (target === 0 || id !== -target) peer.binary(out);
  }

  function left(conn) {
    const count = (perAddress.get(conn.address) ?? 1) - 1;
    if (count > 0) perAddress.set(conn.address, count); else perAddress.delete(conn.address);
    const room = conn.room;
    if (!room) return;
    if (conn.id === 1) {
      if (room.host !== conn) return;
      room.host = null; room.hostLeftAt = Date.now();
      // Guests are dropped so they retry; the host has a grace period to reclaim the room with its secret.
      for (const peer of room.peers.values()) peer.fail('房主连接中断。');
      room.peers.clear();
      return;
    }
    if (room.peers.get(conn.id) === conn) {
      room.peers.delete(conn.id);
      room.host?.text({op: 'left', id: conn.id});
    }
  }

  const sweep = setInterval(() => {
    const now = Date.now();
    for (const room of rooms.values()) {
      if (!room.host && now - room.hostLeftAt > limits.hostGraceMs) closeRoom(room, '房主已离开。');
      else if (now - room.touched > limits.idleMs) closeRoom(room, '房间长时间无人使用，已关闭。');
    }
    for (const [key, times] of created) if (!times.some(at => now - at < 60000)) created.delete(key);
  }, 5000);
  sweep.unref();

  const server = createServer((request, response) => {
    if (request.url === '/relay/health' || request.url === '/health') {
      response.writeHead(200, {'content-type': 'application/json'});
      response.end(JSON.stringify({ok: true, rooms: rooms.size}));
      return;
    }
    response.writeHead(426, {'content-type': 'text/plain; charset=utf-8'});
    response.end('巢战联机中继：请在游戏里使用联网房间。\n');
  });

  server.on('upgrade', (request, socket) => {
    const key = request.headers['sec-websocket-key'];
    const from = address(request);
    if (!key || String(request.headers.upgrade).toLowerCase() !== 'websocket' || !['/relay', '/'].includes(request.url.split('?')[0])) {
      socket.end('HTTP/1.1 400 Bad Request\r\n\r\n');
      return;
    }
    if ((perAddress.get(from) ?? 0) >= limits.connectionsPerAddress) {
      socket.end('HTTP/1.1 429 Too Many Requests\r\n\r\n');
      return;
    }
    perAddress.set(from, (perAddress.get(from) ?? 0) + 1);
    const accept = createHash('sha1').update(key + GUID).digest('base64');
    socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
    socket.setNoDelay(true);
    const conn = new Connection(socket, from, limits, {
      text: message => control(conn, message),
      binary: data => packet(conn, data),
      closed: () => left(conn),
    });
    setTimeout(() => { if (!conn.room) conn.fail('连接准备超时。'); }, limits.helloMs).unref();
  });

  server.rooms = rooms;
  return server;
}

/** One WebSocket (RFC 6455) connection: frame parsing, fragments, ping/pong and rate limits. */
class Connection {
  constructor(socket, address, limits, handlers) {
    this.socket = socket; this.address = address; this.limits = limits; this.handlers = handlers;
    this.buffer = Buffer.alloc(0); this.fragments = []; this.fragmentOp = 0; this.closed = false;
    this.room = null; this.id = 0; this.window = {at: Date.now(), bytes: 0, frames: 0};
    socket.on('data', chunk => this.receive(chunk));
    socket.on('close', () => this.finish());
    socket.on('error', () => this.finish());
    socket.setTimeout(120000, () => this.fail('连接超时。'));
    this.ping = setInterval(() => this.frame(0x9, Buffer.alloc(0)), 30000);
    this.ping.unref();
  }

  receive(chunk) {
    this.buffer = this.buffer.length ? Buffer.concat([this.buffer, chunk]) : chunk;
    while (!this.closed) {
      if (this.buffer.length < 2) return;
      const first = this.buffer[0], second = this.buffer[1];
      const fin = (first & 0x80) !== 0, op = first & 0x0f, masked = (second & 0x80) !== 0;
      let length = second & 0x7f, offset = 2;
      if (!masked) return this.fail('协议错误。');
      if (length === 126) { if (this.buffer.length < 4) return; length = this.buffer.readUInt16BE(2); offset = 4; }
      else if (length === 127) { if (this.buffer.length < 10) return; const high = this.buffer.readUInt32BE(2); length = this.buffer.readUInt32BE(6); offset = 10; if (high) return this.fail('数据过大。'); }
      if (length > this.limits.maxFrame) return this.fail('数据过大。');
      if (this.buffer.length < offset + 4 + length) return;
      const mask = this.buffer.subarray(offset, offset + 4);
      const payload = Buffer.from(this.buffer.subarray(offset + 4, offset + 4 + length));
      for (let i = 0; i < payload.length; i++) payload[i] ^= mask[i & 3];
      this.buffer = this.buffer.subarray(offset + 4 + length);
      if (!this.limit(length)) return this.fail('发送过于频繁。');
      if (op === 0x8) return this.fail('');
      if (op === 0x9) { this.frame(0xA, payload); continue; }
      if (op === 0xA) continue;
      if (op === 0x0) {
        if (!this.fragmentOp) return this.fail('协议错误。');
        this.fragments.push(payload);
        if (this.fragments.reduce((sum, part) => sum + part.length, 0) > this.limits.maxFrame) return this.fail('数据过大。');
        if (fin) { const whole = Buffer.concat(this.fragments), kind = this.fragmentOp; this.fragments = []; this.fragmentOp = 0; this.deliver(kind, whole); }
        continue;
      }
      if (op !== 0x1 && op !== 0x2) return this.fail('协议错误。');
      if (!fin) { this.fragmentOp = op; this.fragments = [payload]; continue; }
      this.deliver(op, payload);
    }
  }

  limit(bytes) {
    const now = Date.now();
    if (now - this.window.at >= 1000) this.window = {at: now, bytes: 0, frames: 0};
    this.window.bytes += bytes; this.window.frames += 1;
    return this.window.bytes <= this.limits.bytesPerSecond && this.window.frames <= this.limits.framesPerSecond;
  }

  deliver(op, payload) {
    if (op === 0x1) {
      let message;
      try { message = JSON.parse(payload.toString('utf8')); } catch { return this.fail('无效的请求。'); }
      this.handlers.text(message);
    } else this.handlers.binary(payload);
  }

  frame(op, payload) {
    if (this.closed || this.socket.destroyed) return;
    const length = payload.length;
    const header = length < 126 ? Buffer.from([0x80 | op, length]) : length < 65536 ? Buffer.from([0x80 | op, 126, length >> 8, length & 0xff]) : Buffer.alloc(10);
    if (length >= 65536) { header[0] = 0x80 | op; header[1] = 127; header.writeUInt32BE(0, 2); header.writeUInt32BE(length, 6); }
    this.socket.write(Buffer.concat([header, payload]));
  }

  text(message) { this.frame(0x1, Buffer.from(JSON.stringify(message), 'utf8')); }
  binary(data) { this.frame(0x2, data); }

  fail(message) {
    if (this.closed) return;
    if (message) this.text({op: 'error', message});
    const reason = Buffer.alloc(2); reason.writeUInt16BE(message ? 4000 : 1000, 0);
    this.frame(0x8, reason);
    this.socket.end();
    this.finish();
  }

  finish() {
    if (this.closed) return;
    this.closed = true;
    clearInterval(this.ping);
    this.socket.destroy();
    this.handlers.closed();
  }
}

if (import.meta.url === `file://${process.argv[1]}` || process.argv[1]?.endsWith('relay.mjs')) {
  const index = process.argv.indexOf('--port');
  const port = index > 0 ? Number(process.argv[index + 1]) : Number(process.env.PORT ?? 24680);
  const server = createRelay({log: message => console.log(new Date().toISOString(), message)});
  server.listen(port, '127.0.0.1', () => console.log(`relay listening on 127.0.0.1:${port}`));
}
