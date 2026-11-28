// One-off migration for 0.16.0 (issues #175 #184). Idempotent.
//  - new op remove_extrinsic_stats {target, durations?, keep_capacity?, clear_stacks?}: strips the stat layers a unit
//    has gained, keeping keywords, abilities, auras and keyword bonuses (#184)
//  - transfer_card filter.cost_above_discarded: only cards that cost more than the card the same group discarded (#175)
// node tools/schema/add_0160_mechanics.mjs
import {readFileSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const DOCS = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'docs', 'cards');
const opOf = entry => entry?.properties?.op?.const;
const hasOp = (list, op) => list.some(entry => opOf(entry) === op);

function eachArray(value, visit) {
  if (Array.isArray(value)) { visit(value); value.forEach(item => eachArray(item, visit)); }
  else if (value && typeof value === 'object') for (const key of Object.keys(value)) eachArray(value[key], visit);
}
function eachObject(value, visit) {
  if (Array.isArray(value)) value.forEach(item => eachObject(item, visit));
  else if (value && typeof value === 'object') { visit(value); for (const key of Object.keys(value)) eachObject(value[key], visit); }
}

function migrate(schema) {
  const counts = {ops: 0, filters: 0};
  // Every effect list that knows remove_keyword gets the new op beside it, with the same targets.
  eachArray(schema, list => {
    const model = list.find(entry => opOf(entry) === 'remove_keyword');
    if (!model || hasOp(list, 'remove_extrinsic_stats')) return;
    const properties = {op: {const: 'remove_extrinsic_stats'}, target: structuredClone(model.properties.target)};
    if (model.properties.unit_filter) properties.unit_filter = structuredClone(model.properties.unit_filter);
    properties.durations = {type: 'array', minItems: 1, maxItems: 3, uniqueItems: true, items: {enum: ['all', 'battle', 'end_of_turn', 'match']}};
    properties.keep_capacity = {type: 'boolean'};
    properties.clear_stacks = {type: 'boolean'};
    list.push({type: 'object', additionalProperties: false, properties, required: ['op', 'target']});
    counts.ops++;
  });
  eachObject(schema, node => {
    const filter = opOf(node) === 'transfer_card' ? node.properties.filter : null;
    if (filter?.properties && !filter.properties.cost_above_discarded) { filter.properties.cost_above_discarded = {const: true}; counts.filters++; }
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
