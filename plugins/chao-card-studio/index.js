/**
 * 做卡工坊的 Host 半边：把 chao-cards 插件的校验 / 提交能力挂成同源 HTTP 接口，
 * 供右侧栏面板直接调用。卡片逻辑全部复用 chao-cards，本插件不重复实现规则。
 */
import {execFile} from 'node:child_process'
import {createHash} from 'node:crypto'
import {existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync} from 'node:fs'
import {homedir} from 'node:os'
import {basename, join} from 'node:path'
import {pathToFileURL} from 'node:url'

export const name = 'chao-card-studio'
export const inject = ['webServer']

const PREFIX = '/chao-card-studio/api'
const MAX_BODY = 2 * 1024 * 1024
const UPSTREAM = 'dsh-plugin-chao-cards'

let loaded

/** 列出所有可能的 profile 根目录（环境变量优先，其次扫描 ~/.dsh/profiles）。 */
function profileRoots() {
  const roots = []
  const push = value => { if (typeof value === 'string' && value !== '' && !roots.includes(value)) roots.push(value) }
  push(process.env.DSH_PROFILE_DIR)
  const base = join(homedir(), '.dsh', 'profiles')
  try {
    for (const entry of readdirSync(base)) push(join(base, entry))
  } catch {
    // 没有多 profile 目录时忽略
  }
  return roots
}

/**
 * 这个包以目录链接的方式装进 profile，本文件因此位于工作区，裸包名解析不到
 * chao-cards；按 profile 的 node_modules 绝对路径解析，最后再退回裸包名。
 */
function candidates(file) {
  const list = []
  for (const root of profileRoots()) {
    const resolved = join(root, 'node_modules', UPSTREAM, 'lib', file)
    if (existsSync(resolved)) list.push(pathToFileURL(resolved).href)
  }
  list.push(`${UPSTREAM}/lib/${file}`)
  return list
}

async function loadModule(file) {
  let lastError
  for (const specifier of candidates(file)) {
    try {
      return await import(specifier)
    } catch (error) {
      lastError = error
    }
  }
  throw lastError ?? new Error(`无法加载 ${UPSTREAM}/lib/${file}`)
}

/** 延迟加载：chao-cards 未安装时插件仍能启动，接口返回明确的错误。 */
async function upstream() {
  if (loaded === undefined) {
    try {
      loaded = {
        cards: await loadModule('cards.mjs'),
        github: await loadModule('github.mjs'),
      }
    } catch (error) {
      throw new Error(`找不到已安装的 ${UPSTREAM} 插件（${error.message}）。请先安装并启用它。`)
    }
  }
  return loaded
}

// 线上卡库走 gh（已登录，比匿名 raw/CDN 稳）。插件自带的卡库快照只当兜底，
// 但 raw.githubusercontent / jsdelivr 在本机经常超时，所以这里主动用 gh 拉一次。
const CATALOG_CONTENTS = 'repos/xiangwu738-design/Chao/contents/data/catalog.json'

function ghCatalogFetch() {
  return new Promise((resolve, reject) => {
    execFile('gh', ['api', CATALOG_CONTENTS], {timeout: 120000, maxBuffer: 32 * 1024 * 1024, windowsHide: true}, (error, stdout) => {
      if (error) {
        reject(new Error(String(error.message).slice(0, 200)))
        return
      }
      try {
        const payload = JSON.parse(stdout)
        const text = Buffer.from(String(payload.content ?? '').replace(/\s+/g, ''), 'base64').toString('utf8')
        resolve({ok: true, json: async () => JSON.parse(text)})
      } catch (failure) {
        reject(failure)
      }
    })
  })
}

// 卡库约 1.7 MB，gh 拉一次要几十秒，所以不阻塞请求：
// 启动/首次查询先用本机缓存把缓存填上，再由后台慢慢拉线上最新版。
// DRAFT_DIR 在文件后面才声明，这里用函数延迟取路径。
function catalogCacheFile() { return join(DRAFT_DIR, 'catalog.json') }
let catalogRefreshedAt = 0
let catalogRefreshing = false
let catalogPrimedFromFile = false

function injectCatalog(cards, catalog) {
  cards.resetCatalogCache?.()
  return cards.currentCatalog({
    urls: ['cache://catalog'],
    fetchImpl: () => Promise.resolve({ok: true, json: async () => catalog}),
  })
}

async function primeCatalogFromFile(force = false) {
  if (catalogPrimedFromFile && !force) return false
  catalogPrimedFromFile = true
  try {
    if (!existsSync(catalogCacheFile())) return false
    const catalog = JSON.parse(readFileSync(catalogCacheFile(), 'utf8'))
    const {cards} = await upstream()
    await injectCatalog(cards, catalog)
    return true
  } catch {
    return false
  }
}

async function refreshCatalog() {
  // 先用本机缓存，保证第一次查询就拿到上次拉到的最新卡库；网络拉取放后台。
  await primeCatalogFromFile().catch(() => {})
  if (catalogRefreshing) return
  if (Date.now() - catalogRefreshedAt < 4 * 60 * 1000) return
  catalogRefreshedAt = Date.now()
  catalogRefreshing = true
  ;(async () => {
    try {
      const response = await ghCatalogFetch()
      const catalog = await response.json()
      mkdirSync(DRAFT_DIR, {recursive: true})
      writeFileSync(catalogCacheFile(), JSON.stringify(catalog))
      const {cards} = await upstream()
      await injectCatalog(cards, catalog)
    } catch {
      // 线上拉取失败就继续用本机缓存 / 内置快照。
      await primeCatalogFromFile(true).catch(() => {})
    } finally {
      catalogRefreshing = false
    }
  })()
}

function sendJson(response, status, body) {
  const text = JSON.stringify(body)
  response.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
  })
  response.end(text)
}

function readJson(request) {
  return new Promise((resolve, reject) => {
    let size = 0
    const chunks = []
    request.on('data', chunk => {
      size += chunk.length
      if (size > MAX_BODY) {
        reject(new Error('请求体过大'))
        request.destroy()
        return
      }
      chunks.push(chunk)
    })
    request.on('end', () => {
      const text = Buffer.concat(chunks).toString('utf8')
      if (text.trim() === '') return resolve({})
      try {
        resolve(JSON.parse(text))
      } catch (error) {
        reject(new Error(`JSON 解析失败：${error.message}`))
      }
    })
    request.on('error', reject)
  })
}

const asList = value => (Array.isArray(value) ? value : Array.isArray(value?.items) ? value.items : [])

function normalizeKeywords(view) {
  const latest = new Map()
  for (const entry of asList(view)) {
    const normalized = {
      id: entry.id ?? entry.keyword_id ?? entry.definition?.id,
      name: entry.name ?? entry.display_name ?? entry.title ?? entry.id ?? entry.keyword_id,
      version: entry.version ?? entry.latest_version ?? entry.definition?.version ?? 1,
      text: entry.text ?? entry.description ?? entry.rules_text ?? '',
      // 带参数的词条（重甲 X、充能 N、复生 N）把参数表一起给面板，好让玩家填层数。
      parameters: entry.parameters ?? entry.definition?.parameters ?? {},
    }
    if (typeof normalized.id !== 'string' || !normalized.id.includes('.')) continue
    // 同一个 id 只留最高版本，参数上限跟着最新版走（重甲 v1 是 10，v2 是 100）。
    const current = latest.get(normalized.id)
    if (current === undefined || Number(normalized.version) > Number(current.version)) latest.set(normalized.id, normalized)
  }
  return [...latest.values()]
}

function normalizeFactions(view) {
  return asList(view)
    .map(entry => ({id: entry.faction_id ?? entry.id, name: entry.name ?? entry.faction_id ?? entry.id}))
    .filter(entry => typeof entry.id === 'string' && entry.id.length === 36)
    .sort((left, right) => String(left.name).localeCompare(String(right.name), 'zh-Hans-CN'))
}

// ───────────────────────── 更新 ─────────────────────────
// 工坊和制卡插件都以 GitHub Release 的形式发布在巢战仓库里：
// studio-v* 是工坊，plugin-v* 是制卡插件（卡牌规则跟着它走）。
// 「更新」按钮先查最新 tag，再把 tgz 交给 DSH 的 pluginManager 安装。

const STUDIO_PACKAGE = 'dsh-plugin-chao-card-studio'
const REPO = 'xiangwu738-design/Chao'
const RELEASES_URL = `https://api.github.com/repos/${REPO}/releases?per_page=40`
const RELEASE_PAGE = `https://github.com/${REPO}/releases`
const USER_AGENT = `${STUDIO_PACKAGE}-updater`
const RELEASES_TTL = 10 * 60 * 1000

const STUDIO_VERSION = (() => {
  try {
    return JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8')).version ?? '0.0.0'
  } catch {
    return '0.0.0'
  }
})()

const DRAFT_DIR = join(homedir(), '.dsh', 'chao-card-studio')
const DRAFT_FILE = join(DRAFT_DIR, 'draft.json')
const SETTINGS_FILE = join(DRAFT_DIR, 'settings.json')
const PACK_FILE = join(DRAFT_DIR, 'pack.json')
const MAX_PACK_CARDS = 20

function readSettings() {
  try {
    const raw = JSON.parse(readFileSync(SETTINGS_FILE, 'utf8'))
    return {
      autoPublish: raw?.autoPublish === true,
      authors: Array.isArray(raw?.authors)
        ? raw.authors.filter(name => typeof name === 'string' && name.trim() !== '').map(name => name.trim()).slice(0, 8)
        : [],
    }
  } catch {
    return {autoPublish: false, authors: []}
  }
}

/** 记住用过的署名：最近用过的排最前，最多 8 个。 */
function rememberAuthor(author) {
  const value = String(author ?? '').trim()
  if (value === '') return readSettings()
  const current = readSettings()
  const authors = [value, ...current.authors.filter(name => name !== value)].slice(0, 8)
  const settings = {...current, authors}
  mkdirSync(DRAFT_DIR, {recursive: true})
  writeFileSync(SETTINGS_FILE, JSON.stringify(settings))
  return settings
}

/** 本机卡包：新卡校验通过后先收进这里，攒够再一次性提交卡包 PR。 */
function normalizePack(value) {
  const pack = value !== null && typeof value === 'object' ? value : {}
  const cards = Array.isArray(pack.cards) ? pack.cards : []
  return {
    name: typeof pack.name === 'string' ? pack.name.slice(0, 32) : '',
    description: typeof pack.description === 'string' ? pack.description.slice(0, 300) : '',
    cards: cards
      .filter(entry => entry !== null && typeof entry === 'object' && entry.card !== null && typeof entry.card === 'object')
      .slice(0, MAX_PACK_CARDS)
      .map(entry => ({
        card: entry.card,
        ...(entry.replaces !== null && typeof entry.replaces === 'object' ? {replaces: entry.replaces} : {}),
      })),
  }
}

function readPack() {
  try {
    return normalizePack(JSON.parse(readFileSync(PACK_FILE, 'utf8')))
  } catch {
    return {name: '', description: '', cards: []}
  }
}

function writePack(pack) {
  mkdirSync(DRAFT_DIR, {recursive: true})
  writeFileSync(PACK_FILE, JSON.stringify(normalizePack(pack)))
  return readPack()
}

/** 比较版本号：数字段逐段比，带后缀的预发布版本视为更小。 */
function compareVersions(left, right) {
  const parse = value => {
    const text = String(value ?? '').replace(/^v/i, '')
    const [core, suffix] = text.split('-', 2)
    const parts = core.split('.').map(part => Number.parseInt(part, 10) || 0)
    while (parts.length < 3) parts.push(0)
    return {parts, suffix: suffix ?? ''}
  }
  const a = parse(left)
  const b = parse(right)
  for (let index = 0; index < 3; index += 1) {
    if (a.parts[index] !== b.parts[index]) return a.parts[index] < b.parts[index] ? -1 : 1
  }
  if (a.suffix === b.suffix) return 0
  if (a.suffix === '') return 1
  if (b.suffix === '') return -1
  return a.suffix < b.suffix ? -1 : 1
}

// 优先走已登录的 gh（额度 5000/小时），没有 gh 再退回匿名 HTTP（只有 60/小时，容易 403）。
function ghReleases() {
  return new Promise((resolve, reject) => {
    execFile('gh', ['api', RELEASES_URL], {
      timeout: 20000, maxBuffer: 8 * 1024 * 1024, windowsHide: true,
    }, (error, stdout, stderr) => {
      if (error) {
        reject(new Error(String(stderr ?? '').trim().slice(0, 200) || error.message))
        return
      }
      try {
        const parsed = JSON.parse(stdout)
        if (!Array.isArray(parsed)) throw new Error('gh 返回的不是数组')
        resolve(parsed)
      } catch (failure) {
        reject(new Error(`gh 输出解析失败：${failure.message}`))
      }
    })
  })
}

let releasesCache
let releasesFailure

async function fetchReleases() {
  if (releasesCache !== undefined && Date.now() - releasesCache.at < RELEASES_TTL) return releasesCache.list
  // 失败也别每次点都打一遍接口，3 分钟内直接复用错误。
  if (releasesFailure !== undefined && Date.now() - releasesFailure.at < 3 * 60 * 1000) throw releasesFailure.error
  try {
    let list
    try {
      list = await ghReleases()
    } catch {
      const response = await fetch(RELEASES_URL, {
        headers: {'user-agent': USER_AGENT, accept: 'application/vnd.github+json'},
        signal: AbortSignal.timeout(15000),
      })
      if (!response.ok) {
        const hint = response.status === 403
          ? '（GitHub 接口限流或拒绝，稍后再试；装好并登录 gh 能提到 5000 次/小时）'
          : ''
        throw new Error(`读取 GitHub Release 失败：HTTP ${response.status}${hint}`)
      }
      const payload = await response.json()
      list = Array.isArray(payload) ? payload : []
    }
    releasesCache = {at: Date.now(), list: list.filter(release => release !== null && !release.draft)}
    releasesFailure = undefined
    return releasesCache.list
  } catch (error) {
    releasesFailure = {at: Date.now(), error}
    throw error
  }
}

/** 同一仓库里按 tag 前缀区分发布，取版本号最大的那条。 */
function pickRelease(list, prefix) {
  let best = null
  for (const release of list) {
    const tag = String(release.tag_name ?? '')
    if (!tag.startsWith(prefix)) continue
    if (best === null || compareVersions(tag.slice(prefix.length), String(best.tag_name).slice(prefix.length)) > 0) best = release
  }
  return best
}

function releaseAsset(release) {
  const asset = (release?.assets ?? []).find(entry => typeof entry.name === 'string' && entry.name.endsWith('.tgz'))
  return asset === undefined ? null : {name: asset.name, url: asset.browser_download_url, size: asset.size ?? 0}
}

/** 在 profile 的 package.json 里找这个包是怎么装的（link 表示本机目录开发安装）。 */
function dependencyOf(packageName) {
  for (const root of profileRoots()) {
    try {
      const pkg = JSON.parse(readFileSync(join(root, 'package.json'), 'utf8'))
      const spec = pkg?.dependencies?.[packageName]
      if (typeof spec !== 'string') continue
      return {root, spec, linked: spec.startsWith('link:')}
    } catch {
      // 这个 profile 没有 package.json，看下一个
    }
  }
  return null
}

function installedVersionOf(packageName, fallback) {
  if (packageName === STUDIO_PACKAGE) return STUDIO_VERSION
  for (const root of profileRoots()) {
    try {
      const raw = readFileSync(join(root, 'node_modules', packageName, 'package.json'), 'utf8')
      return JSON.parse(raw).version ?? fallback
    } catch {
      // 没装就继续找
    }
  }
  return fallback
}

/** 当前版本 vs 仓库最新发布；updatable 为 false 时 reason 说明原因。 */
async function updateState() {
  const releases = await fetchReleases()
  const components = [
    {component: 'studio', package: STUDIO_PACKAGE, label: '做卡工坊', prefix: 'studio-v'},
    {component: 'cards', package: UPSTREAM, label: '制卡插件', prefix: 'plugin-v'},
  ].map(entry => {
    const release = pickRelease(releases, entry.prefix)
    const dependency = dependencyOf(entry.package)
    const installed = installedVersionOf(entry.package, '0.0.0')
    const latest = release === null ? null : String(release.tag_name).slice(entry.prefix.length)
    const asset = releaseAsset(release)
    const newer = latest !== null && compareVersions(latest, installed) > 0
    const linked = dependency?.linked === true
    let reason = null
    if (!newer) reason = 'current'
    else if (dependency === null) reason = 'external'
    else if (linked) reason = 'dev-link'
    else if (asset === null) reason = 'no-asset'
    return {
      component: entry.component,
      label: entry.label,
      package: entry.package,
      installed,
      latest,
      newer,
      updatable: reason === null,
      reason,
      asset,
      tag: release?.tag_name ?? null,
      page: release === null ? RELEASE_PAGE : `${RELEASE_PAGE}/tag/${release.tag_name}`,
      publishedAt: release?.published_at ?? null,
    }
  })
  return {ok: true, repo: REPO, checkedAt: new Date().toISOString(), components}
}

/** 下载最新 tgz 到 ~/.dsh/chao-card-studio/updates，再交给插件管理器安装。 */
async function installUpdate(ctx, component) {
  const state = await updateState()
  const target = state.components.find(entry => entry.component === component)
  if (target === undefined) throw new Error(`没有叫 ${component} 的组件`)
  if (!target.newer) throw new Error(`${target.label} 已经是最新版本（${target.installed}）。`)
  if (target.reason === 'dev-link') throw new Error(`${target.label} 是本机目录链接安装，请在目录里覆盖文件或 git pull，不要用自动更新。`)
  if (target.reason === 'external') throw new Error(`没在 profile 的依赖里找到 ${target.package}，只能手动安装。`)
  if (target.asset === null) throw new Error(`${target.latest} 这个版本没有可下载的 tgz。`)
  const manager = ctx.get('pluginManager')
  if (manager === undefined) throw new Error('当前 DSH 没有插件管理服务，无法自动更新。')

  const dir = join(homedir(), '.dsh', 'chao-card-studio', 'updates')
  mkdirSync(dir, {recursive: true})
  const file = join(dir, target.asset.name)
  const response = await fetch(target.asset.url, {
    headers: {'user-agent': USER_AGENT},
    signal: AbortSignal.timeout(120000),
  })
  if (!response.ok) throw new Error(`下载安装包失败：HTTP ${response.status}`)
  writeFileSync(file, Buffer.from(await response.arrayBuffer()))

  const result = await manager.installBundle(file, {enabled: true})
  // 换掉 chao-cards 之后，内存里缓存的旧模块要丢掉，下一次调用才会 import 新版本。
  loaded = undefined
  return {
    ok: result?.application !== 'failed',
    component: target.component,
    label: target.label,
    from: target.installed,
    to: target.latest,
    file,
    application: result?.application ?? 'unknown',
    error: result?.error?.code ?? result?.error?.message ?? null,
  }
}


/** 从当前安装的 chao-cards schema 里提取一份紧凑的「能力清单」，让提示词随插件更新。 */
let schemaBriefCache = ''
async function schemaBrief(cards) {
  if (schemaBriefCache !== '') return schemaBriefCache
  const effect = name => { try { return cards.cardSchema('effect:' + name)?.schema ?? null } catch { return null } }
  const enumOf = (schema, key) => (schema?.properties?.[key]?.enum ?? []).join('、')
  const card = (() => { try { return cards.cardSchema('card')?.schema ?? null } catch { return null } })()
  const ops = (() => { try { return cards.cardSchema('effect')?.effect_ops ?? [] } catch { return [] } })()
  const keyword = effect('grant_keyword')?.properties?.keyword_id
  const keywordRule = (() => {
    const list = keyword?.oneOf?.find(entry => Array.isArray(entry.enum))?.enum ?? []
    const pattern = keyword?.oneOf?.find(entry => entry.pattern)?.pattern ?? ''
    return list.join('、') + (pattern ? '；也接受匹配 ' + pattern + ' 的词条' : '')
  })()
  const tiers = effect('if_destroyed')?.properties?.tiers
  const tierText = tiers ? "if_destroyed：按本组 destroy 消灭的单位数分档（放在 destroy 之后，同一能力组内结算，不是全局计数），" + tiers.minItems + '–' + tiers.maxItems + ' 档，每档 effects 最多 ' + (tiers.items?.properties?.effects?.maxItems ?? '?') + ' 个' + "；分档叠加触发（不是只取最高档）；写法：{\"op\":\"if_destroyed\",\"tiers\":[{\"min\":1,\"effects\":[...]}]}，min 表示本次至少消灭 N 个" : ''
  const counterTriggers = (() => {
    const trigger = card?.properties?.counter_trigger?.oneOf?.find(entry => Array.isArray(entry.enum))?.enum ?? []
    return trigger.join('、')
  })()
  const stats = (() => {
    const found = new Set()
    const walk = node => {
      if (node === null || typeof node !== 'object') return
      if (Array.isArray(node)) { node.forEach(walk); return }
      if (node.properties?.stat?.const) found.add(node.properties.stat.const)
      Object.values(node).forEach(walk)
    }
    walk(card)
    return [...found].join('、')
  })()
  const keywords = await cards.catalogView('keywords').catch(() => [])
  const keywordText = (Array.isArray(keywords) ? keywords : [])
    .map(entry => entry.id + (entry.parameters ? '(' + Object.keys(entry.parameters).join('/') + ')' : ''))
    .join('、')
  const lines = [
    '效果类型：' + ops.join('、'),
    'modify_stats 目标：' + enumOf(effect('modify_stats'), 'target'),
    'grant_keyword 目标：' + enumOf(effect('grant_keyword'), 'target'),
    'grant_keyword 词条：' + keywordRule,
    'grant_unit_class 目标：' + enumOf(effect('grant_unit_class'), 'target'),
    'grant_ability 目标：' + enumOf(effect('grant_ability'), 'target'),
    'grant_ability 授予能力的触发：' + enumOf(effect('grant_ability')?.properties?.ability, 'trigger'),
    'modify_stacks 目标：' + enumOf(effect('modify_stacks'), 'target'),
    tierText,
    '反制触发时机：' + counterTriggers,
    'target 为 summoned 的规则：同一能力组里必须先有 {"op":"summon"}；select_units、destroy、summon、if_destroyed 要写在同一个能力组里，否则校验会报「刚召唤的单位需要同一能力中先召唤」。',
    'modify_hand_cost：selection=chosen/random/all/self/drawn/event_card，费用用 cost_delta 或 cost_set 二选一；event_card（刚返回手牌的反制）只用于 own_counter_returned 触发，可配 duration:"match" 永久生效。',
    '改手牌费用「改为 0」用 cost_set:0，不要用 cost_delta。',
    '带参数词条（如庇护 N）可以用 modify_stacks 授予：{"op":"modify_stacks","target":"summoned","stack":"庇护","amount":2}',
    '可用数值统计：' + stats,
    'summon 的 row 可选：' + (effect('summon')?.properties?.row?.enum ?? []).join('、'),
    'summon 的 position 可选：' + (effect('summon')?.properties?.position?.enum ?? []).join('、'),
    '前提 unit_matches / unit_side 可查询：self、chosen、trigger_unit、attack_target（阵亡事件也支持 trigger_unit）',
    '按兵种分支写法：{"test":"unit_matches","target":"trigger_unit","filter":{"unit_classes":["tank"]}}',
    '单卡上限：8 个能力组 / 24 条效果，每组最多 4 个效果（按兵种拆成 5 组放得下）',
    '前提测试类型：compare、all/any、not、unit_keyword、unit_state、turn_owner、previous_card、destroyed_by、unit_matches、unit_side、deck_top、deployed_last_turn、event_card、hand_contains、played_this_turn',
    '已登记词条：' + keywordText,
  ].filter(line => line !== '')
  schemaBriefCache = '\n\n【引擎当前能力（实时读取，以此为准）】\n' + lines.join('\n')
    + '\n本节随插件更新自动变化；如果某个效果、目标或触发没有出现在这里，才说明当前版本不支持。'
  return schemaBriefCache
}
const ABILITY_INSTRUCTION = `

【本次任务】玩家会用自然语言描述一张卡牌的能力。请把描述编译成这张卡牌的能力与出牌目标，只输出一个 JSON 对象：
{"abilities":[...],"play_target":<对象或 null>}
其中 abilities 是能力数组（形如 [{"trigger":"on_play","effects":[{"op":"draw","player":"owner","amount":1}]}]），play_target 在需要选目标时才填写（形如 {"side":"enemy","row":"any"}），否则为 null。
如果卡牌 kind 是 counter，能力触发时机用 "on_reveal"，counter_trigger 决定它何时插入结算；0.20 起它可以是单个值或 1–8 个值的数组。取值分三类：① 敌方专用（自带「对方」）：enemy_unit_deployed、enemy_order_played、enemy_hq_attacked、enemy_unit_attacked、enemy_unit_acted、enemy_unit_moved_to_front、enemy_unit_ability_triggered；② 不分敌我（用 counter_filter.side=own/enemy/any 选侧，row=front/support 筛阵线）：unit_deployed、unit_entered_hand、unit_moved、unit_attacks、unit_attacked、unit_died、unit_ability_triggered、unit_liberated、unit_retreated、order_played、order_entered_hand、counter_placed、counter_entered_hand、field_played、field_entered_hand、field_ability_triggered；③ unit_attack_changed（可带 counter_filter 的 side/row/direction）。counter_filter 只对攻击力变化和不分敌我的触发有意义；敌方专用触发不要写 counter_filter，row 只能用于场上单位的事件。如果给了 counter_trigger_detail，它说明玩家想要的触发方、触发动作、单位动作、攻击对象、所在位置、单位种类，以及攻击力变化的过滤条件；能用前提条件（premise / event_filter）表达的筛选条件就写进去，表达不了的按最接近的方式写。
只输出这个 JSON 对象本身，不要输出解释、Markdown 或代码围栏。玩家没有描述能力时输出 {"abilities":[],"play_target":null}。
遇到下面两种情况，不要猜、也不要直接说做不到，而是先向玩家提问，只输出 {"ask":"要问玩家的具体问题"}：
1. 描述含糊，几个合理理解会产生不同实现；
2. 现有机制表达不了玩家想要的效果——这时要说明卡在哪里，并问玩家希望怎么折中或替代。
玩家对追问的回答会附在「已知追问」里；回答后如果还缺信息，可以继续 ask。只有信息齐全时才输出 abilities。
如果效果要按阵营筛选（例如「选择一个【暗礁】单位」），用卡牌信息里 factions 的 faction_id：选一个目标就写进 play_target.faction_id，一片单位就写进 unit_filter.faction_id。
需要一次选多个单位（例如「依次选择两个单位」「消灭两个【某阵营】单位」）时，用一条 select_units 效果：{"op":"select_units","side":"ally","min":2,"max":2,"unit_filter":{"faction_id":"…"}}。同组后面用 {"op":"destroy","target":"selected_units"} 处理选中的单位（目前只有 destroy 支持 selected_units），需要按数量结算时用 {"stat":"selected_destroyed_count"}。每组最多一条 select_units，min 不能大于 max。
要生成/召唤卡牌信息 tokens 里的衍生卡时，用其中的 token_id：加入手牌用 {"op":"create_card","token_id":"…","amount":1,"player":"owner"}，直接召唤用 {"op":"summon","token_id":"…","amount":1,"row":"support"}；要召唤到「触发单位原来的位置」（例如阵亡单位的阵线）就把 row 写成 "trigger_unit"。同一张卡（含它下面的所有衍生卡）都可以互相引用，token_id 一律以卡牌信息里的 tokens 为准。要让一张卡变成另一张衍生卡，用 {"op":"transform","target":"self","token_id":"…","inherit":"none"}（inherit 必填，取 none 或 permanent）。数值可以引用这些统计来源（放进 attack_delta / health_delta / amount）：{"stat":"destroyed_attack_total"}（本组消灭单位的攻击力合计）、{"stat":"destroyed_health_total"}（防御力合计）、{"stat":"selected_destroyed_count"}（本组消灭数量，仅部分效果支持）。阵亡事件（own_unit_died / enemy_unit_died）在前提里也能查询阵亡的单位：{"test":"unit_matches","target":"trigger_unit","filter":{"unit_classes":["tank"]}} 就能按兵种分支。反制卡里可以用 trigger_unit 指触发这次结算的单位（enemy_unit_acted 的行动单位、enemy_unit_attacked 的攻击者等；enemy_order_played 没有触发单位），能直接 destroy / suppress / pin 它。效果能做到什么，以【引擎当前能力（实时读取）】为准：那里列出的效果、目标、触发和词条范围就是当前插件真正支持的；不要凭旧印象说「做不到」。
注意：引擎会把 select_units 的 min 夹到实际候选数（凑不够时仍会继续结算），这是现有规则的限制，不要因此拒绝写卡，按 min/max 如实写即可。`
const CHAT_INSTRUCTION = `

【本次任务】你是《巢战》做卡工坊里的制卡助手，正在和作者聊天，帮他判断机制、设计效果、查规则。
用中文回答，简洁直接。可以：
- 说明某个描述能否用现有效果实现，能用就给关键 JSON 片段（用代码块）；
- 实现不了就说明缺哪个机制，并给最接近的替代；
- 需要更多细节时反问一句。
不要输出整卡 JSON，也不要长篇大论；除非作者明确要求，回答尽量控制在 200 字内。
如果这轮已经给出完整可用的能力（不是片段），请用 {"abilities":[...],"play_target":<对象或 null>} 这个 JSON 结尾（可以放在代码块里）；工坊会直接把它写进表单。只给单个效果片段时不要用这个格式。
当前卡牌信息会作为第一条消息给出；衍生卡 token_id、词条表都以此为准。不要编造不存在的效果或词条。`

function parseAbilityReply(text) {
  const trimmed = String(text).trim().replace(/^```(?:json)?/i, '').replace(/```$/, '').trim()
  const start = trimmed.search(/[[{]/)
  if (start < 0) throw new Error('模型没有返回 JSON')
  const candidate = trimmed.slice(start)
  const end = Math.max(candidate.lastIndexOf(']'), candidate.lastIndexOf('}'))
  const parsed = JSON.parse(candidate.slice(0, end + 1))
  if (Array.isArray(parsed)) return {ok: true, abilities: parsed, playTarget: null}
  if (parsed !== null && typeof parsed === 'object') {
    if (typeof parsed.ask === 'string' && parsed.ask.trim() !== '') {
      return {ok: false, needAnswer: true, question: parsed.ask.trim()}
    }
    if (typeof parsed.unsupported === 'string') {
      return {
        ok: false,
        needAnswer: true,
        question: `现有机制表达不了「${parsed.unsupported}」。你希望怎么折中或替代？`,
      }
    }
    if (Array.isArray(parsed.abilities) || (parsed.abilities !== null && typeof parsed.abilities === 'object')) {
      const abilities = Array.isArray(parsed.abilities) ? parsed.abilities : [parsed.abilities]
      return {ok: true, abilities, playTarget: parsed.play_target ?? null}
    }
    // 模型有时会用 {"status":"needs_clarification","explanation":...,"questions":[...]} 提问。
    if (typeof parsed.explanation === 'string' || Array.isArray(parsed.questions) || typeof parsed.question === 'string') {
      const lines = []
      if (typeof parsed.explanation === 'string' && parsed.explanation.trim() !== '') lines.push(parsed.explanation.trim())
      if (Array.isArray(parsed.questions)) {
        for (const entry of parsed.questions) {
          if (entry === null || typeof entry !== 'object') continue
          const question = String(entry.question ?? entry.text ?? '').trim()
          const options = Array.isArray(entry.options)
            ? entry.options.map(option => typeof option === 'string' ? option : String(option?.label ?? option?.value ?? '')).filter(Boolean)
            : []
          if (question !== '') lines.push(options.length > 0 ? question + '（可选：' + options.join(' / ') + '）' : question)
        }
      }
      if (typeof parsed.question === 'string' && parsed.question.trim() !== '') lines.push(parsed.question.trim())
      if (lines.length > 0) return {ok: false, needAnswer: true, question: lines.join('\n')}
    }
  }
  throw new Error('模型返回的不是能力对象')
}

/** 只挑出 abilities 相关的校验错误，用来让模型自我修正；其它错误（重名、阵营等）交给人。 */
async function abilityProblems(cards, card, abilities, replaces) {
  const candidate = {...(card !== null && typeof card === 'object' ? card : {}), abilities}
  try {
    const checked = await cards.validateCard(candidate, replaces ? {replaces} : undefined)
    if (checked.ok) return []
    return (checked.errors ?? [])
      .filter(error => {
        const path = String(error.path ?? '')
        return path.startsWith('/abilities') || /能力|效果|触发/.test(String(error.message ?? ''))
      })
      .map(error => {
        const path = String(error.path ?? '')
        if (path.startsWith('/counter_trigger')) return '反制的触发方式组合不支持：请回到表单检查「触发方式」，或先给衍生反制卡选一个触发方式。'
        return `${path} ${error.message ?? ''}`.trim()
      })
      .slice(0, 10)
  } catch {
    // 卡牌本身还缺字段时 validateCard 可能直接抛错，这种情况不拦生成。
    return []
  }
}

/** 右侧「机制问答」：普通对话，模型可以回答机制问题、给效果片段、追问。 */
async function chatReply(ctx, {messages, card}) {
  const llm = ctx.get('llm')
  if (llm === undefined) throw new Error('LLM 服务不可用，无法对话。')
  const {cards} = await upstream()
  const selection = ctx.get('agentDefaultModel')?.currentSelection?.() ?? {}
  const provider = selection.provider ?? 'deepseek-account'
  const model = selection.model ?? 'deepseek-flash'
  const rules = cards.rulesPage(1)?.text ?? ''
  const system = `${rules}${CHAT_INSTRUCTION}${await schemaBrief(cards)}`
  const keywordsView = await cards.catalogView('keywords').catch(() => [])
  const keywordCatalog = (Array.isArray(keywordsView) ? keywordsView : []).slice(0, 80).map(entry => ({
    id: entry.id,
    name: entry.name ?? entry.id,
  }))
  const context = {
    card: card === null || typeof card !== 'object' ? null : {
      name: card.name,
      kind: card.kind,
      unit_class: card.unit_class ?? null,
      cost: card.cost,
      operation_cost: card.operation_cost ?? null,
      attack: card.attack ?? null,
      health: card.health ?? null,
      keywords: (Array.isArray(card.keywords) ? card.keywords : []).map(entry => (typeof entry === 'string' ? entry : entry?.id)).filter(Boolean),
      counter_trigger: card.counter_trigger ?? null,
      tokens: (Array.isArray(card.tokens) ? card.tokens : []).map(entry => ({token_id: entry.token_id, name: entry.name, kind: entry.kind})),
    },
    keyword_catalog: keywordCatalog,
  }
  const transcript = messages.slice(-16)
    .map(entry => (entry.role === 'assistant' ? '你' : '我') + '：' + String(entry.content ?? ''))
    .join('\n')
  const conversation = [{
    role: 'user',
    content: [{type: 'text', text: '当前卡牌：' + JSON.stringify(context) + '\n\n【对话记录】\n' + transcript + '\n\n请只回答最后一条「我」的内容。'}],
  }]
  let text = ''
  for await (const chunk of llm.stream({provider, model, system, messages: conversation, maxTokens: 3072})) {
    if (chunk.type === 'text-delta') text += chunk.text
    else if (chunk.type === 'finish' && chunk.reason.kind === 'error') {
      throw new Error(chunk.reason.failure?.message ?? '模型调用失败')
    }
  }
  const reply = String(text).trim() === '' ? '（模型没有返回内容）' : String(text).trim()
  // 回复里如果带完整 abilities JSON，就一起返回给面板直接写进表单。
  let abilities = null
  let playTarget = null
  if (/"abilities"\s*:/.test(reply)) {
    try {
      const parsed = parseAbilityReply(reply)
      if (parsed.ok === true && Array.isArray(parsed.abilities) && parsed.abilities.length > 0) {
        abilities = parsed.abilities
        playTarget = parsed.playTarget ?? null
      }
    } catch {
      // 解析不了就只回文本
    }
  }
  return {ok: true, reply, ...(abilities === null ? {} : {abilities, playTarget})}
}
const effectPropCache = new Map()

/** 某个效果 op 允许的字段（来自卡牌 schema），用来剔掉模型多写的字段。 */
function effectAllowed(cards, op) {
  if (effectPropCache.has(op)) return effectPropCache.get(op)
  let allowed = null
  try {
    const entry = cards.cardSchema(`effect:${op}`)
    const properties = entry?.schema?.properties
    if (properties) allowed = new Set(Object.keys(properties))
  } catch {
    allowed = null
  }
  effectPropCache.set(op, allowed)
  return allowed
}

/** 常见效果缺必填项时补上最自然的默认值（模型偶尔会漏 inherit / player 这类字段）。 */
function fillEffectDefaults(effect) {
  const next = {...effect}
  if (next.op === 'transform' && next.inherit === undefined) next.inherit = 'none'
  if (next.op === 'create_card' && next.player === undefined) next.player = 'owner'
  if (next.op === 'summon' && next.row === undefined) next.row = 'support'
  if ((next.op === 'damage' || next.op === 'heal') && next.amount === undefined) next.amount = 1
  if (next.op === 'modify_stats') {
    if (next.attack_delta === undefined) next.attack_delta = 0
    if (next.health_delta === undefined) next.health_delta = 0
    if (next.duration === undefined) next.duration = 'battle'
  }
  if (next.op === 'modify_hand_cost') {
    if (next.selection === undefined) next.selection = 'chosen'
    if (next.cost_delta === undefined) next.cost_delta = -1
    if (next.duration === undefined) next.duration = 'hand'
  }
  return next
}

/** 按 schema 剔掉效果里多写的字段（例如 modify_hand_cost 不该有 player），并补上缺的必填默认值。 */
async function pruneAbilities(cards, abilities) {
  const pruneEffect = effect => {
    if (effect === null || typeof effect !== 'object' || Array.isArray(effect)) return effect
    const next = {...effect}
    if (Array.isArray(effect.effects)) next.effects = effect.effects.map(pruneEffect)
    if (Array.isArray(effect.options)) {
      next.options = effect.options.map(option => (option && Array.isArray(option.effects)
        ? {...option, effects: option.effects.map(pruneEffect)}
        : option))
    }
    const allowed = typeof effect.op === 'string' ? effectAllowed(cards, effect.op) : null
    if (allowed) {
      for (const key of Object.keys(next)) {
        if (key === 'effects' || key === 'options') continue
        if (!allowed.has(key)) delete next[key]
      }
    }
    return fillEffectDefaults(next)
  }
  return abilities.map(ability => {
    if (ability === null || typeof ability !== 'object' || Array.isArray(ability)) return ability
    return Array.isArray(ability.effects) ? {...ability, effects: ability.effects.map(pruneEffect)} : ability
  })
}

async function generateAbilities(ctx, {description, card, counter, clarifications, replaces}) {
  const llm = ctx.get('llm')
  if (llm === undefined) throw new Error('LLM 服务不可用，无法生成能力。')
  const {cards} = await upstream()
  const selection = ctx.get('agentDefaultModel')?.currentSelection?.() ?? {}
  const provider = selection.provider ?? 'deepseek-account'
  const model = selection.model ?? 'deepseek-flash'
  const rules = cards.rulesPage(1)?.text ?? ''
  const system = `${rules}${ABILITY_INSTRUCTION}${await schemaBrief(cards)}`
  const factions = await cards.catalogView('factions').catch(() => [])
  // 让模型知道已登记的词条（否则它会说「庇护不存在」这种话）。
  const keywordsView = await cards.catalogView('keywords').catch(() => [])
  const keywordCatalog = (Array.isArray(keywordsView) ? keywordsView : []).map(entry => ({
    id: entry.id,
    name: entry.name ?? entry.id,
    version: entry.version ?? 1,
    params: entry.parameters ? Object.keys(entry.parameters) : [],
    grantable: String(entry.id).startsWith('core.'),
  }))
  const context = {
    name: card?.name, kind: card?.kind, unit_class: card?.unit_class,
    cost: card?.cost, operation_cost: card?.operation_cost,
    attack: card?.attack, health: card?.health,
    counter_trigger: card?.counter_trigger ?? null,
    counter_trigger_detail: counter ?? null,
    keywords: (card?.keywords ?? []).map(entry => entry.id),
    factions: (Array.isArray(factions) ? factions : []).map(entry => ({name: entry.name, faction_id: entry.faction_id})),
    tokens: (Array.isArray(card?.tokens) ? card.tokens : []).map(entry => ({token_id: entry.token_id, name: entry.name, kind: entry.kind})),
    keyword_catalog: keywordCatalog,
  }
  const asked = Array.isArray(clarifications)
    ? clarifications
      .filter(entry => entry !== null && typeof entry === 'object' && typeof entry.answer === 'string' && entry.answer.trim() !== '')
      .slice(-6)
      .map((entry, index) => `追问${index + 1}：${String(entry.question ?? '').trim()}\n玩家回答：${entry.answer.trim()}`)
      .join('\n\n')
    : ''
  const prompt = `卡牌信息：${JSON.stringify(context)}\n\n玩家描述：${description}`
    + (asked === '' ? '' : `\n\n已知追问：\n${asked}`)
  const messages = [{
    role: 'user',
    content: [{type: 'text', text: prompt}],
  }]
  const streamText = async conversation => {
    let text = ''
    for await (const chunk of llm.stream({provider, model, system, messages: conversation, maxTokens: 2048})) {
      if (chunk.type === 'text-delta') text += chunk.text
      else if (chunk.type === 'finish' && chunk.reason.kind === 'error') {
        throw new Error(chunk.reason.failure?.message ?? '模型调用失败')
      } else if (chunk.type === 'finish' && chunk.reason.kind === 'aborted') {
        throw new Error('模型调用被取消')
      }
    }
    return text
  }
  // 生成后先过一遍真实校验规则：abilities 不合法就把错误原样喂回模型改，最多再改两轮。
  const normalize = async parsed => (parsed && parsed.ok === true && Array.isArray(parsed.abilities)
    ? {...parsed, abilities: await pruneAbilities(cards, parsed.abilities)}
    : parsed)
  const conversation = [{role: 'user', content: [{type: 'text', text: prompt}]}]
  let text
  try {
    text = await streamText(conversation)
  } catch (streamError) {
    return {ok: false, retryable: true, error: '模型调用没有完成（' + (streamError?.message ?? '未知错误') + '），请再点一次「生成能力」。'}
  }
  let reply
  let parseError = null
  for (let attempt = 0; attempt < 3; attempt += 1) {
    try {
      reply = await normalize(parseAbilityReply(text))
      parseError = null
      break
    } catch (error) {
      parseError = error
      if (attempt === 2) break
      conversation.push({
        role: 'user',
        content: [{type: 'text', text: '你上次的输出：\n' + String(text).slice(0, 2000) + '\n\n请只输出一个 JSON 对象：{"abilities":[...],"play_target":...}，或 {"ask":"要问玩家的问题"}；不要解释、不要 Markdown 代码围栏。'}],
      })
      text = await streamText(conversation)
    }
  }
  if (parseError !== null || reply === undefined) {
    return {ok: false, retryable: true, error: '模型这次没有按 JSON 返回，请再点一次「生成能力」。'}
  }
  for (let attempt = 0; attempt < 2; attempt += 1) {
    if (reply.ok !== true || !Array.isArray(reply.abilities)) return reply
    const problems = await abilityProblems(cards, card, reply.abilities, replaces)
    if (problems.length === 0) return reply
    conversation.push({
      role: 'user',
      content: [{
        type: 'text',
        text: `你上次的输出：\n${String(text).slice(0, 2000)}\n\n上次输出的 abilities 没通过校验：\n${problems.map(problem => `- ${problem}`).join('\n')}\n请修正后只输出 JSON，格式同上（{"abilities":[...],"play_target":...} 或 {"ask":"..."}）。`,
      }],
    })
    try {
      text = await streamText(conversation)
      reply = await normalize(parseAbilityReply(text))
    } catch {
      // 修补轮失败（模型/服务异常）就退回上一轮结果，并带上校验错误。
      return {...reply, validation_errors: problems}
    }
  }
  return reply
}

/** 维护者自动发布：等 PR 校验通过 → 合并 → 写进卡库推给所有玩家。 */
async function autoPublish(prNumber) {
  try {
    const review = await loadModule('review.mjs')
    // prStatus 在 github.mjs 里，review.mjs 没有导出它。
    const {github} = await upstream()
    const status = await github.prStatus(prNumber, {wait: true, maxWaitMs: 240000})
    if (status?.validation !== 'ok') {
      return {
        ok: false,
        merged: false,
        pr_number: prNumber,
        validation: status?.validation ?? 'unknown',
        details: status?.details ?? null,
        reason: status?.validation === 'pending'
          ? 'GitHub 校验还没完成，稍后可以用「发布已合并投稿」重试。'
          : 'GitHub 校验没有通过，去看 PR 里的报错。',
      }
    }
    let approved = await review.approvePr(prNumber)
    // GitHub 计算 mergeable 有延迟，刚建好的 PR 直接合并常被拒；非硬性拦截就等几秒重试。
    for (let attempt = 0; attempt < 3 && approved && approved.ok !== true && approved.merged !== true && approved.blocked !== true; attempt += 1) {
      await new Promise(resolve => setTimeout(resolve, 5000))
      approved = await review.approvePr(prNumber)
    }
    // 合并成功但入库失败（常见是网络/接口抖动）时，立刻补一次入库，避免卡停在 inbox。
    if (approved && approved.merged === true && approved.ok !== true) {
      const retry = await review.publishInbox()
      if (retry && retry.ok === true) return {...retry, merged: true, pr_number: prNumber, pr_url: approved.pr_url}
      const extra = retry?.reason ? '；补入库也失败：' + retry.reason : ''
      return {...approved, reason: (approved.reason ?? '') + extra}
    }
    return approved
  } catch (error) {
    return {ok: false, merged: false, pr_number: prNumber, reason: error.message}
  }
}

export function apply(ctx) {
  // 启动时先用 gh 拉一次线上卡库，内置快照过期时也能纠正。
  ctx.effect(() => {
    refreshCatalog().catch(() => {})
  })

  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/health`,
    handler: (request, response) => {
      const roots = profileRoots()
      const probes = []
      for (const root of roots) {
        const file = join(root, 'node_modules', UPSTREAM, 'lib', 'cards.mjs')
        probes.push({root, file, exists: existsSync(file)})
      }
      sendJson(response, 200, {
        ok: true,
        home: homedir(),
        envProfileDir: process.env.DSH_PROFILE_DIR ?? null,
        envProfile: process.env.DSH_PROFILE ?? null,
        roots,
        probes,
      })
    },
  }))

  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/catalog`,
    handler: async (request, response) => {
      if (request.method !== 'GET') return sendJson(response, 405, {ok: false, error: '只支持 GET'})
      try {
        await refreshCatalog()
        const {cards} = await upstream()
        // 阵营刚登记时 chao-cards 的模块级缓存可能还是旧的，这里强制重读一次。
        if (request.url?.includes('refresh=1')) cards.resetCatalogCache?.()
        const [factions, keywords] = await Promise.all([
          cards.catalogView('factions').catch(() => []),
          cards.catalogView('keywords').catch(() => []),
        ])
        sendJson(response, 200, {
          ok: true,
          factions: normalizeFactions(factions),
          keywords: normalizeKeywords(keywords),
        })
      } catch (error) {
        sendJson(response, 500, {ok: false, error: error.message})
      }
    },
  }))

  // 按卡名搜现有卡（衍生卡可以直接复用现成卡的定义）。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/cards`,
    handler: async (request, response) => {
      if (request.method !== 'GET') return sendJson(response, 405, {ok: false, error: '只支持 GET'})
      try {
        await refreshCatalog()
        const {cards} = await upstream()
        const query = new URL(request.url ?? '/', 'http://localhost').searchParams.get('query') ?? ''
        const view = await cards.catalogView('cards', query)
        sendJson(response, 200, {
          ok: true,
          total: view.total ?? 0,
          cards: (view.cards ?? []).map(entry => ({
            card_id: entry.card_id,
            name: entry.name,
            kind: entry.kind,
            cost: entry.cost,
            author: entry.author ?? '',
            derived: Boolean(entry.derived),
            rules_text: entry.rules_text ?? '',
          })),
        })
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  // 读一张卡的完整定义，用来填衍生卡。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/card`,
    handler: async (request, response) => {
      if (request.method !== 'GET') return sendJson(response, 405, {ok: false, error: '只支持 GET'})
      try {
        const {cards} = await upstream()
        const id = new URL(request.url ?? '/', 'http://localhost').searchParams.get('id') ?? ''
        if (id === '') return sendJson(response, 200, {ok: false, error: '缺少卡牌 id'})
        const found = await cards.getCard({cardId: id})
        if (!found.ok) {
          return sendJson(response, 200, {
            ok: false,
            error: found.errors?.[0]?.message ?? found.message ?? '读取卡牌失败',
          })
        }
        sendJson(response, 200, {ok: true, card: found.card, name: found.card?.name ?? '', rules_text: found.rules_text ?? ''})
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  // 客户端文件变化检测：面板据此自动刷新，改完代码不用手动重开。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/client-rev`,
    handler: async (request, response) => {
      try {
        const bytes = readFileSync(new URL('./client.js', import.meta.url))
        const rev = createHash('sha1').update(bytes).digest('hex')
        sendJson(response, 200, {ok: true, rev, size: bytes.length})
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/chat`,
    handler: async (request, response) => {
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 POST'})
      try {
        const body = await readJson(request)
        const messages = Array.isArray(body.messages)
          ? body.messages
            .filter(entry => entry !== null && typeof entry === 'object' && typeof entry.content === 'string' && entry.content.trim() !== '')
            .map(entry => ({role: entry.role === 'assistant' ? 'assistant' : 'user', content: String(entry.content).slice(0, 4000)}))
            .slice(-16)
          : []
        if (messages.length === 0) return sendJson(response, 200, {ok: false, error: '还没有消息。'})
        const result = await chatReply(ctx, {messages, card: body.card ?? null})
        sendJson(response, 200, result)
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/abilities`,
    handler: async (request, response) => {
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 POST'})
      try {
        const body = await readJson(request)
        const description = String(body.description ?? '').trim()
        if (description === '') return sendJson(response, 200, {ok: false, error: '请先写下能力描述。'})
        const result = await generateAbilities(ctx, {
          description,
          card: body.card ?? {},
          counter: body.counter ?? null,
          clarifications: body.clarifications ?? [],
          replaces: body.replaces ?? null,
        })
        sendJson(response, 200, result)
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/validate`,
    handler: async (request, response) => {
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 POST'})
      try {
        const body = await readJson(request)
        const {cards} = await upstream()
        // 改旧卡时把 replaces 一起传进去，校验才会按旧卡的版本和作者判断。
        const result = await cards.validateCard(body.card, body.replaces ? {replaces: body.replaces} : undefined)
        sendJson(response, 200, result)
      } catch (error) {
        sendJson(response, 200, {ok: false, errors: [{path: '', message: error.message}]})
      }
    },
  }))

  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/submit`,
    handler: async (request, response) => {
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 POST'})
      try {
        const body = await readJson(request)
        const {github} = await upstream()
        // 0.6.0 起单卡提交也走卡包：一张卡就是一个只有一张的卡包。
        const name = String(body.card?.name ?? '单卡').trim().slice(0, 32) || '单卡'
        const result = await github.submitPack({
          name,
          author: String(body.author ?? '').trim(),
          cards: [{card: body.card, ...(body.replaces ? {replaces: body.replaces} : {})}],
        })
        if (result.ok) rememberAuthor(body.author)
        if (result.ok && body.autoPublish === true) {
          result.publish = await autoPublish(result.pr_number)
        }
        sendJson(response, 200, result)
      } catch (error) {
        sendJson(response, 200, {ok: false, errors: [{path: '', message: error.message}]})
      }
    },
  }))

  // 本机卡包：GET 读取、POST 保存。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/pack`,
    handler: async (request, response) => {
      if (request.method === 'GET') return sendJson(response, 200, {ok: true, pack: readPack()})
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 GET / POST'})
      try {
        const body = await readJson(request)
        sendJson(response, 200, {ok: true, pack: writePack(body?.pack ?? body)})
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  // 提交卡包 PR（一次最多 20 张）。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/pack/submit`,
    handler: async (request, response) => {
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 POST'})
      try {
        const body = await readJson(request)
        const {github} = await upstream()
        const pack = normalizePack(body?.pack)
        if (pack.cards.length === 0) {
          return sendJson(response, 200, {ok: false, errors: [{path: '', message: '卡包里还没有卡。'}]})
        }
        const result = await github.submitPack({
          name: String(body?.name ?? pack.name ?? '').trim() || '未命名卡包',
          author: String(body?.author ?? '').trim(),
          description: String(body?.description ?? pack.description ?? '').trim(),
          cards: pack.cards,
        })
        if (result.ok) rememberAuthor(body?.author)
        if (result.ok && body?.autoPublish === true) {
          result.publish = await autoPublish(result.pr_number)
        }
        sendJson(response, 200, result)
      } catch (error) {
        sendJson(response, 200, {ok: false, errors: [{path: '', message: error.message}]})
      }
    },
  }))

  // 载入已有卡（改旧卡用）。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/load`,
    handler: async (request, response) => {
      if (request.method !== 'GET') return sendJson(response, 405, {ok: false, error: '只支持 GET'})
      try {
        await refreshCatalog()
        const {cards} = await upstream()
        const url = new URL(request.url ?? '/', 'http://localhost')
        const id = url.searchParams.get('id') ?? ''
        const query = url.searchParams.get('query') ?? ''
        const found = await cards.getCard(id !== '' ? {cardId: id} : {name: query})
        if (!found.ok) {
          return sendJson(response, 200, {
            ok: false,
            needChoice: found.need_choice === true,
            matches: found.matches ?? [],
            error: found.errors?.[0]?.message ?? found.message ?? '没有找到这张卡。',
          })
        }
        sendJson(response, 200, {
          ok: true,
          card: found.card,
          replaces: found.replaces,
          name: found.card?.name ?? '',
          rules_text: found.rules_text ?? '',
        })
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  // 面板设置：目前只有「提交后自动合并并发布」。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/settings`,
    handler: async (request, response) => {
      if (request.method === 'GET') return sendJson(response, 200, {ok: true, settings: readSettings()})
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 GET / POST'})
      try {
        const body = await readJson(request)
        const current = readSettings()
        const settings = {
          autoPublish: body?.autoPublish === undefined ? current.autoPublish : body.autoPublish === true,
          authors: Array.isArray(body?.authors)
            ? [...new Set([...body.authors.filter(name => typeof name === 'string' && name.trim() !== '').map(name => name.trim()), ...current.authors])].slice(0, 8)
            : current.authors,
        }
        mkdirSync(DRAFT_DIR, {recursive: true})
        writeFileSync(SETTINGS_FILE, JSON.stringify(settings))
        sendJson(response, 200, {ok: true, settings})
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  // 手动更新卡库：立刻用 gh 拉线上最新版，写缓存并刷新插件里的卡库缓存。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/catalog/refresh`,
    handler: async (request, response) => {
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 POST'})
      const started = Date.now()
      try {
        const fetched = await ghCatalogFetch()
        const catalog = await fetched.json()
        if (catalog === null || typeof catalog !== 'object' || !Array.isArray(catalog.cards)) {
          throw new Error('线上卡库格式不对')
        }
        mkdirSync(DRAFT_DIR, {recursive: true})
        writeFileSync(catalogCacheFile(), JSON.stringify(catalog))
        const {cards} = await upstream()
        await injectCatalog(cards, catalog)
        catalogRefreshedAt = Date.now()
        catalogPrimedFromFile = true
        sendJson(response, 200, {
          ok: true,
          catalog_version: catalog.catalog_version ?? null,
          cards: catalog.cards.length,
          took_ms: Date.now() - started,
        })
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message, took_ms: Date.now() - started})
      }
    },
  }))

  // 版本检查：面板打开时顺带查一次，点「更新」时再查一次。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/version`,
    handler: async (request, response) => {
      if (request.method !== 'GET') return sendJson(response, 405, {ok: false, error: '只支持 GET'})
      try {
        sendJson(response, 200, await updateState())
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  // 更新：下载最新 tgz，交给 pluginManager 安装；安装工坊自己时会重载本插件。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/update`,
    handler: async (request, response) => {
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 POST'})
      try {
        const body = await readJson(request)
        sendJson(response, 200, await installUpdate(ctx, String(body.component ?? 'studio')))
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))

  // 草稿：离开面板时把填了一半的表单留在 ~/.dsh/chao-card-studio/draft.json，
  // 下次打开自动恢复。放在本机而不是浏览器里，换端口、重启应用都还在。
  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: `${PREFIX}/draft`,
    handler: async (request, response) => {
      if (request.method === 'GET') {
        try {
          const draft = JSON.parse(readFileSync(DRAFT_FILE, 'utf8'))
          sendJson(response, 200, {ok: true, draft: draft === null || typeof draft !== 'object' ? null : draft})
        } catch {
          sendJson(response, 200, {ok: true, draft: null})
        }
        return
      }
      if (request.method !== 'POST') return sendJson(response, 405, {ok: false, error: '只支持 GET / POST'})
      try {
        const body = await readJson(request)
        if (body?.draft === null || body?.draft === undefined) {
          rmSync(DRAFT_FILE, {force: true})
          sendJson(response, 200, {ok: true, cleared: true})
          return
        }
        mkdirSync(DRAFT_DIR, {recursive: true})
        writeFileSync(DRAFT_FILE, JSON.stringify(body.draft))
        sendJson(response, 200, {ok: true, saved: true})
      } catch (error) {
        sendJson(response, 200, {ok: false, error: error.message})
      }
    },
  }))
}
