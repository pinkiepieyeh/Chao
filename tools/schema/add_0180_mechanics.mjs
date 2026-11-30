// One-off migration for 0.18.0 (prefixes, levels, player counters, breach). Idempotent.
//  - card/token fields: prefixes, level, level_style, rampage
//  - new ops: modify_player_counter (with at_zero branches), set_player_counter, breach
//  - transform.keep_state, modify_hand_cost.min_cost
//  - unit filters/selectors: prefix, without_prefix, min_level, max_level, rampant; card filters: prefix
//  - value sources: {player_counter}, stat healed_units, unit_stat level; unit_state is_rampant
//  - trigger own_accident_resolved
// node tools/schema/add_0180_mechanics.mjs
import {readFileSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const DOCS = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'docs', 'cards');
const opOf = entry => entry?.properties?.op?.const;
const label = max => ({type: 'string', minLength: 1, maxLength: max, pattern: '^[^\\s\\x00-\\x1f\\x7f-\\x9f]([^\\x00-\\x1f\\x7f-\\x9f]*[^\\s\\x00-\\x1f\\x7f-\\x9f])?$'});
const TOKEN_ID = {type: 'string', pattern: '^[a-z][a-z0-9_]{0,31}$'};
const LEVEL = {type: 'integer', minimum: 1, maximum: 5};

function eachArray(value, visit) {
  if (Array.isArray(value)) { visit(value); value.forEach(item => eachArray(item, visit)); }
  else if (value && typeof value === 'object') for (const key of Object.keys(value)) eachArray(value[key], visit);
}
function eachObject(value, visit) {
  if (Array.isArray(value)) value.forEach(item => eachObject(item, visit));
  else if (value && typeof value === 'object') { visit(value); for (const key of Object.keys(value)) eachObject(value[key], visit); }
}

const cardFields = {
  prefixes: {type: 'array', minItems: 1, maxItems: 3, uniqueItems: true, items: label(8)},
  level: LEVEL,
  level_style: {enum: ['roman', 'risk']},
  rampage: {type: 'object', additionalProperties: false, properties: {
    target: {enum: ['highest_attack', 'lowest_health']},
    action: {enum: ['attack', 'halve_health', 'strike_supports']},
    amount: {type: 'integer', minimum: 1, maximum: 10},
    reward_token: TOKEN_ID}, required: []},
};

function newOps() {
  const player = {enum: ['owner', 'opponent']};
  return [
    {type: 'object', additionalProperties: false, properties: {
      op: {const: 'modify_player_counter'}, player, counter: label(16),
      amount: {type: 'integer', minimum: -9, maximum: 9},
      initial: {type: 'integer', minimum: 0, maximum: 99},
      at_zero: {type: 'array', minItems: 1, maxItems: 3, items: {type: 'object', additionalProperties: false, properties: {
        premise: {$ref: '#/definitions/premise'},
        effects: {type: 'array', minItems: 1, maxItems: 4, items: {$ref: '#/definitions/branch_effect'}}}, required: ['effects']}}},
      required: ['op', 'player', 'counter', 'amount']},
    {type: 'object', additionalProperties: false, properties: {
      op: {const: 'set_player_counter'}, player, counter: label(16),
      amount: {type: 'integer', minimum: 0, maximum: 99}}, required: ['op', 'player', 'counter', 'amount']},
    {type: 'object', additionalProperties: false, properties: {
      op: {const: 'breach'}, player, token_id: TOKEN_ID,
      pool: {type: 'object', additionalProperties: false, properties: {
        player: {enum: ['owner', 'both']},
        filter: {type: 'object', additionalProperties: false, properties: {
          prefix: label(8), card_name: {type: 'string', minLength: 1, maxLength: 64}, name_contains: {type: 'string', minLength: 1, maxLength: 64},
          unit_class: {enum: ['infantry', 'tank', 'artillery', 'fighter', 'bomber']},
          sins: {type: 'array', minItems: 1, maxItems: 8, uniqueItems: true, items: {enum: [null, 'wrath', 'lust', 'sloth', 'gluttony', 'gloom', 'pride', 'envy']}}}, required: []}},
        required: ['player', 'filter']},
      spare_prefix: label(8)}, required: ['op']},
  ];
}

function migrate(schema) {
  const counts = {fields: 0, ops: 0, unitFilters: 0, cardFilters: 0, values: 0, stats: 0, states: 0, triggers: 0, misc: 0};
  for (const holder of [schema.properties, schema.definitions?.token?.properties]) {
    if (!holder) continue;
    for (const [key, value] of Object.entries(cardFields)) if (!holder[key]) { holder[key] = structuredClone(value); counts.fields++; }
  }
  eachArray(schema, list => {
    if (!list.some(entry => opOf(entry) === 'remove_hand')) return;
    for (const op of newOps()) if (!list.some(entry => opOf(entry) === opOf(op))) { list.push(op); counts.ops++; }
  });
  eachArray(schema, list => {
    // Value sources: wherever {stack_count} is offered, {player_counter} is offered beside it.
    const model = list.find(entry => entry?.properties && Object.keys(entry.properties).join() === 'stack_count');
    if (!model || list.some(entry => entry?.properties?.player_counter)) return;
    list.push({type: 'object', additionalProperties: false, properties: {player_counter: {type: 'object', additionalProperties: false,
      properties: {player: {enum: ['owner', 'opponent']}, counter: label(16)}, required: ['player', 'counter']}}, required: ['player_counter']});
    counts.values++;
  });
  eachObject(schema, node => {
    const p = node.properties;
    if (!p || typeof p !== 'object') return;
    if (opOf(node) === 'transform' && !p.keep_state) { p.keep_state = {type: 'boolean'}; counts.misc++; }
    if (opOf(node) === 'modify_hand_cost' && !p.min_cost) { p.min_cost = {type: 'integer', minimum: 0, maximum: 20}; counts.misc++; }
    const unitish = p.is_liberated || p.is_veteran || (p.attack_rank && p.not_chosen);
    if (unitish && !p.prefix) {
      Object.assign(p, {prefix: label(8), without_prefix: label(8), min_level: LEVEL, max_level: LEVEL, rampant: {type: 'boolean'}});
      counts.unitFilters++;
    } else if (!unitish && !p.op && (p.name_contains || p.card_name) && !p.test && !p.prefix && !p.player) {
      p.prefix = label(8); counts.cardFilters++;
    }
    if (p.stat?.enum?.includes('hand_shortfall') && !p.stat.enum.includes('healed_units')) { p.stat.enum.push('healed_units'); counts.stats++; }
    if (p.stat?.enum?.includes('base_attack') && p.target && !p.stat.enum.includes('level')) { p.stat.enum.push('level'); counts.stats++; }
    if (p.test?.const === 'unit_state' && p.state?.enum?.includes('in_front') && !p.state.enum.includes('is_rampant')) { p.state.enum.push('is_rampant'); counts.states++; }
    if (p.trigger?.enum?.includes('own_kredit_slot_gained') && !p.trigger.enum.includes('own_accident_resolved')) { p.trigger.enum.push('own_accident_resolved'); counts.triggers++; }
  });
  return counts;
}

for (const file of ['card.schema.json', 'keyword.schema.json']) {
  const path = join(DOCS, file), raw = readFileSync(path, 'utf8');
  const schema = JSON.parse(raw);
  const counts = migrate(schema);
  const indent = raw.startsWith('{\n  ') || raw.startsWith('{\r\n  ') ? 2 : undefined;
  writeFileSync(path, JSON.stringify(schema, null, indent) + (raw.endsWith('\n') ? '\n' : ''));
  console.log(file, JSON.stringify(counts));
}
