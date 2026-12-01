// One-off migration for 0.20.2 (#185 #186 #187 #188 #189 #193). Idempotent. Card schema only: keyword templates keep their effects.
//  - #188 swap_position: target selected_units with "with":"each_other"; select_units.same_controller
//  - #189 grant_ability: return_to_hand inside granted abilities
//  - #185 grant_ability: target summoned; granted triggers after_attacked, own_unit_died, enemy_unit_died
//  - #186 grant_keyword: registered standard.* / custom.* keywords with params; modify_stacks, set_stacks,
//         set_combat_priority and set_attack_limit accept target summoned
//  - #187 summon: row trigger_unit (where the unit that died stood)
//  - #193 counter_trigger: side-free events (unit_died, order_played, ...); counter_filter picks side and row
// node tools/schema/add_0202_mechanics.mjs
import {readFileSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const DOCS = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'docs', 'cards');
const opOf = entry => entry?.properties?.op?.const;
const NON_CORE = {type: 'string', pattern: '^(standard|custom)[.][a-z][a-z0-9_]{0,31}$', maxLength: 96};
const PARAMS = {type: 'object', maxProperties: 4, propertyNames: {type: 'string', pattern: '^[a-z][a-z0-9_]{0,23}$'},
  additionalProperties: {oneOf: [{type: 'integer', minimum: -100, maximum: 100}, {type: 'string', pattern: '^[a-z][a-z0-9_]{0,31}$'}]}};
const GRANTED_RETURN_TARGETS = ['self', 'all_friendly_units', 'all_enemy_units', 'random_friendly_unit', 'random_enemy_unit', 'all_units', 'all_other_friendly_units', 'self_and_trigger'];

const addEnum = (schema, values) => {
  let added = 0;
  for (const value of values) if (!schema.enum.includes(value)) { schema.enum.push(value); added++; }
  return added;
};

function migrate(schema) {
  const counts = {swap: 0, select: 0, grantAbility: 0, grantedReturn: 0, grantKeyword: 0, summonedTargets: 0, summon: 0, counterEvents: 0};
  // Only the three effect lists a card writes directly; grant_keyword inside modify_cards.grant_abilities stays core-only.
  for (const list of ['effect', 'branch_effect', 'scheduled_effect'].map(name => schema.definitions?.[name]?.oneOf).filter(Boolean)) {
    for (const node of list) {
      const p = node.properties, op = opOf(node);
      if (op === 'swap_position') {
        counts.swap += addEnum(p.target, ['selected_units']);
        if (p.with.const === 'self') { p.with = {enum: ['self', 'each_other']}; counts.swap++; }
      }
      if (op === 'select_units' && !p.same_controller) { p.same_controller = {type: 'boolean'}; counts.select++; }
      if (op === 'grant_ability') {
        counts.grantAbility += addEnum(p.target, ['summoned']);
        counts.grantAbility += addEnum(p.ability.properties.trigger, ['after_attacked', 'own_unit_died', 'enemy_unit_died']);
        const inner = p.ability.properties.effects.items.oneOf;
        if (!inner.some(entry => opOf(entry) === 'return_to_hand')) {
          const filter = structuredClone(inner.find(entry => opOf(entry) === 'suppress').properties.unit_filter);
          inner.push({type: 'object', additionalProperties: false, properties: {op: {const: 'return_to_hand'}, target: {enum: GRANTED_RETURN_TARGETS}, unit_filter: filter}, required: ['op', 'target']});
          counts.grantedReturn++;
        }
      }
      if (op === 'grant_keyword') {
        if (p.keyword_id.enum) { p.keyword_id = {oneOf: [{enum: p.keyword_id.enum}, NON_CORE]}; counts.grantKeyword++; }
        if (p.keyword_version.maximum < 99) { p.keyword_version.maximum = 99; counts.grantKeyword++; }
        if (!p.params) { p.params = structuredClone(PARAMS); counts.grantKeyword++; }
      }
      if (['modify_stacks', 'set_stacks', 'set_combat_priority', 'set_attack_limit'].includes(op)) counts.summonedTargets += addEnum(p.target, ['summoned']);
      if (op === 'summon' && p.row.const === 'support') { p.row = {enum: ['support', 'trigger_unit']}; counts.summon++; }
    }
  }
  // #193: side-free counter events beside the existing enemy_* triggers, for cards and tokens.
  for (const holder of [schema.properties, schema.definitions?.token?.properties]) {
    const trigger = holder?.counter_trigger;
    if (!trigger) continue;
    for (const option of trigger.oneOf) {
      const list = option.enum ?? option.items?.enum;
      if (list) counts.counterEvents += addEnum({enum: list}, COUNTER_EVENTS);
    }
  }
  return counts;
}
const COUNTER_EVENTS = ['unit_deployed', 'unit_entered_hand', 'unit_moved', 'unit_attacks', 'unit_attacked', 'unit_died', 'unit_ability_triggered', 'unit_liberated', 'unit_retreated', 'order_played', 'order_entered_hand', 'counter_placed', 'counter_entered_hand', 'field_played', 'field_entered_hand', 'field_ability_triggered'];

const path = join(DOCS, 'card.schema.json'), raw = readFileSync(path, 'utf8');
const schema = JSON.parse(raw);
const counts = migrate(schema);
const indent = raw.startsWith('{\n  ') || raw.startsWith('{\r\n  ') ? 2 : undefined;
writeFileSync(path, JSON.stringify(schema, null, indent) + (raw.endsWith('\n') ? '\n' : ''));
console.log('card.schema.json', JSON.stringify(counts));
