// Run after `node build.mjs`: node --test test/effects.test.mjs
// Card effects (media.effects): recipes written inline become hashes plus effect-<sha256>.json files
// that pass the same checks the pull-request workflow runs. Never touches the network.
import assert from 'node:assert/strict';
import {existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {after, beforeEach, test} from 'node:test';
import {effectTool, resetCatalogCache, savePack, validateCard} from '../lib/cards.mjs';
import {effectId, effectText} from '../runtime/server/src/vfx_recipe.js';
import {loadCatalog} from '../runtime/tools/library/catalog_io.mjs';
import {checkPack, strayEffects} from '../runtime/tools/library/submission.mjs';

const work = mkdtempSync(join(tmpdir(), 'chao-effects-test-'));
const outputDir = join(work, 'out');
const offline = {urls: [], fetchImpl: async () => ({ok: false}), outputDir};
after(() => rmSync(work, {recursive: true, force: true}));
beforeEach(resetCatalogCache);

const catalog = loadCatalog();
const faction = catalog.factions.find(entry => !entry.archived).faction_id;
const recipe = {format: 'chao-vfx-v1', name: '紫焰', layers: [{type: 'shader', preset: 'ring', life: 0.4, color: '#b060ff'}, {type: 'particles', texture: 'flame_02', amount: 30, lifetime: 0.7, speed: [60, 220], colors: ['#ffffff', '#b060ff', '#40008000']}]};
const card = (media, changes = {}) => ({schema_version: '1.0.0', ruleset_version: 'frontline-1', name: '特效测试兵', flavor_text: '', kind: 'unit', unit_class: 'infantry', cost: 2, operation_cost: 1, attack: 2, health: 3, keywords: [], play_target: null, abilities: [], tokens: [], appearance: {emblem: 'infantry'}, rarity: 'standard', faction_id: faction, sin: 'wrath', media, ...changes});
const id = effectId(effectText(recipe));

test('a recipe written inline is stored as its hash', async () => {
  const result = await validateCard(card({effects: {attack: recipe, death: 'builtin:death_vehicle'}}), offline);
  assert.equal(result.ok, true, JSON.stringify(result.errors));
  assert.equal(result.card.media.effects.attack, id);
  assert.equal(result.compiled.definition.media.effects.death, 'builtin:death_vehicle');
  assert.deepEqual(result.effects.map(effect => [effect.slot, effect.custom ?? false]), [['attack', true], ['death', false]]);
  assert.ok(existsSync(join(outputDir, 'effects', `effect-${id}.json`)), 'the plugin remembers the recipe');
});

test('the hash alone validates once the plugin has seen the recipe', async () => {
  await validateCard(card({effects: {attack: recipe}}), offline);
  const again = await validateCard(card({effects: {attack: id}}), offline);
  assert.equal(again.ok, true, JSON.stringify(again.errors));
  const unknown = await validateCard(card({effects: {attack: 'cd'.repeat(32)}}), offline);
  assert.equal(unknown.ok, false);
  assert.match(unknown.errors[0].message, /找不到这个特效哈希/);
});

test('invalid recipes and slots are reported with their path', async () => {
  const tooMany = structuredClone(recipe);
  tooMany.layers[1].amount = 400;
  const bad = await validateCard(card({effects: {hit: tooMany}}), offline);
  assert.equal(bad.ok, false);
  assert.equal(bad.errors[0].path, 'media/effects/hit');
  assert.match(bad.errors[0].message, /amount 必须在 1 到 256 之间/);
  const slot = await validateCard(card({effects: {move: recipe}}), offline);
  assert.equal(slot.errors[0].path, 'media/effects/move');
  const token = await validateCard(card(undefined, {tokens: [{token_id: 't', name: '衍生兵', unit_class: 'infantry', attack: 1, health: 1, keywords: [], media: {effects: {death: tooMany}}}]}), offline);
  assert.equal(token.errors[0].path, 'tokens/0/media/effects/death');
});

test('a saved pack carries its effect files and passes the pull-request checks', async () => {
  const other = structuredClone(recipe);
  other.layers[0].color = '#40ff80';
  const saved = await savePack({name: '特效包', author: '测试', cards: [
    {card: card({effects: {attack: recipe, hit: other}})},
    {card: card({effects: {death: recipe}}, {name: '特效测试兵二'})},
  ]}, {...offline, outputDir});
  assert.equal(saved.ok, true, JSON.stringify(saved.errors));
  assert.equal(saved.effect_files.length, 2, 'one file per distinct recipe');
  for (const file of saved.effect_files) assert.equal(file.endsWith(`effect-${effectId(readFileSync(file))}.json`), true);
  const checked = checkPack(saved.pack_file, catalog);
  assert.deepEqual(checked.errors, []);
  assert.equal(checked.effects.length, 2);
  assert.deepEqual(strayEffects(readdirSync(saved.folder), [checked]), []);
  // A file nobody uses, or one whose bytes do not match its name, is refused.
  writeFileSync(join(saved.folder, `effect-${'e'.repeat(64)}.json`), effectText(recipe));
  assert.deepEqual(strayEffects(readdirSync(saved.folder), [checked]), [`effect-${'e'.repeat(64)}.json`]);
  writeFileSync(saved.effect_files[0], effectText({...recipe, name: '被改过'}));
  assert.match(checkPack(saved.pack_file, catalog).errors.join('\n'), /哈希与文件名不一致/);
  rmSync(saved.effect_files[0]);
  assert.match(checkPack(saved.pack_file, catalog).errors.join('\n'), /没有随卡包提交/);
});

test('the effects tool lists, hands out and checks recipes', () => {
  const list = effectTool({action: 'list'});
  assert.ok(list.builtin.some(entry => entry.id === 'builtin:hit_large'));
  assert.equal(effectTool({action: 'get', id: 'builtin:heal'}).recipe.format, 'chao-vfx-v1');
  const ok = effectTool({action: 'check', recipe});
  assert.equal(ok.ok, true);
  assert.equal(ok.id, id);
  assert.equal(ok.particles, 30);
  assert.equal(effectTool({action: 'check', recipe: {format: 'chao-vfx-v1', layers: []}}).ok, false);
});
