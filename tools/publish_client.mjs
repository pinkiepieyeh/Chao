// Signs release/client.json, the manifest clients use to find and verify new builds on GitHub Releases.
// node tools/publish_client.mjs --version 0.9.10 --build 910 --exe build/Frontline-0.9.10.exe --apk build/Frontline-0.9.10.apk --key <private.pem> [--live2d addons/gd_cubism/bin/libgd_cubism.windows.release.x86_64.dll] [--notes notes.md] [--out <path>]
// Upload the two installers (and the Live2D extension, when given) to the release tag v<version> first; the manifest only names their download URLs.
// Windows clients from 0.11.1 fetch the extension when it is missing beside the executable; older clients ignore it.
// Since 0.19.0 a release may also carry patch packs (only the files changed since a base installer):
//   --patch-base 1900 --patch-windows build/Frontline-0.19.1-windows.pck --patch-android build/Frontline-0.19.1-android.pck
// Clients whose installer is that base build download the patch instead of the installer. Upload the packs to the tag too.
// Keep the private key outside the repository: anyone holding it can ship a client to every player.
import {createHash, createPublicKey, sign, verify} from 'node:crypto';
import {existsSync, mkdirSync, readFileSync, renameSync, writeFileSync} from 'node:fs';
import {basename, dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const OLD_CLIENT_LIMIT = 536870912;
const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const DEFAULT_MANIFEST = join(ROOT, 'release', 'client.json');
const DOWNLOADS = 'https://github.com/xiangwu738-design/Chao/releases/download/';
const args = process.argv.slice(2);
const option = name => { const index = args.indexOf(name); return index < 0 ? null : args[index + 1]; };
const fail = message => { console.error(message); process.exit(1); };

const MANIFEST = option('--out') ?? DEFAULT_MANIFEST;
const version = option('--version'), build = Number(option('--build')), keyFile = option('--key'), notesFile = option('--notes');
if (!/^\d+\.\d+\.\d+$/.test(version ?? '')) fail('--version 需为 x.y.z。');
if (!Number.isSafeInteger(build) || build < 900) fail('--build 需为不小于 900 的整数。');
if (!keyFile || !existsSync(keyFile)) fail('--key 需指向签名私钥。');
const key = readFileSync(keyFile);
const publicKey = createPublicKey(key);
if (publicKey.export({type: 'spki', format: 'pem'}).toString().trim() !== readFileSync(join(ROOT, 'assets', 'update_public.pem'), 'utf8').replace(/\r/g, '').trim()) fail('私钥与客户端内置的 assets/update_public.pem 不匹配。');

if (existsSync(MANIFEST)) {
  const previous = JSON.parse(readFileSync(MANIFEST, 'utf8'));
  if (!verify('RSA-SHA256', Buffer.from(previous.payload), publicKey, Buffer.from(previous.signature, 'base64'))) fail('现有 release/client.json 签名无效。');
  if (build <= JSON.parse(previous.payload).build) fail('build 必须大于已发布的版本。');
}

const file = (option('--exe') && option('--apk')) ? extension => {
  const path = option(`--${extension}`), name = basename(path);
  if (!existsSync(path)) fail(`找不到 ${path}`);
  if (!new RegExp(`^Frontline-[A-Za-z0-9.-]+\\.${extension}$`).test(name)) fail(`${name} 的文件名需为 Frontline-<版本>.${extension}`);
  const data = readFileSync(path);
  // Clients before 0.19.0 reject the whole manifest when an installer is larger than this.
  if (data.length > OLD_CLIENT_LIMIT) fail(`${name} 有 ${(data.length / 1048576).toFixed(1)} MiB，超过旧客户端接受的 512 MiB，所有玩家都会收不到更新。`);
  return {url: `${DOWNLOADS}v${version}/${name}`, bytes: data.length, sha256: createHash('sha256').update(data).digest('hex')};
} : fail('需要 --exe 和 --apk。');

const notes = notesFile ? readFileSync(notesFile, 'utf8').slice(0, 4000) : '';
const LIVE2D = 'libgd_cubism.windows.release.x86_64.dll';
const files = {exe: file('exe'), apk: file('apk')};
const live2d = option('--live2d');
if (live2d) {
  if (!existsSync(live2d)) fail(`找不到 ${live2d}`);
  if (basename(live2d) !== LIVE2D) fail(`--live2d 的文件名需为 ${LIVE2D}`);
  const data = readFileSync(live2d);
  files.live2d = {url: `${DOWNLOADS}v${version}/${LIVE2D}`, bytes: data.length, sha256: createHash('sha256').update(data).digest('hex')};
}
const patches = {};
const patchBase = option('--patch-base');
for (const platform of ['windows', 'android']) {
  const path = option(`--patch-${platform}`);
  if (!path) continue;
  const base = Number(patchBase);
  if (!Number.isSafeInteger(base) || base < 1900 || base >= build) fail('补丁需要 --patch-base（补丁基于的完整安装包 build，至少 1900，且小于本次 build）。');
  if (!existsSync(path)) fail(`找不到 ${path}`);
  const name = basename(path);
  if (name !== `Frontline-${version}-${platform}.pck`) fail(`补丁文件名需为 Frontline-${version}-${platform}.pck`);
  const data = readFileSync(path);
  patches[platform] = {url: `${DOWNLOADS}v${version}/${name}`, bytes: data.length, sha256: createHash('sha256').update(data).digest('hex'), base_build: base};
}
const payload = JSON.stringify({schema: 2, version, build, published_at: new Date().toISOString(), notes, files, ...(Object.keys(patches).length ? {patches} : {})});
const signature = sign('RSA-SHA256', Buffer.from(payload), key).toString('base64');
mkdirSync(dirname(MANIFEST), {recursive: true});
writeFileSync(`${MANIFEST}.tmp`, `${JSON.stringify({payload, signature})}\n`);
renameSync(`${MANIFEST}.tmp`, MANIFEST);
console.log(JSON.stringify({version, build, files: JSON.parse(payload).files, patches: JSON.parse(payload).patches}, null, 1));
