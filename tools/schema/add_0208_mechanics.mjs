// One-off migration for 0.20.8 (#243 - #261). Idempotent. Card and keyword schemas.
//  - #243 triggers own_unit_targeted / enemy_unit_targeted
//  - #244 fight.source "play_target"
//  - #246 event_filter.source
//  - #249 op grant_hq_ability
//  - #250 op cap_unit_damage
//  - #252 premise unit_rank, max_unit_stat side "any"
//  - #253 premise and unit_stat amounts inside grant_ability / modify_cards.grant_abilities
//  - #254 unit filter stat_total
//  - #255 op repeat_target, stat destroyed_count
//  - #256 op suppress_deploy
//  - #258 - #261 up to 24 tokens on a card and 24 cards in a develop pool
// node tools/schema/add_0208_mechanics.mjs
import {readFileSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const DOCS = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'docs', 'cards');
const opOf = entry => entry?.properties?.op?.const;
const object = (properties, required) => ({type: 'object', additionalProperties: false, properties, required});
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const TARGETED = ['own_unit_targeted', 'enemy_unit_targeted'];
const PLAYERS = {enum: ['owner', 'opponent', 'both']};
const UNIT_STAT = () => object({unit_stat: object({target: {enum: ['self', 'chosen', 'trigger_unit', 'creator', 'attack_target', 'effect_target']}, stat: {enum: ['attack', 'health', 'base_attack', 'base_health', 'operation_cost', 'cost', 'max_health', 'level']}}, ['target', 'stat'])}, ['unit_stat']);
const COMPARE = maximum => object({cmp: {enum: ['gt', 'gte', 'eq', 'ne', 'lte', 'lt']}, value: {type: 'integer', minimum: 0, maximum}}, ['cmp', 'value']);
const UNIT_RANK = () => object({test: {const: 'unit_rank'}, target: {enum: ['self', 'chosen', 'trigger_unit', 'attack_target']}, stat: {enum: ['attack', 'health']}, rank: {enum: ['highest', 'lowest']}, side: {enum: ['ally', 'enemy', 'any']}, unique: {type: 'boolean'}}, ['test', 'target', 'stat', 'rank']);
const AURAS = () => [
  object({op: {const: 'suppress_deploy'}, player: {...PLAYERS}}, ['op', 'player']),
  object({op: {const: 'cap_unit_damage'}, player: {...PLAYERS}, max: {const: 'source_base_attack'}}, ['op', 'player', 'max']),
];

function migrate(schema, isCard) {
  const counts = {};
  const did = name => { counts[name] = (counts[name] ?? 0) + 1; };
  const grown = (node, key, to) => { if (node?.[key] === 12) { node[key] = to; did(key); } };
  // Everything a granted ability may contain; the top-level ability already has premise and unit_stat.
  const grantedAbility = node => {
    if (!node?.properties?.effects || node.properties.premise) return;
    if (schema.definitions?.premise) { node.properties.premise = {$ref: '#/definitions/premise'}; did('granted premise'); }
    for (const effect of node.properties.effects.items.oneOf ?? []) {
      const amount = effect.properties.amount;
      if (['damage', 'heal', 'draw', 'gain_hq_defense'].includes(opOf(effect)) && amount?.oneOf && !amount.oneOf.some(v => v.properties?.unit_stat)) { amount.oneOf.push(UNIT_STAT()); did('granted unit_stat'); }
    }
  };
  const visit = node => {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) {
      if (node.some(entry => opOf(entry) === 'modify_play_cost')) for (const op of AURAS()) if (!node.some(entry => opOf(entry) === opOf(op))) { node.push(op); did('auras'); }
      if (node.some(entry => entry?.properties?.test?.const === 'unit_side') && !node.some(entry => entry?.properties?.test?.const === 'unit_rank')) { node.push(UNIT_RANK()); did('unit_rank'); }
      node.forEach(visit); return;
    }
    if (Array.isArray(node.enum)) {
      if (node.enum.includes('enemy_unit_attacked_hq') && node.enum.includes('any_card_discarded')) for (const t of TARGETED) if (!node.enum.includes(t)) { node.enum.push(t); did('triggers'); }
      if (same(node.enum, ['self', 'summoned'])) { node.enum.push('play_target'); did('fight source'); }
    }
    const p = node.properties;
    if (p?.attack?.properties?.cmp && p?.health?.properties?.cmp && !p.stat_total) { p.stat_total = COMPARE(200); did('stat_total'); }
    if (p?.max_unit_stat && !p.max_unit_stat.properties.side.enum.includes('any')) { p.max_unit_stat.properties.side.enum.push('any'); did('max_unit_stat any'); }
    if (p?.event_filter?.properties && !p.event_filter.properties.source) { p.event_filter.properties.source = {enum: ['any', 'external']}; did('event_filter.source'); }
    if (opOf(node) === 'grant_ability') grantedAbility(p.ability);
    if (opOf(node) === 'modify_cards' && p.grant_abilities) grantedAbility(p.grant_abilities.items);
    if (opOf(node) === 'develop') grown(p.token_ids, 'maxItems', 24);
    for (const value of Object.values(node)) visit(value);
  };
  visit(schema);
  if (isCard) {
    grown(schema.properties.tokens, 'maxItems', 24);
    const effects = schema.definitions.effect.oneOf, option = effects.find(e => opOf(e) === 'choose_effect').properties.options.items.properties.target;
    for (const op of [
      object({op: {const: 'grant_hq_ability'}, abilities: {type: 'array', minItems: 1, maxItems: 4, items: {$ref: '#/definitions/ability'}}}, ['op', 'abilities']),
      object({op: {const: 'repeat_target'}, times: {oneOf: [{type: 'integer', minimum: 2, maximum: 16}, object({stat: {const: 'destroyed_count'}}, ['stat'])]}, selector: structuredClone(option), effects: {type: 'array', minItems: 1, maxItems: 4, items: {$ref: '#/definitions/scheduled_effect'}}}, ['op', 'times', 'selector', 'effects']),
    ]) if (!effects.some(entry => opOf(entry) === opOf(op))) { effects.push(op); did('ops'); }
  }
  return counts;
}

for (const name of ['card.schema.json', 'keyword.schema.json']) {
  const path = join(DOCS, name), raw = readFileSync(path, 'utf8'), schema = JSON.parse(raw);
  const counts = migrate(schema, name.startsWith('card'));
  const indent = /^\{\r?\n  /.test(raw) ? 2 : undefined;
  const text = JSON.stringify(schema, null, indent) + (raw.endsWith('\n') ? '\n' : '');
  writeFileSync(path, raw.includes('\r\n') ? text.replaceAll('\n', '\r\n') : text);
  console.log(name, JSON.stringify(counts));
}
