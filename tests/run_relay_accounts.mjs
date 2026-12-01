// Full online match through a local relay that requires BHworks accounts: two Godot processes log in with stand-in tokens,
// play the tests/test_network.gd scenario (disconnect, resume, concede) and the relay must count the result.
//   GODOT=<path to Godot console exe> node tests/run_relay_accounts.mjs
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {mkdtempSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createRelay, createStats, LIMITS} from '../homeserver/relay.mjs';

const root = fileURLToPath(new URL('..', import.meta.url));
const godot = process.env.GODOT;
if (!godot) throw new Error('set GODOT to the Godot console executable');
const accounts = {'token-host': 'alice_host', 'token-client': 'bob_client'};
const server = createRelay({limits: {...LIMITS, startEveryMs: 0}, trustProxy: false, requireAccount: true, verify: async token => accounts[token] ?? null, stats: createStats(null)});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const relay = `ws://127.0.0.1:${server.address().port}/relay`;
const folder = mkdtempSync(join(tmpdir(), 'chao-relay-accounts-'));
const codeFile = join(folder, 'code.txt').replace(/\\/g, '/');

function run(role, token) {
  return new Promise(resolve => {
    const child = spawn(godot, ['--headless', '--path', root, '--script', 'tests/test_network.gd', '--', `--role=${role}`, `--relay=${relay}`,
      `--code-file=${codeFile}`, `--token=${token}`, '--expect-names=alice_host,bob_client'], {stdio: ['ignore', 'pipe', 'pipe']});
    let output = '';
    child.stdout.on('data', chunk => { output += chunk; });
    child.stderr.on('data', chunk => { output += chunk; });
    child.on('close', code => resolve({code, output}));
  });
}

const [host, client] = await Promise.all([run('host', 'token-host'), new Promise(r => setTimeout(r, 1500)).then(() => run('client', 'token-client'))]);
for (const [role, result] of [['host', host], ['client', client]]) {
  const pass = result.output.match(/NETWORK_PASS \w+ checks=\d+/);
  if (!pass) console.log(result.output.split('\n').filter(line => /FAIL|ERROR|notice|status/.test(line)).slice(-30).join('\n'));
  assert.ok(pass, `${role} did not pass`);
  console.log(pass[0]);
}
await new Promise(resolve => setTimeout(resolve, 300));
const stats = server.stats.data;
assert.equal(stats.totals.finished, 1, 'the host reported the finished match');
assert.deepEqual(stats.recent[0].players, [{name: 'alice_host'}, {name: 'bob_client'}]);
assert.equal(stats.recent[0].winner, 1, 'the host conceded');
assert.equal(stats.accounts.bob_client.wins, 1);
assert.equal(stats.accounts.alice_host.losses, 1);
console.log('RELAY_ACCOUNTS_PASS', JSON.stringify(stats.recent[0]));
server.close();
rmSync(folder, {recursive: true, force: true});
process.exit(0);
