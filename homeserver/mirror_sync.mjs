// Mirrors 巢战 from GitHub onto homeserver (served by Caddy at https://chao.xiangwu.cc). Run every few minutes.
//   repo/                     sparse checkout of main: release/ (signed update manifest) and data/ (catalog, art, sounds, effects)
//   releases/download/<tag>/  every file the signed manifest names: installers, patch packs, the Live2D extension
//   site/                     the download page and status.json
// The manifest is checked against the pinned public key before anything it names is fetched, and every file must
// match the SHA-256 in it, so the mirror can only ever serve what the maintainer signed. Dependency-free (Node 18+).
// node mirror_sync.mjs [--root /srv/chao/mirror] [--key /srv/chao/update_public.pem]
import {execFileSync} from 'node:child_process';
import {createHash, createPublicKey, verify} from 'node:crypto';
import {createWriteStream, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {Readable} from 'node:stream';
import {pipeline} from 'node:stream/promises';

const REPOSITORY = 'https://github.com/xiangwu738-design/Chao.git';
export const DOWNLOAD_PREFIX = 'https://github.com/xiangwu738-design/Chao/releases/download/';
const FILE_NAME = /^(Frontline-[A-Za-z0-9.-]+\.(exe|apk|pck)|libgd_cubism\.windows\.release\.x86_64\.dll)$/;
const TAG = /^[A-Za-z0-9._-]{1,64}$/;
const KEEP_OLD_DAYS = 14;

const option = (name, fallback) => { const index = process.argv.indexOf(name); return index > 0 ? process.argv[index + 1] : fallback; };

/** The release a signed manifest describes, or null when the signature or shape is wrong. */
export function readManifest(text, publicKey) {
  let envelope;
  try { envelope = JSON.parse(text); } catch { return null; }
  if (typeof envelope?.payload !== 'string' || typeof envelope?.signature !== 'string') return null;
  if (!verify('RSA-SHA256', Buffer.from(envelope.payload), publicKey, Buffer.from(envelope.signature, 'base64'))) return null;
  const release = JSON.parse(envelope.payload);
  return release?.schema === 2 && Number.isInteger(release.build) && typeof release.version === 'string' ? release : null;
}

/** [{tag, name, sha256, bytes, url}] for every file the release names; entries that do not look right are skipped. */
export function releaseFiles(release) {
  const entries = [...Object.values(release.files ?? {}), ...Object.values(release.patches ?? {})];
  const files = [];
  for (const entry of entries) {
    const url = String(entry?.url ?? '');
    if (!url.startsWith(DOWNLOAD_PREFIX) || url.includes('?') || url.includes('#') || url.includes('..')) continue;
    const [tag, name, extra] = url.slice(DOWNLOAD_PREFIX.length).split('/');
    if (extra !== undefined || !TAG.test(tag ?? '') || !FILE_NAME.test(name ?? '') || !/^[0-9a-f]{64}$/.test(String(entry.sha256)) || !Number.isInteger(entry.bytes)) continue;
    files.push({tag, name, sha256: entry.sha256, bytes: entry.bytes, url});
  }
  return files;
}

function syncRepository(directory, log) {
  const git = (...args) => execFileSync('git', args, {cwd: directory, stdio: ['ignore', 'pipe', 'pipe'], encoding: 'utf8'});
  if (!existsSync(join(directory, '.git'))) {
    mkdirSync(directory, {recursive: true});
    execFileSync('git', ['clone', '--depth', '1', '--filter=blob:none', '--sparse', REPOSITORY, directory], {stdio: 'ignore'});
    git('sparse-checkout', 'set', '--no-cone', '/release/', '/data/');
  }
  const before = git('rev-parse', 'HEAD').trim();
  git('fetch', '--depth', '1', 'origin', 'main');
  git('reset', '--hard', 'FETCH_HEAD');
  const after = git('rev-parse', 'HEAD').trim();
  if (before !== after) log(`repo ${before.slice(0, 7)} -> ${after.slice(0, 7)}`);
  return after;
}

async function download(file, target, log) {
  const part = `${target}.part`;
  const response = await fetch(file.url, {redirect: 'follow', signal: AbortSignal.timeout(30 * 60 * 1000)});
  if (!response.ok || !response.body) throw new Error(`${file.name}: HTTP ${response.status}`);
  const hash = createHash('sha256');
  let bytes = 0;
  const counted = Readable.fromWeb(response.body).map(chunk => { hash.update(chunk); bytes += chunk.length; if (bytes > file.bytes) throw new Error(`${file.name}: larger than the manifest says`); return chunk; });
  await pipeline(counted, createWriteStream(part));
  const digest = hash.digest('hex');
  if (bytes !== file.bytes || digest !== file.sha256) { rmSync(part, {force: true}); throw new Error(`${file.name}: checksum mismatch`); }
  renameSync(part, target);
  writeFileSync(`${target}.sha256`, digest);
  log(`mirrored ${file.tag}/${file.name} (${(bytes / 1048576).toFixed(1)} MB)`);
}

const escape = text => String(text).replace(/[&<>"]/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'})[c]);

/** Release notes are a small Markdown subset: headings, bullets, bold and code. */
function notesHtml(notes) {
  const inline = text => escape(text).replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>').replace(/`([^`]+)`/g, '<code>$1</code>');
  const out = [];
  let list = 0;
  for (const raw of String(notes ?? '').split('\n')) {
    const bullet = raw.match(/^(\s*)- (.*)$/);
    const depth = bullet ? Math.floor(bullet[1].length / 2) + 1 : 0;
    while (list > depth) { out.push('</ul>'); list--; }
    while (list < depth) { out.push('<ul>'); list++; }
    if (bullet) out.push(`<li>${inline(bullet[2])}</li>`);
    else if (raw.startsWith('## ')) out.push(`<h3>${inline(raw.slice(3))}</h3>`);
    else if (raw.trim() && !raw.startsWith('巢战 ')) out.push(`<p>${inline(raw)}</p>`);
  }
  while (list-- > 0) out.push('</ul>');
  return out.join('\n');
}

export function downloadPage(release, mirrored) {
  const link = key => {
    const file = releaseFiles({files: {[key]: release.files?.[key]}})[0];
    if (!file) return '#';
    return mirrored.has(`${file.tag}/${file.name}`) ? `/releases/download/${file.tag}/${file.name}` : file.url;
  };
  const size = key => release.files?.[key] ? `${(release.files[key].bytes / 1048576).toFixed(0)} MB` : '';
  const date = String(release.published_at ?? '').slice(0, 10);
  return `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>巢战 ${escape(release.version)} · 下载</title>
<style>
body{margin:0;background:#14181d;color:#e6e1d6;font:16px/1.7 "Microsoft YaHei","PingFang SC",system-ui,sans-serif}
main{max-width:760px;margin:0 auto;padding:48px 22px 64px}
h1{font-size:40px;margin:0;letter-spacing:4px}h1 small{font-size:16px;color:#c9a45c;letter-spacing:1px;margin-left:12px}
.lead{color:#9aa3ad;margin:6px 0 28px}
.downloads{display:flex;flex-wrap:wrap;gap:14px;margin-bottom:12px}
.downloads a{flex:1 1 220px;display:block;padding:16px 20px;border:1px solid #c9a45c;border-radius:8px;color:#14181d;background:#c9a45c;text-decoration:none;font-weight:bold}
.downloads a span{display:block;font-weight:normal;font-size:13px;opacity:.75}
.downloads a.secondary{background:transparent;color:#e6e1d6;border-color:#3b434d}
.hint{color:#9aa3ad;font-size:14px}
section{margin-top:34px;padding-top:8px;border-top:1px solid #2a3038}
h3{color:#c9a45c;margin:22px 0 6px;font-size:18px}code{background:#232931;padding:1px 5px;border-radius:4px}
footer{margin-top:40px;color:#6d7680;font-size:13px}a{color:#c9a45c}
</style></head><body><main>
<h1>巢战<small>${escape(release.version)} · ${escape(date)}</small></h1>
<p class="lead">回合制战线卡牌对战。玩家设计卡牌，通过 GitHub 投稿入库。</p>
<div class="downloads">
<a href="${escape(link('exe'))}">Windows 版<span>Frontline-${escape(release.version)}.exe · ${size('exe')}</span></a>
<a href="${escape(link('apk'))}">Android 版<span>Frontline-${escape(release.version)}.apk · ${size('apk')}</span></a>
<a class="secondary" href="https://github.com/xiangwu738-design/Chao/releases">GitHub 发布页<span>历史版本与源码</span></a>
</div>
<p class="hint">已安装的玩家可以在游戏的“设置 → 关于”里直接更新。安装包与更新清单都有维护者签名，游戏会自动校验。</p>
<section>${notesHtml(release.notes)}</section>
<footer>BHworks · 本页每 5 分钟从 GitHub 同步一次</footer>
</main></body></html>
`;
}

async function main() {
  const root = option('--root', '/srv/chao/mirror');
  const publicKey = createPublicKey(readFileSync(option('--key', '/srv/chao/update_public.pem')));
  const log = message => console.log(new Date().toISOString(), message);
  const commit = syncRepository(join(root, 'repo'), log);
  const release = readManifest(readFileSync(join(root, 'repo', 'release', 'client.json'), 'utf8'), publicKey);
  if (!release) throw new Error('release/client.json is not signed by the pinned key; nothing was mirrored');
  const files = releaseFiles(release), wanted = new Set(), mirrored = new Set(), failures = [];
  for (const file of files) {
    const directory = join(root, 'releases', 'download', file.tag), target = join(directory, file.name);
    wanted.add(`${file.tag}/${file.name}`);
    mkdirSync(directory, {recursive: true});
    const done = existsSync(target) && existsSync(`${target}.sha256`) && readFileSync(`${target}.sha256`, 'utf8') === file.sha256 && statSync(target).size === file.bytes;
    try {
      if (!done) await download(file, target, log);
      mirrored.add(`${file.tag}/${file.name}`);
    } catch (error) {
      failures.push(error.message);
      log(`failed ${error.message}`);
    }
  }
  // Older releases stay a while for players who are mid-download, then go.
  const releases = join(root, 'releases', 'download');
  for (const tag of existsSync(releases) ? readdirSync(releases) : []) {
    for (const name of readdirSync(join(releases, tag))) {
      const path = join(releases, tag, name), key = `${tag}/${name.replace(/\.(sha256|part)$/, '')}`;
      if (!wanted.has(key) && Date.now() - statSync(path).mtimeMs > KEEP_OLD_DAYS * 86400000) rmSync(path, {force: true});
    }
    if (!readdirSync(join(releases, tag)).length) rmSync(join(releases, tag), {recursive: true, force: true});
  }
  mkdirSync(join(root, 'site'), {recursive: true});
  writeFileSync(join(root, 'site', 'index.html.tmp'), downloadPage(release, mirrored));
  renameSync(join(root, 'site', 'index.html.tmp'), join(root, 'site', 'index.html'));
  writeFileSync(join(root, 'site', 'status.json'), JSON.stringify({version: release.version, build: release.build, commit, synced_at: new Date().toISOString(), files: [...mirrored], failures}, null, 1));
  if (failures.length) process.exitCode = 1;
}

if (process.argv[1]?.endsWith('mirror_sync.mjs')) main().catch(error => { console.error(error.message); process.exit(1); });
