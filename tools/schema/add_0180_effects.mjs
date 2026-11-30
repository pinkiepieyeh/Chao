// 0.18.0: card effects. media.effects names, per battle moment, a built-in effect ("builtin:<id>")
// or the SHA-256 of a chao-vfx-v1 recipe file (data/effects/<id>.json). Idempotent.
// node tools/schema/add_0180_effects.mjs && node tools/sync_contracts.mjs
import {readFileSync, writeFileSync} from 'node:fs';

export const EFFECT_SLOTS = ['play', 'deploy', 'attack', 'hit', 'heal', 'death', 'trigger'];
const builtin = JSON.parse(readFileSync(new URL('../../data/vfx/builtin.json', import.meta.url), 'utf8'));
export const EFFECT_PATTERN = `^([0-9a-f]{64}|builtin:(${Object.keys(builtin).join('|')}))$`;

const effects = () => ({
  type: 'object',
  additionalProperties: false,
  description: 'Per-moment battle effect: builtin:<id> or the SHA-256 of a chao-vfx-v1 recipe in data/effects.',
  properties: Object.fromEntries(EFFECT_SLOTS.map(slot => [slot, {type: 'string', pattern: EFFECT_PATTERN}])),
});

let changed = 0;
const walk = node => {
  if (!node || typeof node !== 'object') return;
  const props = node.properties;
  if (props?.sounds?.properties && props.background && props.music) {
    const next = effects();
    if (JSON.stringify(props.effects) !== JSON.stringify(next)) { props.effects = next; changed++; }
  }
  for (const value of Object.values(node)) walk(value);
};
const file = new URL('../../docs/cards/card.schema.json', import.meta.url);
const raw = readFileSync(file, 'utf8');
const schema = JSON.parse(raw);
walk(schema);
writeFileSync(file, JSON.stringify(schema, null, 2) + (raw.endsWith('\n') ? '\n' : ''));
console.log(`effect slots updated: ${changed}`);
