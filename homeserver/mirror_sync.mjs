// Mirrors 巢战 from GitHub onto homeserver (served by Caddy at https://chao.xiangwu.cc). Run every few minutes.
//   repo/                     sparse checkout of main: release/ (signed update manifest) and data/ (catalog, art, sounds, effects)
//   releases/download/<tag>/  every file the signed manifest names: installers, patch packs, the Live2D extension
//   site/                     the download page (in the xiangwu.cc site style, see syncShell) and status.json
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

const MAIN_SITE = 'https://xiangwu.cc';
const SHELL_FALLBACK = {css: '20261201a', js: '20261201a'};

/** The BHworks site script with its links pointed at xiangwu.cc, since this page is served from another host. */
export function rewriteSiteScript(source) {
  return source
    .replace(/(['"])\/(?=(?:dungeon|chao|blog|status|account|assets|api)\/)/g, `$1${MAIN_SITE}/`)
    .replace(/href="\/"/g, `href="${MAIN_SITE}/"`);
}

/** Keeps a copy of the main site's shell script (site/bh-site.js) in step with xiangwu.cc; the stylesheet is linked
 *  from there directly. When the main site cannot be reached the previous copy and versions stay in use. */
async function syncShell(siteDirectory, log) {
  const statePath = join(siteDirectory, 'shell.json');
  let shell = SHELL_FALLBACK;
  try { shell = {...SHELL_FALLBACK, ...JSON.parse(readFileSync(statePath, 'utf8'))}; } catch {}
  try {
    const page = await (await fetch(`${MAIN_SITE}/chao/`, {signal: AbortSignal.timeout(15000)})).text();
    const css = page.match(/\/assets\/style\.css\?v=([\w.-]{1,40})/)?.[1], js = page.match(/\/assets\/site\.js\?v=([\w.-]{1,40})/)?.[1];
    if (!css || !js) throw new Error('main site page without the shell links');
    if (js !== shell.js || !existsSync(join(siteDirectory, 'bh-site.js'))) {
      const response = await fetch(`${MAIN_SITE}/assets/site.js?v=${js}`, {signal: AbortSignal.timeout(15000)});
      const source = await response.text();
      if (!response.ok || source.length > 262144 || !source.includes('site-nav')) throw new Error(`site.js HTTP ${response.status}`);
      writeFileSync(join(siteDirectory, 'bh-site.js.tmp'), rewriteSiteScript(source));
      renameSync(join(siteDirectory, 'bh-site.js.tmp'), join(siteDirectory, 'bh-site.js'));
      log(`site shell ${shell.js} -> ${js}`);
    }
    shell = {css, js};
    writeFileSync(statePath, JSON.stringify(shell));
  } catch (error) {
    log(`site shell kept: ${error.message}`);
  }
  return shell;
}

/** The download page, in the BHworks site style (shared navigation, footer and components). */
export function downloadPage(release, mirrored, shell = SHELL_FALLBACK) {
  const link = key => {
    const file = releaseFiles({files: {[key]: release.files?.[key]}})[0];
    if (!file) return '#';
    return mirrored.has(`${file.tag}/${file.name}`) ? `/releases/download/${file.tag}/${file.name}` : file.url;
  };
  // The installer may be an older build that updates itself with this release's patch, so show its real name.
  const fileName = (key, fallback) => releaseFiles({files: {[key]: release.files?.[key]}})[0]?.name ?? fallback;
  const size = key => release.files?.[key] ? `${(release.files[key].bytes / 1048576).toFixed(0)} MB` : '';
  const date = String(release.published_at ?? '').slice(0, 10);
  return `<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>巢战 ${escape(release.version)} · 下载 · BHworks</title>
<meta name="description" content="巢战 ${escape(release.version)} 的 Windows 与 Android 安装包下载。">
<meta name="theme-color" content="#8C7A3A">
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 22 22'%3E%3Crect width='22' height='22' rx='5' fill='%238C7A3A'/%3E%3Ccircle cx='11' cy='13' r='6' fill='%23fff'/%3E%3Cline x1='2' y1='15.5' x2='20' y2='15.5' stroke='%238C7A3A' stroke-width='1.4'/%3E%3C/svg%3E">
<link rel="stylesheet" href="${MAIN_SITE}/assets/style.css?v=${escape(shell.css)}">
</head>
<body>
<div class="ap" id="ap" data-nav="chao">
<div class="site-layer">
<div data-site-nav></div>
<main id="main" class="site-page">
<header class="glass-strong ui-panel ui-hero">
<div class="page-head">
<div><h1>巢战 下载</h1><p class="sub">${escape(release.version)} · ${escape(date)}</p></div>
<div class="page-acts">
<a class="btn btn-glass" href="${MAIN_SITE}/chao/">介绍与截图<span class="chev" aria-hidden="true">›</span></a>
<a class="btn btn-glass" href="${MAIN_SITE}/chao/stats/">数据统计<span class="chev" aria-hidden="true">›</span></a>
</div>
</div>
</header>
<section class="glass-deep ui-card" aria-labelledby="h-dl">
<h2 id="h-dl">下载</h2>
<div class="ui-dl">
<a class="pri" href="${escape(link('exe'))}"><b>Windows 版</b><span>${escape(fileName('exe', 'Frontline.exe'))} · ${size('exe')}</span></a>
<a href="${escape(link('apk'))}"><b>Android 版</b><span>${escape(fileName('apk', 'Frontline.apk'))} · ${size('apk')}</span></a>
<a href="https://github.com/xiangwu738-design/Chao/releases" rel="noopener"><b>GitHub 发布页</b><span>历史版本与源码</span></a>
</div>
${fileName('exe', '').includes(release.version) ? '' : `<p class="ui-note" style="margin-top:12px">安装包是上一个完整版本，装好后打开游戏会自动下载 ${escape(release.version)} 的更新包，重启后生效。</p>`}
<p class="ui-note" style="margin-top:12px">已安装的玩家可以在游戏的“设置 → 关于”里直接更新。安装包、更新包和更新清单都有维护者签名，游戏会自动校验。联网对战可以使用 <a href="${MAIN_SITE}/account/">BHworks 账户</a> 登录，也可以游客身份加入。</p>
</section>
<section class="glass-deep ui-card" aria-labelledby="h-online">
<h2 id="h-online">联机状态</h2>
<div class="ui-tiles" id="online" aria-live="polite"><div class="ui-tile"><b>…</b><span>读取中</span></div></div>
</section>
<section class="glass-deep ui-card" aria-labelledby="h-notes">
<h2 id="h-notes">${escape(release.version)} 更新内容</h2>
<div class="ui-prose">${notesHtml(release.notes)}</div>
<p class="ui-note">本页每 5 分钟从 GitHub 同步一次。</p>
</section>
</main>
<div data-site-footer></div>
</div>
</div>
<script src="/bh-site.js?v=${escape(shell.js)}"></script>
<script>
(function () {
  var box = document.getElementById('online');
  function tile(value, label) { return '<div class="ui-tile"><b>' + value + '</b><span>' + label + '</span></div>'; }
  fetch('/relay/health', {cache: 'no-store'}).then(function (r) { return r.json(); }).then(function (h) {
    box.innerHTML = tile(+h.online || 0, '当前在线') + tile(+h.rooms || 0, '开放房间') + tile(+h.matches_live || 0, '进行中对局') + tile(+h.matches_today || 0, '今日对局');
  }).catch(function () { box.innerHTML = tile('—', '联机服务暂时无法连接'); });
})();
</script>
</body>
</html>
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
  const shell = await syncShell(join(root, 'site'), log);
  writeFileSync(join(root, 'site', 'index.html.tmp'), downloadPage(release, mirrored, shell));
  renameSync(join(root, 'site', 'index.html.tmp'), join(root, 'site', 'index.html'));
  writeFileSync(join(root, 'site', 'status.json'), JSON.stringify({version: release.version, build: release.build, commit, synced_at: new Date().toISOString(), files: [...mirrored], failures}, null, 1));
  if (failures.length) process.exitCode = 1;
}

if (process.argv[1]?.endsWith('mirror_sync.mjs')) main().catch(error => { console.error(error.message); process.exit(1); });
