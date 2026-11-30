// GD/JS parity for chao-vfx-v1 recipes: scripts/ui/vfx/vfx_recipe.gd and server/src/vfx_recipe.js must
// return the same message for every recipe. Cases: the built-in library plus seeded mutations of it.
// GODOT_BIN=<godot console exe> node tests/run_vfx_parity.mjs
import {execFileSync} from 'node:child_process';
import {mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {validateRecipe} from '../server/src/vfx_recipe.js';

const root = new URL('..', import.meta.url);
const builtin = JSON.parse(readFileSync(new URL('data/vfx/builtin.json', root), 'utf8'));
let seed = 20261129;
const random = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
const pick = list => list[Math.floor(random() * list.length)];
const strange = [-1, 0, 0.01, 0.5, 1, 1.5, 2.6, 3, 7.5, 13, 25, 257, 401, 1300, 3001, 99999, -5000, 'x', true, null, [], {}, [1], [1, 2], [2, 1], [0, 0], [-1, 900], ['#fff', '#000'], '#ff0000', '#ff000080', '#+abcde', '#gg0000', 'spark', 'add', 'impact', 'target', 'ring', 'arc', 'card'];
const keys = ['type', 'at', 'anchor', 'offset', 'texture', 'amount', 'lifetime', 'emit', 'explosiveness', 'shape', 'radius', 'extents', 'direction', 'spread', 'speed', 'gravity', 'damping', 'radial', 'scale', 'curve', 'colors', 'blend', 'angle', 'spin', 'align', 'aim', 'preset', 'life', 'width', 'color', 'color2', 'strength', 'path', 'travel', 'count', 'interval', 'jitter', 'arc', 'size', 'trail', 'impact', 'bogus'];

function mutate(recipe) {
  const copy = structuredClone(recipe);
  const steps = 1 + Math.floor(random() * 3);
  for (let i = 0; i < steps; i++) {
    const roll = random();
    if (roll < 0.06) { copy[pick(['format', 'name', 'layers', 'extra'])] = pick(strange); continue; }
    if (roll < 0.1) { copy.name = 'n'.repeat(pick([1, 40, 41])); continue; }
    if (roll < 0.16) { const layers = Array.isArray(copy.layers) ? copy.layers : []; while (layers.length < 13) layers.push(structuredClone(pick(Object.values(builtin)).layers[0])); copy.layers = layers.slice(0, pick([12, 13])); continue; }
    const layers = Array.isArray(copy.layers) ? copy.layers : [];
    if (!layers.length) continue;
    let layer = pick(layers);
    if (!layer || typeof layer !== 'object') continue;
    if (layer.type === 'projectile' && random() < 0.5) {
      if (random() < 0.5 && layer.trail) layer = layer.trail;
      else if (Array.isArray(layer.impact) && layer.impact.length) layer = pick(layer.impact);
    }
    if (!layer || typeof layer !== 'object') continue;
    if (random() < 0.15) delete layer[pick(Object.keys(layer))];
    else layer[pick(keys)] = pick(strange);
  }
  return copy;
}

const cases = [...Object.values(builtin)];
for (let i = 0; i < 6000; i++) cases.push(mutate(pick(Object.values(builtin))));
const directory = mkdtempSync(join(tmpdir(), 'vfx-parity-'));
try {
  const input = join(directory, 'in.json'), output = join(directory, 'out.json');
  writeFileSync(input, JSON.stringify(cases));
  const godot = process.env.GODOT_BIN;
  if (!godot) throw new Error('Set GODOT_BIN to the Godot console executable.');
  execFileSync(godot, ['--headless', '--path', fileURLToPath(root), '--script', 'tests/vfx_parity.gd', '--', input, output], {stdio: ['ignore', 'ignore', 'inherit'], timeout: 600000});
  const gd = JSON.parse(readFileSync(output, 'utf8'));
  let failures = 0, rejected = 0;
  cases.forEach((recipe, index) => {
    const js = validateRecipe(recipe);
    if (js) rejected++;
    if (js !== gd[index]) {
      failures++;
      if (failures <= 15) console.log(`#${index}\n  gd: ${gd[index]}\n  js: ${js}\n  ${JSON.stringify(recipe).slice(0, 400)}`);
    }
  });
  console.log(JSON.stringify({cases: cases.length, rejected, failures}));
  process.exit(failures ? 1 : 0);
} finally {
  rmSync(directory, {recursive: true, force: true});
}
