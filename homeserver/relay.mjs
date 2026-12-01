// Online match relay for 巢战 (homeserver, behind Caddy at wss://chao.xiangwu.cc/relay).
// A match still runs on the host's own game exactly like a LAN match; the relay only passes the host's packets to the
// other players and theirs to the host, so no port forwarding is needed. Rooms are named by a short code.
// Players may log in with their BHworks account (xiangwu.cc): the relay checks the token and tells the host who joined;
// with --require-account only logged-in players may host, join or watch (a guest is let in only while the site cannot
// answer). An account needs the BHworks game_access permission. Matches are counted for the public statistics.
// Dependency-free (Node 18+): node relay.mjs [--port 24680] [--auth <verify URL>] [--require-account] [--state <stats.json>]
//
// Text frames carry JSON control messages, binary frames carry game packets:
//   client -> relay  [int32le target][u8 channel][u8 mode][payload]   (from a guest the target is always the host)
//   relay  -> client [int32le source][u8 channel][u8 mode][payload]
// Control: {op:"host",protocol[,room,secret][,token]} -> {op:"hosted",room,secret,name[,auth]}
//          {op:"join",protocol,room[,token]} -> {op:"joined",id,name[,auth]}
//          relay -> host {op:"peer",id,name} / {op:"left",id}; host -> relay {op:"kick",id}; {op:"error",message[,code]}
//          code: "login_required" (no account), "auth_invalid" (forget the token, log in again), "no_permission".
//          host -> relay {op:"start",opponent:id} when a match begins, {op:"end",winner:0|1|2[,turns]} when it ends
//          (0 the host won, 1 the opponent won, 2 draw).
//   name is the verified account name, or null for a guest. auth is "invalid" when the token was refused (the client
//   should forget it) or "unavailable" when it could not be checked. Without --require-account both continue as a
//   guest; with it "invalid" is refused and "unavailable" continues as a guest.
// HTTP: /relay/health, /relay/stats (public summary) and /relay/stats/player/<name> (one account, for the game's profile).
// Lobby: a host may send public:true (and a short title) to list its room at /relay/lobby while it waits for an opponent.
// Random match: {op:"queue",protocol[,token]} on its own connection waits for another player of the same protocol; the
//   relay answers one with {op:"matched",role:"host"}, that client hosts a normal room and sends {op:"room",code} on the
//   queue connection, and the relay passes {op:"matched",role:"join",code} to the other. Then both queue connections close.
import {createServer} from 'node:http';
import {createHash, randomBytes, randomInt} from 'node:crypto';
import {readFileSync, renameSync, writeFileSync} from 'node:fs';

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
  verifyMs: 4000,                 // account check against the BHworks site
  tokenCacheMs: 60 * 1000,        // also how long a changed game_access permission may take to apply
  startEveryMs: 20000,            // a room may begin a counted match at most this often
};
const CODE_LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const NAME = /^[A-Za-z0-9_]{3,16}$/;
const DAY = new Intl.DateTimeFormat('en-CA', {timeZone: 'Asia/Shanghai', year: 'numeric', month: '2-digit', day: '2-digit'});
const today = (at = Date.now()) => DAY.format(new Date(at));

/** Checks a BHworks token: resolves to {name, gameAccess}, to null for a refused token, and throws when it cannot tell.
 *  gameAccess is the account's game_access permission (true when the site does not send it). */
export function authVerifier(url, {timeoutMs = LIMITS.verifyMs, cacheMs = LIMITS.tokenCacheMs} = {}) {
  const cache = new Map();
  return async token => {
    const hit = cache.get(token);
    if (hit && Date.now() - hit.at < cacheMs) return hit.account;
    const response = await fetch(`${url}${url.includes('?') ? '&' : '?'}token=${encodeURIComponent(token)}`, {signal: AbortSignal.timeout(timeoutMs)});
    let account = null;
    if (response.ok) {
      const body = await response.json().catch(() => ({}));
      if (!NAME.test(String(body?.name ?? ''))) throw new Error('verify answered without a valid name');
      account = {name: body.name, gameAccess: body.game_access !== false};
    } else if (response.status !== 401 && response.status !== 403) throw new Error(`verify HTTP ${response.status}`);
    if (cache.size >= 5000) cache.clear();
    cache.set(token, {account, at: Date.now()});
    return account;
  };
}

/** Match statistics kept in one JSON file. Results come from the hosting game, so they are informational only:
 *  the per-account table counts just the finished matches between two different logged-in accounts. */
export function createStats(path, log = () => {}) {
  const fresh = () => ({version: 1, since: new Date().toISOString(), totals: {matches: 0, finished: 0, abandoned: 0, draws: 0},
    days: {}, accounts: {}, history: {}, recent: [], peak: {online: 0, at: null}});
  let data = fresh();
  if (path) {
    try { data = {...fresh(), ...JSON.parse(readFileSync(path, 'utf8'))}; }
    catch (error) { if (error.code !== 'ENOENT') log(`stats file unreadable, starting over: ${error.message}`); }
  }
  let timer = null;
  const write = () => { writeFileSync(`${path}.tmp`, JSON.stringify(data)); renameSync(`${path}.tmp`, path); };
  const save = () => {
    if (!path || timer) return;
    timer = setTimeout(() => {
      timer = null;
      try { write(); } catch (error) { log(`stats not saved: ${error.message}`); }
    }, 1500);
    timer.unref?.();
  };
  const day = (at = Date.now()) => {
    const key = today(at);
    if (!data.days[key]) {
      data.days[key] = {matches: 0, finished: 0, abandoned: 0, peak_online: 0};
      const keys = Object.keys(data.days).sort();
      for (const old of keys.slice(0, Math.max(0, keys.length - 90))) delete data.days[old];
    }
    return data.days[key];
  };
  return {
    data,
    online(count) {
      const row = day();
      if (count > row.peak_online) { row.peak_online = count; save(); }
      if (count > data.peak.online) { data.peak = {online: count, at: new Date().toISOString()}; save(); }
    },
    started() { data.totals.matches += 1; day().matches += 1; save(); },
    ended(match, result, winner = null, turns = null) {
      const now = Date.now();
      const record = {id: match.id, started: new Date(match.started).toISOString(), ended: new Date(now).toISOString(),
        duration_s: Math.round((now - match.started) / 1000), players: match.players.map(name => ({name})), result,
        winner: result === 'finished' && winner !== 2 ? winner : null, draw: result === 'finished' && winner === 2, turns};
      data.recent.unshift(record);
      data.recent.length = Math.min(data.recent.length, 200);
      data.totals[result] += 1;
      day(now)[result] += 1;
      if (record.draw) data.totals.draws += 1;
      const [a, b] = match.players;
      const ranked = result === 'finished' && Boolean(a && b) && a.toLowerCase() !== b.toLowerCase();
      // Every logged-in player keeps their last 30 matches, also those against guests or left unfinished.
      for (const seat of [0, 1]) {
        const name = match.players[seat];
        if (!name) continue;
        const outcome = result !== 'finished' ? 'abandoned' : winner === 2 ? 'draw' : winner === seat ? 'win' : 'loss';
        const list = data.history[name] ??= [];
        list.unshift({id: record.id, started: record.started, ended: record.ended, duration_s: record.duration_s, seat,
          opponent: match.players[1 - seat] ?? null, result: outcome, turns, ranked});
        list.length = Math.min(list.length, 30);
      }
      if (ranked) {
        for (const [seat, name] of [[0, a], [1, b]]) {
          const row = data.accounts[name] ??= {played: 0, wins: 0, losses: 0, draws: 0, last: null};
          row.played += 1; row.last = record.ended;
          if (winner === 2) row.draws += 1; else if (winner === seat) row.wins += 1; else row.losses += 1;
        }
      }
      save();
      return record;
    },
    flush() {
      if (timer) { clearTimeout(timer); timer = null; }
      if (path) write();
    },
  };
}

export function createRelay({limits = LIMITS, log = () => {}, trustProxy = true, verify = null, requireAccount = false,
  stats = createStats(null)} = {}) {
  const rooms = new Map();          // code -> {code, secret, protocol, host: conn|null, peers: Map<id, conn>, hostLeftAt, touched, match, lastStart}
  const perAddress = new Map();     // address -> open connections
  const created = new Map();        // address -> [timestamps]
  const connections = new Set();
  const queue = new Map();          // protocol -> the connection waiting for a random opponent
  const startedAt = Date.now();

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

  const account = conn => ({name: conn.name ?? null, ...(conn.auth ? {auth: conn.auth} : {})});

  function finishMatch(room, result, winner = null, turns = null) {
    if (!room.match) return;
    const record = stats.ended(room.match, result, winner, turns);
    room.match = null;
    log(`room ${room.code} match ${record.id} ${result}${result === 'finished' ? ` winner=${winner}` : ''}`);
  }

  /** Resolves the optional BHworks token before the hello is handled. */
  async function identify(conn, message) {
    const token = message?.token;
    if (typeof token !== 'string' || !token) return;
    if (!verify) { conn.auth = 'unavailable'; return; }
    if (token.length > 512) { conn.auth = 'invalid'; return; }
    try {
      const verified = await verify(token);
      // A verifier may also resolve to the bare name (tests): that account has game_access.
      const found = typeof verified === 'string' ? {name: verified, gameAccess: true} : verified;
      if (found?.name) { conn.name = found.name; conn.gameAccess = found.gameAccess !== false; } else conn.auth = 'invalid';
    } catch (error) {
      conn.auth = 'unavailable';
      log(`account check failed: ${error.message}`);
    }
  }

  /** Who may use the relay: an account with game_access; a guest only without --require-account or while the
   *  site cannot be asked. Returns [message, code] for a refusal. */
  function refusal(conn) {
    if (conn.name && !conn.gameAccess) return ['账户没有联机权限。', 'no_permission'];
    if (!requireAccount || conn.name || conn.auth === 'unavailable') return null;
    if (conn.auth === 'invalid') return ['BHworks 登录已失效，请重新登录后再联网对战。', 'auth_invalid'];
    return ['联网对战需要先登录 BHworks 账户（旧版本请先更新游戏）。', 'login_required'];
  }

  function closeRoom(room, reason) {
    finishMatch(room, 'abandoned');
    rooms.delete(room.code);
    for (const peer of room.peers.values()) peer.fail(reason);
    if (room.host) room.host.fail(reason);
    log(`room ${room.code} closed: ${reason}`);
  }

  function hello(conn, message) {
    if (!message || typeof message !== 'object') return conn.fail('无效的请求。');
    const protocol = String(message.protocol ?? '');
    if (!/^frontline-lan-\d{1,4}$/.test(protocol)) return conn.fail('客户端版本不支持联机，请更新游戏。');
    const refused = refusal(conn);
    if (refused) {
      if (refused[1] === 'no_permission') log(`refused ${conn.name}: no game_access`);
      return conn.fail(...refused);
    }
    if (message.op === 'host') {
      if (message.room !== undefined) {
        const room = rooms.get(String(message.room).toUpperCase());
        if (!room || room.secret !== message.secret || room.host) return conn.fail('房间已失效，请重新建房。');
        room.host = conn; room.hostLeftAt = 0; room.touched = Date.now();
        conn.room = room; conn.id = 1;
        conn.text({op: 'hosted', room: room.code, secret: room.secret, ...account(conn)});
        return;
      }
      if (rooms.size >= limits.rooms) return conn.fail('服务器房间已满，请稍后再试。');
      const now = Date.now(), recent = (created.get(conn.address) ?? []).filter(at => now - at < 60000);
      if (recent.length >= limits.roomsPerAddressPerMinute) return conn.fail('建房过于频繁，请稍后再试。');
      created.set(conn.address, [...recent, now]);
      const room = {code: newCode(), secret: randomBytes(18).toString('base64url'), protocol, host: conn, peers: new Map(),
        hostLeftAt: 0, touched: now, match: null, lastStart: 0, created: now,
        public: message.public === true, title: String(message.title ?? '').replace(/[\u0000-\u001f]/g, '').slice(0, 24)};
      rooms.set(room.code, room);
      conn.room = room; conn.id = 1;
      conn.text({op: 'hosted', room: room.code, secret: room.secret, ...account(conn)});
      log(`room ${room.code} hosted (${protocol})${conn.name ? ` by ${conn.name}` : ''}`);
      return;
    }
    if (message.op === 'queue') {
      conn.queued = protocol;
      const waiting = queue.get(protocol);
      if (waiting && waiting !== conn && !waiting.closed) {
        queue.delete(protocol);
        waiting.partner = conn; conn.partner = waiting;
        waiting.text({op: 'matched', role: 'host'});
        conn.text({op: 'waiting', paired: true});
        log(`match paired ${waiting.name ?? 'guest'} with ${conn.name ?? 'guest'}`);
      } else {
        queue.set(protocol, conn);
        conn.text({op: 'waiting', paired: false});
      }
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
      conn.text({op: 'joined', id, ...account(conn)});
      room.host.text({op: 'peer', id, name: conn.name ?? null});
      return;
    }
    conn.fail('无效的请求。');
  }

  function control(conn, message) {
    const room = conn.room;
    if (conn.queued && message && message.op === 'room') {
      const code = String(message.code ?? '').trim().toUpperCase();
      const partner = conn.partner;
      if (!partner || partner.closed || !rooms.has(code)) return;
      partner.text({op: 'matched', role: 'join', code});
      conn.matchedRoom = true; partner.matchedRoom = true;
      setTimeout(() => { conn.fail(''); partner.fail(''); }, 500).unref();
      return;
    }
    if (!room) {
      if (conn.queued) return;
      if (conn.greeting) return;
      conn.greeting = true;
      identify(conn, message).then(() => { if (!conn.closed) hello(conn, message); conn.greeting = false; });
      return;
    }
    if (conn.id !== 1 || room.host !== conn || !message || typeof message !== 'object') return;
    if (message.op === 'kick') {
      const peer = room.peers.get(Number(message.id));
      if (peer) peer.fail('已被房主移出房间。');
    } else if (message.op === 'start') {
      const opponent = room.peers.get(Number(message.opponent)), now = Date.now();
      if (!opponent || now - room.lastStart < limits.startEveryMs) return;
      finishMatch(room, 'abandoned');
      room.lastStart = now;
      room.match = {id: randomBytes(6).toString('hex'), started: now, players: [conn.name ?? null, opponent.name ?? null]};
      stats.started();
    } else if (message.op === 'end') {
      const {winner, turns} = message;
      if (![0, 1, 2].includes(winner)) return;
      finishMatch(room, 'finished', winner, Number.isInteger(turns) && turns >= 0 && turns <= 100000 ? turns : null);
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
    connections.delete(conn);
    if (conn.queued) {
      if (queue.get(conn.queued) === conn) queue.delete(conn.queued);
      // A pair that breaks before the room is ready: the other player goes back to waiting.
      const partner = conn.partner;
      if (partner && !partner.closed && !partner.matchedRoom) {
        partner.partner = null;
        partner.fail('对手已离开匹配，请重新匹配。');
      }
    }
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

  const live = () => [...rooms.values()].filter(room => room.match);
  function health() {
    const names = new Set([...connections].map(conn => conn.name).filter(Boolean));
    const row = stats.data.days[today()] ?? {matches: 0, finished: 0};
    return {ok: true, version: 2, online: connections.size, accounts_online: names.size, rooms: rooms.size, matches_live: live().length,
      matches_today: row.matches, finished_today: row.finished, matches_total: stats.data.totals.matches,
      peak_online: stats.data.peak.online, uptime_s: Math.round((Date.now() - startedAt) / 1000)};
  }
  function publicStats() {
    const days = Object.entries(stats.data.days).sort(([a], [b]) => a.localeCompare(b)).slice(-30).map(([date, row]) => ({date, ...row}));
    const leaderboard = Object.entries(stats.data.accounts).map(([name, row]) => ({name, ...row}))
      .sort((a, b) => b.wins - a.wins || b.played - a.played || a.name.localeCompare(b.name)).slice(0, 50);
    return {...health(), generated: new Date().toISOString(), since: stats.data.since, totals: stats.data.totals, peak: stats.data.peak,
      live: live().map(room => ({started: new Date(room.match.started).toISOString(), players: room.match.players.map(name => ({name}))})),
      days, leaderboard, recent: stats.data.recent.slice(0, 50)};
  }

  /** Public rooms with a host, newest first: those waiting for an opponent and those playing (to watch). */
  function lobby() {
    const listed = [...rooms.values()].filter(room => room.public && room.host)
      .sort((a, b) => b.created - a.created).slice(0, 100)
      .map(room => ({code: room.code, host: room.host.name ?? null, title: room.title, protocol: room.protocol,
        playing: Boolean(room.match), players: room.peers.size + 1, age_s: Math.round((Date.now() - room.created) / 1000)}));
    return {generated: new Date().toISOString(), waiting: [...queue.values()].filter(conn => !conn.closed).length, rooms: listed};
  }

  function playerStats(name) {
    const key = Object.keys(stats.data.history).find(item => item.toLowerCase() === name.toLowerCase())
      ?? Object.keys(stats.data.accounts).find(item => item.toLowerCase() === name.toLowerCase()) ?? name;
    const row = stats.data.accounts[key] ?? {played: 0, wins: 0, losses: 0, draws: 0, last: null};
    const rank = row.played ? Object.values(stats.data.accounts).filter(other => other.wins > row.wins).length + 1 : null;
    return {name: key, ranked: {...row, rank}, recent: stats.data.history[key] ?? [],
      online: [...connections].some(conn => conn.name && conn.name.toLowerCase() === key.toLowerCase())};
  }

  const server = createServer((request, response) => {
    const path = request.url.split('?')[0];
    const json = (body, status = 200) => {
      response.writeHead(status, {'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'access-control-allow-origin': '*'});
      response.end(JSON.stringify(body));
    };
    if (path === '/relay/health' || path === '/health') return json(health());
    if (path === '/relay/stats' || path === '/stats') return json(publicStats());
    if (path === '/relay/lobby' || path === '/lobby') return json(lobby());
    const player = path.match(/^\/(?:relay\/)?stats\/player\/([^/]+)$/);
    if (player) {
      let name = '';
      try { name = decodeURIComponent(player[1]); } catch {}
      return NAME.test(name) ? json(playerStats(name)) : json({error: 'invalid name'}, 400);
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
    connections.add(conn);
    stats.online(connections.size);
    setTimeout(() => { if (!conn.room && !conn.queued) conn.fail('连接准备超时。'); }, limits.helloMs).unref();
  });

  server.rooms = rooms;
  server.stats = stats;
  return server;
}

/** One WebSocket (RFC 6455) connection: frame parsing, fragments, ping/pong and rate limits. */
class Connection {
  constructor(socket, address, limits, handlers) {
    this.socket = socket; this.address = address; this.limits = limits; this.handlers = handlers;
    this.buffer = Buffer.alloc(0); this.fragments = []; this.fragmentOp = 0; this.closed = false; this.failing = false;
    this.room = null; this.queued = ''; this.partner = null; this.id = 0; this.name = null; this.gameAccess = false; this.auth = ''; this.greeting = false;
    this.window = {at: Date.now(), bytes: 0, frames: 0};
    socket.on('data', chunk => this.receive(chunk));
    socket.on('close', () => this.finish());
    socket.on('error', () => this.finish());
    socket.setTimeout(120000, () => this.fail('连接超时。'));
    this.ping = setInterval(() => this.frame(0x9, Buffer.alloc(0)), 30000);
    this.ping.unref();
  }

  receive(chunk) {
    this.buffer = this.buffer.length ? Buffer.concat([this.buffer, chunk]) : chunk;
    while (!this.closed && !this.failing) {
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

  fail(message, code = '') {
    if (this.closed || this.failing) return;
    this.failing = true;
    if (message) this.text({op: 'error', message, ...(code ? {code} : {})});
    const close = () => {
      if (this.closed) return;
      // The message goes in the close reason too, cut to the 123 bytes a close frame allows.
      let text = message;
      while (Buffer.byteLength(text) > 123) text = text.slice(0, -1);
      const reason = Buffer.concat([Buffer.alloc(2), Buffer.from(text, 'utf8')]);
      reason.writeUInt16BE(message ? 4000 : 1000, 0);
      this.frame(0x8, reason);
      this.socket.end();
      this.finish();
    };
    // Godot drops a text frame that arrives in the same read as the close frame, so the close follows a moment later.
    if (message) setTimeout(close, 300).unref(); else close();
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
  const option = (name, fallback) => { const index = process.argv.indexOf(name); return index > 0 ? process.argv[index + 1] : fallback; };
  const port = Number(option('--port', process.env.PORT ?? 24680));
  const log = message => console.log(new Date().toISOString(), message);
  const auth = option('--auth', '');
  const stats = createStats(option('--state', ''), log);
  const requireAccount = process.argv.includes('--require-account');
  const server = createRelay({log, stats, requireAccount, verify: auth ? authVerifier(auth) : null});
  server.listen(port, '127.0.0.1', () => console.log(`relay listening on 127.0.0.1:${port}${auth ? ' (accounts on)' : ''}${requireAccount ? ' (login required)' : ''}`));
  for (const signal of ['SIGTERM', 'SIGINT']) process.on(signal, () => { try { stats.flush(); } finally { process.exit(0); } });
}
