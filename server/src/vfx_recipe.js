// chao-vfx-v1 battle effect recipes: a JavaScript mirror of scripts/ui/vfx/vfx_recipe.gd.
// Both must accept and reject the same recipes with the same messages (tests/run_vfx_parity.mjs).
// A recipe is data, never code. Card effects are stored as data/effects/<sha256>.json, where the file
// text is exactly JSON.stringify(recipe), so the hash is reproducible from the recipe alone.
import {createHash} from 'node:crypto';

export const FORMAT = 'chao-vfx-v1';
export const MAX_LAYERS = 12;
export const MAX_IMPACT_LAYERS = 8;
export const MAX_PARTICLES = 1200;
export const MAX_DURATION = 2.5;
export const MAX_EFFECT_BYTES = 32 * 1024;
export const EFFECT_SLOTS = ['play', 'deploy', 'attack', 'hit', 'heal', 'death', 'trigger'];
export const EFFECT_SLOT_NAMES = {play: '打出', deploy: '部署', attack: '攻击', hit: '受击', heal: '治疗', death: '阵亡', trigger: '能力触发'};
export const PROCEDURAL = ['dot', 'glow', 'spark', 'ember', 'smoke', 'ring', 'shard', 'star', 'plus', 'bubble', 'debris', 'streak'];
export const SPRITES = ['circle_01', 'circle_02', 'circle_03', 'circle_04', 'circle_05', 'dirt_01', 'dirt_02', 'dirt_03', 'fire_01', 'fire_02', 'flame_01', 'flame_02', 'flame_03', 'flame_04', 'flame_05', 'flame_06', 'flare_01', 'light_01', 'light_02', 'light_03', 'magic_01', 'magic_02', 'magic_03', 'magic_04', 'magic_05', 'muzzle_01', 'muzzle_02', 'muzzle_03', 'muzzle_04', 'muzzle_05', 'scorch_01', 'scorch_02', 'scorch_03', 'scratch_01', 'slash_01', 'slash_02', 'slash_03', 'slash_04', 'smoke_01', 'smoke_02', 'smoke_03', 'smoke_04', 'smoke_05', 'smoke_06', 'smoke_07', 'smoke_08', 'smoke_09', 'smoke_10', 'spark_01', 'spark_02', 'spark_03', 'spark_04', 'spark_05', 'spark_06', 'spark_07', 'star_01', 'star_02', 'star_03', 'star_04', 'star_05', 'star_06', 'star_07', 'star_08', 'star_09', 'symbol_02', 'trace_01', 'trace_02', 'trace_03', 'trace_04', 'trace_05', 'trace_06', 'trace_07', 'twirl_01', 'twirl_02', 'twirl_03'];
export const TEXTURES = [...PROCEDURAL, ...SPRITES];
export const SHAPES = ['point', 'circle', 'ring', 'rect', 'card'];
export const CURVES = ['flat', 'shrink', 'grow', 'pulse', 'pop'];
export const BLENDS = ['add', 'mix'];
export const ANCHORS = ['target', 'source', 'impact', 'board'];
export const PRESETS = ['ring', 'flash', 'shockwave', 'beam', 'aura', 'sigil', 'glow'];
export const PATHS = ['line', 'arc', 'drop'];
const PARTICLE_KEYS = ['texture', 'amount', 'lifetime', 'emit', 'explosiveness', 'shape', 'radius', 'extents', 'direction', 'spread', 'speed', 'gravity', 'damping', 'radial', 'scale', 'curve', 'colors', 'blend', 'angle', 'spin', 'align', 'aim'];
const TRAIL_FORBIDDEN = ['type', 'at', 'anchor', 'offset', 'emit', 'shape', 'radius', 'extents'];

const isObject = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const isNumber = value => typeof value === 'number' && Number.isFinite(value);
const has = (layer, key) => Object.hasOwn(layer, key);
// GDScript prints whole floats without a decimal point and others with str(); keep messages identical.
const plain = value => Number.isInteger(value) ? String(value) : String(value);

/** Returns '' when the recipe is valid, otherwise a Chinese error naming the field. */
export function validateRecipe(recipe) {
  if (!isObject(recipe)) return '特效必须是对象';
  if (String(recipe.format ?? '') !== FORMAT) return 'format 必须是 ' + FORMAT;
  for (const key of Object.keys(recipe)) if (!['format', 'name', 'layers'].includes(key)) return '不认识的字段 ' + key;
  if (has(recipe, 'name') && (typeof recipe.name !== 'string' || [...recipe.name].length > 40)) return 'name 最多 40 个字';
  const layers = recipe.layers;
  if (!Array.isArray(layers) || !layers.length) return 'layers 至少要有一层';
  if (layers.length > MAX_LAYERS) return `layers 最多 ${MAX_LAYERS} 层`;
  const budget = [0];
  for (const [index, layer] of layers.entries()) {
    const error = checkLayer(layer, false, budget);
    if (error) return `第 ${index + 1} 层：${error}`;
  }
  if (budget[0] > MAX_PARTICLES) return `粒子总数 ${budget[0]} 超过上限 ${MAX_PARTICLES}`;
  const seconds = recipeDuration(recipe);
  if (seconds > MAX_DURATION + 0.001) return `总时长 ${seconds.toFixed(2)} 秒，超过 ${MAX_DURATION.toFixed(1)} 秒`;
  return '';
}

/** Seconds from start until the last layer (including projectile impacts) is gone. */
export function recipeDuration(recipe) {
  let result = 0;
  for (const layer of recipe.layers ?? []) result = Math.max(result, layerEnd(layer));
  return result;
}

/** Total particles a recipe can spawn (projectile trails and impacts count once per projectile). */
export function recipeParticles(recipe) {
  const budget = [0];
  for (const layer of recipe.layers ?? []) checkLayer(layer, false, budget);
  return budget[0];
}

function layerEnd(layer) {
  const at = Number(layer.at ?? 0);
  switch (String(layer.type ?? '')) {
    case 'particles': return at + Number(layer.emit ?? 0) + Number(layer.lifetime ?? 0.5);
    case 'shader': case 'shake': return at + Number(layer.life ?? 0.4);
    case 'projectile': {
      const count = Number(layer.count ?? 1);
      const arrive = at + Number(layer.interval ?? 0) * (count - 1) + Number(layer.travel ?? 0.15);
      let tail = 0;
      if (has(layer, 'trail')) tail = Number(layer.trail.lifetime ?? 0.3);
      for (const sub of layer.impact ?? []) tail = Math.max(tail, layerEnd(sub));
      return arrive + tail;
    }
  }
  return at;
}

function checkLayer(layer, nested, budget) {
  if (!isObject(layer)) return '必须是对象';
  const type = String(layer.type ?? '');
  const common = ['type', 'at', 'anchor', 'offset'];
  let allowed;
  switch (type) {
    case 'particles': allowed = PARTICLE_KEYS; break;
    case 'shader': allowed = ['preset', 'life', 'radius', 'width', 'color', 'color2', 'strength', 'spin']; break;
    case 'projectile':
      if (nested) return '命中效果里不能再有弹道';
      allowed = ['path', 'travel', 'count', 'interval', 'jitter', 'arc', 'texture', 'size', 'color', 'blend', 'trail', 'impact']; break;
    case 'shake': allowed = ['strength', 'life']; break;
    default: return 'type 只能是 particles、shader、projectile 或 shake';
  }
  for (const key of Object.keys(layer)) if (!common.includes(key) && !allowed.includes(key)) return `${type} 层不认识字段 ${key}`;
  let error = number(layer, 'at', 0, 2) || choice(layer, 'anchor', ANCHORS) || vector(layer, 'offset', -400, 400);
  if (error) return error;
  if (nested && String(layer.anchor ?? 'impact') !== 'impact') return '命中效果的 anchor 只能是 impact';
  if (!nested && String(layer.anchor ?? '') === 'impact') return '只有命中效果可以用 anchor impact';
  switch (type) {
    case 'particles': return particles(layer, budget, 1);
    case 'shader': return shader(layer);
    case 'shake': return number(layer, 'strength', 0, 24) || number(layer, 'life', 0.05, 1);
    case 'projectile': return projectile(layer, budget);
  }
  return '';
}

function particles(layer, budget, copies) {
  if (!has(layer, 'texture')) return '粒子层需要 texture';
  if (!has(layer, 'amount')) return '粒子层需要 amount';
  const checks = [
    () => choice(layer, 'texture', TEXTURES), () => integer(layer, 'amount', 1, 256), () => number(layer, 'lifetime', 0.05, 2),
    () => number(layer, 'emit', 0, 1.5), () => number(layer, 'explosiveness', 0, 1), () => choice(layer, 'shape', SHAPES),
    () => number(layer, 'radius', 0, 400), () => vector(layer, 'extents', 0, 800), () => vector(layer, 'direction', -1, 1),
    () => number(layer, 'spread', 0, 180), () => range(layer, 'speed', 0, 3000), () => vector(layer, 'gravity', -3000, 3000),
    () => range(layer, 'damping', 0, 5000), () => range(layer, 'radial', -3000, 3000), () => range(layer, 'scale', 0.02, 32),
    () => choice(layer, 'curve', CURVES), () => colors(layer, 'colors', 6), () => choice(layer, 'blend', BLENDS),
    () => range(layer, 'angle', -360, 360), () => range(layer, 'spin', -1440, 1440), () => bool(layer, 'align'), () => bool(layer, 'aim')];
  for (const check of checks) { const error = check(); if (error) return error; }
  budget[0] += layer.amount * copies;
  return '';
}

function shader(layer) {
  if (!has(layer, 'preset')) return '着色器层需要 preset';
  return choice(layer, 'preset', PRESETS) || number(layer, 'life', 0.05, 2) || number(layer, 'radius', 4, 600)
    || number(layer, 'width', 0, 1) || color(layer, 'color') || color(layer, 'color2') || number(layer, 'strength', 0, 2)
    || number(layer, 'spin', -8, 8);
}

function projectile(layer, budget) {
  const error = choice(layer, 'path', PATHS) || number(layer, 'travel', 0.03, 1.5) || integer(layer, 'count', 1, 8)
    || number(layer, 'interval', 0, 0.4) || number(layer, 'jitter', 0, 80) || number(layer, 'arc', -400, 400)
    || choice(layer, 'texture', TEXTURES) || number(layer, 'size', 2, 96) || color(layer, 'color') || choice(layer, 'blend', BLENDS);
  if (error) return error;
  const count = Number(layer.count ?? 1);
  if (has(layer, 'trail')) {
    const trail = layer.trail;
    if (!isObject(trail)) return 'trail 必须是粒子设置';
    for (const key of Object.keys(trail)) {
      if (TRAIL_FORBIDDEN.includes(key)) return 'trail 不能设置 ' + key;
      if (!PARTICLE_KEYS.includes(key)) return 'trail 不认识字段 ' + key;
    }
    const problem = particles(trail, budget, count);
    if (problem) return 'trail：' + problem;
  }
  if (has(layer, 'impact')) {
    const impact = layer.impact;
    if (!Array.isArray(impact)) return 'impact 必须是数组';
    if (impact.length > MAX_IMPACT_LAYERS) return `impact 最多 ${MAX_IMPACT_LAYERS} 层`;
    for (const [index, sub] of impact.entries()) {
      const before = budget[0];
      const problem = checkLayer(sub, true, budget);
      if (problem) return `命中第 ${index + 1} 层：${problem}`;
      budget[0] = before + (budget[0] - before) * count;
    }
  }
  return '';
}

function number(layer, key, low, high) {
  if (!has(layer, key)) return '';
  const value = layer[key];
  if (!isNumber(value)) return key + ' 必须是数字';
  if (value < low || value > high) return `${key} 必须在 ${plain(low)} 到 ${plain(high)} 之间`;
  return '';
}

function integer(layer, key, low, high) {
  if (!has(layer, key)) return '';
  const value = layer[key];
  if (!isNumber(value) || value !== Math.floor(value)) return key + ' 必须是整数';
  if (value < low || value > high) return `${key} 必须在 ${low} 到 ${high} 之间`;
  return '';
}

function vector(layer, key, low, high) {
  if (!has(layer, key)) return '';
  const value = layer[key];
  if (!Array.isArray(value) || value.length !== 2) return key + ' 必须是 [x, y]';
  for (const item of value) if (!isNumber(item) || item < low || item > high) return `${key} 的数值必须在 ${plain(low)} 到 ${plain(high)} 之间`;
  return '';
}

function range(layer, key, low, high) {
  const error = vector(layer, key, low, high);
  if (error) return error.replace('[x, y]', '[最小, 最大]');
  if (has(layer, key) && layer[key][0] > layer[key][1]) return key + ' 的最小值不能大于最大值';
  return '';
}

function choice(layer, key, values) {
  if (!has(layer, key)) return '';
  if (typeof layer[key] !== 'string' || !values.includes(layer[key])) return `${key} 只能是 ${values.join('、')}`;
  return '';
}

function bool(layer, key) {
  return has(layer, key) && typeof layer[key] !== 'boolean' ? key + ' 必须是 true 或 false' : '';
}

export const isColor = value => typeof value === 'string' && /^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(value);

function color(layer, key) {
  if (!has(layer, key)) return '';
  return isColor(layer[key]) ? '' : key + ' 必须是 #rrggbb 或 #rrggbbaa';
}

function colors(layer, key, limit) {
  if (!has(layer, key)) return '';
  const value = layer[key];
  if (!Array.isArray(value) || !value.length || value.length > limit) return `${key} 需要 1 到 ${limit} 个颜色`;
  for (const item of value) if (!isColor(item)) return key + ' 里的颜色必须是 #rrggbb 或 #rrggbbaa';
  return '';
}

/** The stored text of a recipe file; its SHA-256 is the effect id cards refer to. */
export const effectText = recipe => JSON.stringify(recipe);
export const effectId = text => createHash('sha256').update(Buffer.isBuffer(text) ? text : Buffer.from(text, 'utf8')).digest('hex');
export const effectFileName = id => `effect-${id}.json`;
export const EFFECT_FILE = /^effect-([0-9a-f]{64})\.json$/;

/** Checks the bytes of a stored effect file against its id. Returns {errors, recipe}. */
export function checkEffectBytes(bytes, id) {
  if (bytes.length > MAX_EFFECT_BYTES) return {errors: [`特效文件超过 ${MAX_EFFECT_BYTES / 1024} KiB。`]};
  if (effectId(bytes) !== id) return {errors: ['特效文件的哈希与文件名不一致。']};
  let recipe;
  const text = bytes.toString('utf8');
  try { recipe = JSON.parse(text); } catch (error) { return {errors: [`特效 JSON 无法解析：${error.message}`]}; }
  if (effectText(recipe) !== text) return {errors: ['特效文件必须是紧凑 JSON（与 JSON.stringify 的输出完全一致），请用制卡插件重新导出。']};
  const problem = validateRecipe(recipe);
  return problem ? {errors: [`特效配方无效：${problem}`]} : {errors: [], recipe};
}

/** Custom effect ids (not builtin:) a definition and its tokens refer to. */
export function customEffectIds(definition) {
  const ids = [];
  for (const owner of [definition, ...(definition?.tokens ?? [])]) {
    for (const id of Object.values(owner?.media?.effects ?? {})) if (!String(id).startsWith('builtin:') && !ids.includes(id)) ids.push(id);
  }
  return ids;
}
