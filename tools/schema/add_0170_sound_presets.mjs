// 0.17.0: card sound slots may name a built-in preset ("builtin:<id>") instead of an uploaded sound hash.
// Idempotent. Run, then node tools/sync_contracts.mjs.
import {readFileSync, writeFileSync} from 'node:fs';
import {PRESETS} from '../audio/build_presets.mjs';

const HASH = '^[0-9a-f]{64}$';
export const SOUND_PATTERN = `^([0-9a-f]{64}|builtin:(${PRESETS.map(([id]) => id).join('|')}))$`;

let changed = 0;
const walk = (node) => {
  if (!node || typeof node !== 'object') return;
  const slots = node.properties?.sounds?.properties;
  if (slots && typeof slots === 'object') {
    for (const slot of Object.values(slots)) {
      if (slot?.type === 'string' && (slot.pattern === HASH || String(slot.pattern).startsWith('^([0-9a-f]{64}|builtin:'))) {
        if (slot.pattern !== SOUND_PATTERN) { slot.pattern = SOUND_PATTERN; changed++; }
      }
    }
  }
  for (const value of Object.values(node)) walk(value);
};
for (const name of ['card', 'keyword']) {
  const file = new URL(`../../docs/cards/${name}.schema.json`, import.meta.url);
  const raw = readFileSync(file, 'utf8');
  const schema = JSON.parse(raw);
  walk(schema);
  writeFileSync(file, JSON.stringify(schema, null, 2) + (raw.endsWith('\n') ? '\n' : ''));
}
console.log(`sound slots updated: ${changed}`);
