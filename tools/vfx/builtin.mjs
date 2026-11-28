// Source for data/vfx/builtin.json, the built-in battle effects (format chao-vfx-v1, see docs/cards/VFX.md).
// Sprites such as fire_01 come from Kenney Particle Pack (CC0, assets/vfx). Regenerate: node tools/vfx/builtin.mjs
import {writeFileSync} from 'node:fs';

const F = '#6fdcff', E = '#ff6b5a';
const v = (name, layers) => ({format: 'chao-vfx-v1', name, layers});
const P = (texture, amount, o = {}) => ({type: 'particles', texture, amount, ...o});
const fade = (c) => c.length === 7 ? c + '00' : c.slice(0, 7) + '00';

// --- building blocks -------------------------------------------------------
const flash = (radius, o = {}) => ({type: 'shader', preset: 'flash', radius, life: 0.2, color: '#fff4d0', color2: '#ff9a3a', ...o});
const ring = (radius, color, o = {}) => ({type: 'shader', preset: 'ring', radius, life: 0.4, width: 0.1, color, ...o});
const glow = (color, o = {}) => ({type: 'shader', preset: 'glow', radius: 22, life: 0.7, color, ...o});
const shake = (strength, life, o = {}) => ({type: 'shake', strength, life, ...o});
const sparks = (amount, o = {}) => P('spark', amount, {lifetime: 0.3, speed: [180, 460], damping: [300, 600], scale: [0.7, 1.2], align: true, curve: 'shrink', colors: ['#fffbe8', '#ffc25a', '#ff6a2a00'], ...o});
const burst = (s, o = {}) => P('scorch_0' + (o.variant ?? 1), 1, {lifetime: 0.26, speed: [0, 0], scale: [3.6 * s, 4.2 * s], curve: 'pop', angle: [-180, 180], colors: ['#ffffffff', '#ffd27aee', '#ff7a2a00'], ...o, variant: undefined});
const fireball = (s, o = {}) => P(o.texture ?? 'fire_01', Math.max(2, Math.round(5 * s)), {lifetime: 0.6, shape: 'circle', radius: 10 * s, speed: [20, 90 * s], damping: [60, 140], scale: [2.0 * s, 3.0 * s], curve: 'pop', angle: [-180, 180], spin: [-90, 90], colors: ['#fff6d8ff', '#ffb24af0', '#e2501ea0', '#3a120800'], ...o, texture: o.texture ?? 'fire_01'});
const flames = (s, o = {}) => P('flame_0' + (o.variant ?? 2), Math.max(2, Math.round(6 * s)), {lifetime: 0.5, shape: 'circle', radius: 14 * s, direction: [0, -1], spread: 50, speed: [60, 180 * s], damping: [80, 160], scale: [1.4 * s, 2.4 * s], curve: 'pop', angle: [-15, 15], colors: ['#fff0c8ee', '#ff9a38cc', '#c8401a00'], ...o, variant: undefined});
const smoke = (s, o = {}) => P('smoke_0' + (o.variant ?? 5), Math.max(2, Math.round(6 * s)), {lifetime: 1.3, shape: 'circle', radius: 16 * s, speed: [20, 70 * s], damping: [30, 60], gravity: [0, -36], scale: [2.4 * s, 3.8 * s], curve: 'grow', blend: 'mix', spin: [-40, 40], angle: [-180, 180], colors: ['#5c574f00', '#6e6860c8', '#7c766c80', '#86807600'], ...o, variant: undefined});
const dust = (s, o = {}) => P('dirt_0' + (o.variant ?? 3), Math.max(1, Math.round(3 * s)), {lifetime: 0.7, shape: 'circle', radius: 10 * s, speed: [40, 140 * s], damping: [120, 200], gravity: [0, 160], scale: [1.8 * s, 2.8 * s], curve: 'grow', blend: 'mix', angle: [-180, 180], colors: ['#6a5a4aee', '#7a6a58aa', '#8a7a6800'], ...o, variant: undefined});
const chunks = (amount, o = {}) => P('debris', amount, {lifetime: 0.8, direction: [0, -1], spread: 70, speed: [220, 520], gravity: [0, 1300], scale: [0.25, 0.5], curve: 'flat', blend: 'mix', spin: [-720, 720], colors: ['#2a2520', '#2a2520', '#2a252000'], ...o});
const halo = (s, color, o = {}) => P('circle_02', 1, {lifetime: 0.4, speed: [0, 0], scale: [6 * s, 6 * s], curve: 'grow', colors: [color, fade(color)], ...o});
const muzzle = (s, o = {}) => P('muzzle_0' + (o.variant ?? 1), 1, {anchor: 'source', aim: true, lifetime: 0.12, speed: [0, 0], scale: [2.2 * s, 2.6 * s], curve: 'flat', angle: [0, 0], colors: ['#fffbe8', '#ffc060cc', '#ff702000'], ...o, variant: undefined});
const twinkle = (amount, color, o = {}) => P('star_07', amount, {lifetime: 0.7, shape: 'card', speed: [10, 40], scale: [0.6, 1.2], curve: 'pulse', angle: [-20, 20], colors: ['#ffffff', color, fade(color)], ...o});
const sigil = (texture, s, color, spin, o = {}) => P(texture, 1, {lifetime: 0.9, speed: [0, 0], scale: [6 * s, 6 * s], curve: 'pop', spin: [spin, spin], angle: [0, 0], colors: ['#ffffff00', color, color, fade(color)], ...o});
const explosion = (s, o = {}) => [
  flash(70 * s, {life: 0.22}), burst(s, {variant: 2}), fireball(s), flames(s * 0.8),
  smoke(s, {at: 0.08}), dust(s * 0.8), sparks(Math.round(14 * s), {speed: [220, 520 * s]}), halo(s * 1.2, '#ffd8a0cc'),
  ...(o.debris ? [chunks(Math.round(10 * s))] : []),
];

const lib = {
  // Attacks: muzzle at the attacker, something crossing the board, a light touch at the target.
  attack_infantry: v('步兵射击', [
    muzzle(0.9, {variant: 2}),
    {type: 'projectile', path: 'line', count: 3, interval: 0.035, jitter: 14, travel: 0.09, texture: 'trace_06', size: 44, color: '#ffe8a8',
      impact: [sparks(5, {lifetime: 0.2, speed: [120, 280]}), dust(0.5, {lifetime: 0.45})]},
  ]),
  attack_tank: v('坦克炮击', [
    muzzle(1.8, {variant: 4}),
    smoke(0.6, {anchor: 'source', lifetime: 0.9}),
    shake(4, 0.14),
    {type: 'projectile', path: 'line', travel: 0.1, texture: 'light_01', size: 34, color: '#ffd890',
      trail: {texture: 'fire_02', amount: 18, lifetime: 0.25, speed: [0, 20], scale: [0.8, 1.2], angle: [-180, 180], colors: ['#ffd27acc', '#ff7a2a00']},
      impact: [burst(1.0, {anchor: 'impact', variant: 1}), fireball(0.45, {anchor: 'impact'}), sparks(14, {anchor: 'impact'}), dust(0.7, {anchor: 'impact'}), shake(7, 0.22, {anchor: 'impact'})]},
  ]),
  attack_artillery: v('炮兵炮击', [
    muzzle(1.6, {variant: 5, aim: false}),
    smoke(0.6, {anchor: 'source', direction: [0, -1], spread: 30, speed: [40, 120]}),
    {type: 'projectile', path: 'arc', arc: -240, travel: 0.22, texture: 'light_01', size: 26, color: '#ffe2a0',
      trail: {texture: 'smoke_04', amount: 22, lifetime: 0.5, speed: [0, 20], scale: [0.7, 1.3], curve: 'grow', blend: 'mix', angle: [-180, 180], colors: ['#c8c0b8aa', '#8a837a00']},
      impact: [burst(1.25, {anchor: 'impact', variant: 2}), fireball(0.7, {anchor: 'impact'}), dust(1.0, {anchor: 'impact'}), chunks(8, {anchor: 'impact'}),
        {type: 'shader', preset: 'shockwave', anchor: 'impact', radius: 120, life: 0.45, strength: 1.2}]},
    shake(8, 0.26, {at: 0.22}),
  ]),
  attack_fighter: v('战斗机扫射', [
    muzzle(0.7, {variant: 3}),
    {type: 'projectile', path: 'line', count: 6, interval: 0.025, jitter: 26, travel: 0.08, texture: 'trace_03', size: 48, color: '#fff2b8',
      impact: [sparks(4, {anchor: 'impact', lifetime: 0.18}), dust(0.35, {anchor: 'impact', lifetime: 0.4})]},
  ]),
  attack_bomber: v('轰炸机投弹', [
    {type: 'projectile', path: 'drop', count: 3, interval: 0.05, jitter: 34, travel: 0.18, texture: 'dot', size: 14, color: '#2b2b2b', blend: 'mix',
      trail: {texture: 'trace_07', amount: 8, lifetime: 0.12, speed: [0, 0], scale: [0.8, 1.0], curve: 'flat', colors: ['#ffffff66', '#ffffff00']},
      impact: [burst(0.6, {anchor: 'impact', variant: 3}), fireball(0.5, {anchor: 'impact'}), dust(0.7, {anchor: 'impact'})]},
    shake(7, 0.3, {at: 0.2}),
  ]),
  attack_generic: v('攻击', [P('slash_02', 1, {aim: true, lifetime: 0.22, speed: [0, 0], scale: [4.2, 4.6], curve: 'pop', angle: [-20, 20], colors: ['#ffffff', '#ffe0a0cc', '#ffa04000']}), sparks(10)]),

  // Hits scale with damage.
  hit_small: v('轻伤', [burst(0.65, {variant: 3}), fireball(0.35), sparks(10, {speed: [120, 300]}), dust(0.5)]),
  hit_medium: v('中伤', [...explosion(0.7), shake(3, 0.16)]),
  hit_large: v('重伤', [...explosion(0.9, {debris: true}), {type: 'shader', preset: 'shockwave', radius: 130, life: 0.42}, shake(6, 0.24)]),
  hit_hq: v('总部受击', [...explosion(1.5, {debris: true}), {type: 'shader', preset: 'shockwave', radius: 180, life: 0.5, strength: 1.3}, shake(11, 0.35)]),
  heal: v('修复', [
    {type: 'shader', preset: 'aura', radius: 62, life: 0.8, color: '#c8ffb0', color2: '#3fae5a', strength: 0.9, offset: [0, 70]},
    P('plus', 10, {lifetime: 0.8, shape: 'card', emit: 0.35, direction: [0, -1], spread: 10, speed: [50, 110], scale: [0.5, 0.9], curve: 'pulse', colors: ['#d8ffc8', '#6fdc7a', '#3fae5a00']}),
    P('light_02', 1, {lifetime: 0.6, speed: [0, 0], scale: [5, 5], curve: 'pulse', colors: ['#c8ffb000', '#8ae29a99', '#3fae5a00']}),
    twinkle(8, '#9fe89a'),
  ]),
  death_unit: v('阵亡', [flash(50), burst(0.6, {variant: 3, colors: ['#ffffff', '#d8d0c0cc', '#8a847800']}),
    P('shard', 16, {lifetime: 0.7, shape: 'card', speed: [80, 260], gravity: [0, 600], spin: [-540, 540], scale: [0.4, 0.8], curve: 'flat', blend: 'mix', colors: ['#d8d2c4', '#8a8478', '#5a544a00']}),
    smoke(0.8, {shape: 'card'}), dust(0.7)]),
  death_vehicle: v('载具击毁', [...explosion(1.3, {debris: true}), flames(0.9, {at: 0.15, lifetime: 0.8, variant: 3}), {type: 'shader', preset: 'shockwave', radius: 150, life: 0.5}, shake(9, 0.32)]),

  // Arrivals.
  deploy_friendly: v('友军部署', [
    halo(1.1, F + 'cc', {lifetime: 0.5}),
    dust(1.0, {shape: 'rect', extents: [70, 6], offset: [0, 84], direction: [0, -1], spread: 80, gravity: [0, 0], colors: ['#c8bca8cc', '#a89f8c00']}),
    P('light_03', 1, {lifetime: 0.45, speed: [0, 0], scale: [6, 6], curve: 'pop', colors: ['#ffffff00', F + 'aa', F + '00']}),
    twinkle(10, F),
  ]),
  deploy_enemy: v('敌军部署', [
    halo(1.1, E + 'cc', {lifetime: 0.5}),
    dust(1.0, {shape: 'rect', extents: [70, 6], offset: [0, 84], direction: [0, -1], spread: 80, gravity: [0, 0], colors: ['#c8bca8cc', '#a89f8c00']}),
    P('light_03', 1, {lifetime: 0.45, speed: [0, 0], scale: [6, 6], curve: 'pop', colors: ['#ffffff00', E + 'aa', E + '00']}),
    twinkle(10, E),
  ]),
  deploy_heavy: v('重型落地', [
    smoke(1.0, {shape: 'rect', extents: [80, 6], offset: [0, 88], direction: [1, 0], spread: 180, speed: [80, 200], damping: [140, 220], gravity: [0, 0], variant: 4}),
    chunks(6, {offset: [0, 80], speed: [120, 300], scale: [0.15, 0.3]}),
    shake(5, 0.2),
  ]),
  deploy_air: v('空中进场', [
    P('trace_05', 12, {lifetime: 0.35, shape: 'card', direction: [0, 1], spread: 6, speed: [500, 800], scale: [1.6, 2.4], align: true, curve: 'flat', colors: ['#ffffff00', '#e8f6ffaa', '#ffffff00']}),
    halo(1.3, '#d8f2ffaa', {lifetime: 0.45}),
  ]),
  summon: v('召唤', [
    sigil('magic_03', 1.0, '#c8a6ffee', 120),
    P('twirl_02', 1, {lifetime: 0.7, speed: [0, 0], scale: [5, 5], curve: 'pop', spin: [-360, -360], colors: ['#ffffff00', '#a88cffcc', '#8a6cff00']}),
    twinkle(14, '#c8a6ff', {shape: 'ring', radius: 70, radial: [-260, -160], speed: [0, 10]}),
  ]),

  // Status.
  buff: v('增益', [
    {type: 'shader', preset: 'aura', radius: 64, life: 0.9, color: '#fff2b0', color2: '#ffae2a', offset: [0, 72]},
    glow('#ffd36a', {life: 0.8}),
    P('flame_06', 10, {lifetime: 0.7, shape: 'card', emit: 0.35, direction: [0, -1], spread: 6, speed: [90, 170], scale: [0.9, 1.4], curve: 'pulse', angle: [0, 0], colors: ['#fff6d000', '#ffd060dd', '#ff902000']}),
    twinkle(8, '#ffd36a'),
  ]),
  debuff: v('减益', [
    glow('#a070ff', {life: 0.8, strength: 0.9}),
    smoke(0.8, {shape: 'card', direction: [0, 1], spread: 20, gravity: [0, 80], variant: 7, colors: ['#2a184800', '#3a2468dd', '#1a103000']}),
    P('twirl_01', 1, {lifetime: 0.7, speed: [0, 0], scale: [5, 5], curve: 'pop', spin: [300, 300], colors: ['#ffffff00', '#9a70ffbb', '#7040ff00']}),
  ]),
  shield: v('守护', [glow('#8fdcff', {life: 0.9, width: 0.7}),
    P('circle_04', 1, {lifetime: 0.6, speed: [0, 0], scale: [6.5, 6.5], curve: 'pop', colors: ['#ffffff00', '#9fe2ffcc', '#8fdcff00']}),
    P('bubble', 10, {lifetime: 0.8, shape: 'card', direction: [0, -1], spread: 30, speed: [20, 60], scale: [0.3, 0.6], curve: 'pulse', colors: ['#e8f8ff', '#8fdcff00']})]),
  armor: v('装甲', [glow('#d8e2ea', {life: 0.7}), sparks(12, {shape: 'card', colors: ['#ffffff', '#cfd8e0', '#8a96a000']}),
    P('star_04', 4, {lifetime: 0.5, shape: 'card', speed: [0, 10], scale: [1.4, 2.2], curve: 'pulse', colors: ['#ffffff', '#cfd8e0', '#8a96a000']})]),
  poison: v('剧毒', [glow('#7ee05a', {life: 0.8}),
    P('bubble', 20, {lifetime: 0.9, shape: 'card', emit: 0.4, direction: [0, -1], spread: 20, speed: [30, 80], scale: [0.35, 0.7], curve: 'pulse', colors: ['#c8ff9a', '#5ac83a00']}),
    smoke(0.7, {shape: 'card', variant: 6, colors: ['#3a6a2a00', '#4a8a3aaa', '#3a6a2a00']})]),
  suppress: v('压制', [
    smoke(1.0, {shape: 'card', direction: [0, 1], spread: 25, speed: [30, 90], gravity: [0, 120], variant: 9, colors: ['#20202000', '#303030dd', '#20202000']}),
    halo(0.9, '#9a9a9aaa', {lifetime: 0.5}), glow('#8a8a8a', {life: 0.7, strength: 0.7})]),
  keyword: v('获得词条', [glow('#ffffff', {life: 0.7, strength: 0.8}), twinkle(10, '#ffffff')]),
  veteran: v('老兵', [
    sigil('magic_05', 1.15, '#ffd36aee', -80),
    P('star_08', 1, {lifetime: 0.5, speed: [0, 0], scale: [6, 6], curve: 'pop', angle: [0, 0], colors: ['#ffffff', '#ffe08acc', '#ffa02000']}),
    twinkle(20, '#ffd36a', {shape: 'point', speed: [120, 300], damping: [200, 300]}),
  ]),
  trigger: v('能力触发', [sigil('magic_04', 0.6, '#bfeeffcc', 200, {lifetime: 0.5}), glow('#bfeeff', {life: 0.45, strength: 0.6})]),
  hq_fortify: v('总部加固', [{type: 'shader', preset: 'aura', radius: 90, life: 0.9, color: '#d8f2ff', color2: '#4aa8ff', offset: [0, 90]},
    P('circle_03', 1, {lifetime: 0.6, speed: [0, 0], scale: [8, 8], curve: 'pop', colors: ['#ffffff00', '#9fd8ffcc', '#4aa8ff00']}),
    P('bubble', 12, {lifetime: 0.9, shape: 'circle', radius: 60, direction: [0, -1], spread: 30, speed: [20, 60], scale: [0.3, 0.6], curve: 'pulse', colors: ['#e8f8ff', '#8fdcff00']})]),

  // Cards played.
  order_friendly: v('友方指令', [sigil('magic_01', 1.6, F + 'ee', 60), sigil('magic_02', 1.1, '#e8fbffaa', -90),
    P('star_06', 1, {lifetime: 0.35, speed: [0, 0], scale: [7, 7], curve: 'pop', angle: [0, 0], colors: ['#ffffff', F + 'cc', F + '00']}), twinkle(18, F, {shape: 'ring', radius: 120, radial: [-120, -60], speed: [0, 20]})]),
  order_enemy: v('敌方指令', [sigil('magic_01', 1.6, E + 'ee', -60), sigil('magic_02', 1.1, '#fff0ecaa', 90),
    P('star_06', 1, {lifetime: 0.35, speed: [0, 0], scale: [7, 7], curve: 'pop', angle: [0, 0], colors: ['#ffffff', E + 'cc', E + '00']}), twinkle(18, E, {shape: 'ring', radius: 120, radial: [-120, -60], speed: [0, 20]})]),
  counter: v('反制', [
    flash(130, {color: '#fff0ec', color2: '#ff3a2a', life: 0.24}),
    P('slash_01', 2, {lifetime: 0.3, speed: [0, 0], scale: [6, 7], curve: 'pop', angle: [-60, 60], colors: ['#ffffff', '#ff6a5acc', '#a0201000']}),
    P('spark_05', 2, {lifetime: 0.25, speed: [0, 0], scale: [6, 7], curve: 'pop', angle: [-180, 180], colors: ['#ffffff', '#ff8a7aaa', '#ff3a2a00']}),
    P('shard', 16, {lifetime: 0.6, shape: 'circle', radius: 30, speed: [260, 560], damping: [400, 700], spin: [-720, 720], scale: [0.35, 0.7], curve: 'shrink', colors: ['#ffffff', '#ff6a5a', '#a0201000']}),
    shake(5, 0.2),
  ]),
  field: v('场地', [
    P('star_07', 50, {lifetime: 1.4, emit: 0.6, anchor: 'board', shape: 'rect', extents: [620, 220], direction: [0, -1], spread: 40, speed: [20, 60], scale: [0.5, 1.0], curve: 'pulse', colors: ['#ffffff00', '#fff2c8cc', '#ffffff00']}),
    P('flare_01', 1, {anchor: 'board', lifetime: 0.9, speed: [0, 0], scale: [30, 30], curve: 'pulse', colors: ['#ffffff00', '#fff2c866', '#ffffff00']}),
  ]),
};

const strip = (x) => JSON.parse(JSON.stringify(x));
const out = new URL('../../data/vfx/builtin.json', import.meta.url);
writeFileSync(out, JSON.stringify(strip(lib)) + '\n');
console.log(Object.keys(lib).length, 'effects');
