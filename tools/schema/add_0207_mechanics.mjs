// One-off migration for 0.20.7 (#209 #216 #222 #224 #225). Idempotent. Card and keyword schemas.
//  - #209 rarity "abnormality", card field abnormality {breach_token, return_on_leave}, op switch_form
//  - #216 card field goal {trigger, count, premise, reward}, triggers own/enemy/any_card_developed
//  - #222 op evolve
//  - #224 token field shared {id, version}
//  - #225 op queue_counters
// node tools/schema/add_0207_mechanics.mjs
import {readFileSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const DOCS = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'docs', 'cards');
const opOf = entry => entry?.properties?.op?.const;
const TOKEN_ID = {type: 'string', pattern: '^[a-z][a-z0-9_]{0,31}$'};
const PREFIX = {type: 'string', minLength: 1, maxLength: 8, pattern: '^[^\\s\\x00-\\x1f\\x7f-\\x9f]([^\\x00-\\x1f\\x7f-\\x9f]*[^\\s\\x00-\\x1f\\x7f-\\x9f])?$'};
const DEVELOPED = ['own_card_developed', 'enemy_card_developed', 'any_card_developed'];
// Events a goal can count: the ones a headquarters can listen to.
const GOAL_EVENTS = ['own_unit_deployed', 'enemy_unit_deployed', 'own_order_played', 'enemy_order_played', 'own_card_played', 'enemy_card_played', 'own_counter_triggered', 'own_counter_returned', 'own_unit_died', 'enemy_unit_died', 'own_unit_entered', 'enemy_unit_entered', 'own_unit_attacked_hq', 'enemy_unit_attacked_hq', 'own_unit_became_veteran', 'enemy_unit_became_veteran', 'own_unit_attacked', 'enemy_unit_attacked', 'own_unit_retreated', 'enemy_unit_retreated', 'own_unit_returned', 'enemy_unit_returned', 'own_token_unit_deployed', 'enemy_token_unit_deployed', 'own_token_unit_summoned', 'enemy_token_unit_summoned', 'own_hq_damaged', 'enemy_hq_damaged', 'own_kredit_slot_gained', 'enemy_kredit_slot_gained', 'own_accident_resolved', 'own_card_drawn', 'enemy_card_drawn', 'any_card_drawn', 'own_card_discarded', 'enemy_card_discarded', 'any_card_discarded', ...DEVELOPED];
const object = (properties, required) => ({type: 'object', additionalProperties: false, properties, required});

const ops = parameterized => [
  object({op: {const: 'queue_counters'}, amount: {type: 'integer', minimum: 1, maximum: 5}}, ['op', 'amount']),
  object({op: {const: 'evolve'}, target: {const: 'chosen'}, cost_delta: parameterized({type: 'integer', minimum: 1, maximum: 10}), inherit: {enum: ['none', 'permanent']}, keep_state: {type: 'boolean'}}, ['op', 'target', 'cost_delta']),
  object({op: {const: 'switch_form'}, to: {enum: ['breach', 'contain']}, token_id: {...TOKEN_ID}, keep_state: {type: 'boolean'}, spare_prefix: {...PREFIX}}, ['op', 'to']),
];
const cardFields = () => ({
  goal: object({
    trigger: {enum: [...GOAL_EVENTS]}, count: {type: 'integer', minimum: 1, maximum: 99}, premise: {$ref: '#/definitions/premise'},
    reward: {type: 'array', minItems: 1, maxItems: 4, items: {$ref: '#/definitions/ability'}}}, ['trigger', 'count', 'reward']),
  abnormality: object({breach_token: {...TOKEN_ID}, return_on_leave: {enum: ['discard', 'contain']}}, ['breach_token']),
});

function migrate(schema, isCard) {
  const counts = {};
  const did = name => { counts[name] = (counts[name] ?? 0) + 1; };
  const parameterized = isCard ? value => value : value => ({oneOf: [value, {type: 'object', additionalProperties: false, properties: {param: {type: 'string', pattern: '^[a-z][a-z0-9_]{0,23}$'}}, required: ['param']}]});
  const visit = node => {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) {
      if (node.some(entry => opOf(entry) === 'breach')) for (const op of ops(parameterized)) if (!node.some(entry => opOf(entry) === opOf(op))) { node.push(op); did('ops'); }
      node.forEach(visit); return;
    }
    if (Array.isArray(node.enum)) {
      if (node.enum.includes('enemy_unit_attacked_hq') && node.enum.includes('any_card_discarded')) for (const t of DEVELOPED) if (!node.enum.includes(t)) { node.enum.push(t); did('triggers'); }
      if (node.enum.includes('elite') && !node.enum.includes('abnormality')) { node.enum.push('abnormality'); did('rarity'); }
    }
    for (const value of Object.values(node)) visit(value);
  };
  visit(schema);
  if (isCard) {
    for (const [key, value] of Object.entries(cardFields())) if (!schema.properties[key]) { schema.properties[key] = value; did(key); }
    const token = schema.definitions.token.properties;
    if (!token.shared) { token.shared = object({id: {...TOKEN_ID}, version: {type: 'integer', minimum: 1, maximum: 999}}, ['id', 'version']); did('shared'); }
  }
  return counts;
}

for (const name of ['card.schema.json', 'keyword.schema.json']) {
  const path = join(DOCS, name), raw = readFileSync(path, 'utf8'), schema = JSON.parse(raw);
  const counts = migrate(schema, name.startsWith('card'));
  const indent = /^\{\r?\n  /.test(raw) ? 2 : undefined;
  writeFileSync(path, JSON.stringify(schema, null, indent) + (raw.endsWith('\n') ? '\n' : ''));
  console.log(name, JSON.stringify(counts));
}
