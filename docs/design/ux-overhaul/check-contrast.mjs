// Checks the text and icon contrast of tokens.css in both themes.
//   node docs/design/ux-overhaul/check-contrast.mjs
import { readFileSync } from 'node:fs';

const css = readFileSync(new URL('./tokens.css', import.meta.url), 'utf8');
const theme = (name) => {
  const body = css.match(new RegExp(`\\n\\.${name}\\{([\\s\\S]*?)\\n\\}`))[1];
  return Object.fromEntries(
    [...body.matchAll(/--([\w-]+):(#[0-9a-f]{6})\b/g)].map((m) => [m[1], m[2]]));
};
const light = (hex) => {
  const [r, g, b] = [1, 3, 5].map((i) => {
    const v = parseInt(hex.slice(i, i + 2), 16) / 255;
    return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const ratio = (a, b) => {
  const [x, y] = [light(a), light(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
};

const surfaces = ['background', 'surface', 'surface-raised'];
const pairs = [];
for (const s of surfaces) {
  for (const t of ['ink', 'ink-muted', 'primary', 'danger']) pairs.push([t, s, 4.5]);
  pairs.push(['line-strong', s, 3], ['now', s, 3]);
}
pairs.push(['on-primary', 'primary', 4.5], ['on-primary', 'primary-pressed', 4.5],
  ['on-primary-tint', 'primary-tint', 4.5], ['ink-muted', 'primary-tint', 4.5],
  ['on-header', 'header', 4.5], ['on-header-muted', 'header', 4.5],
  ['on-header', 'header-well', 4.5], ['on-header-selected', 'header-selected', 4.5],
  ['on-danger', 'danger', 4.5], ['on-danger', 'danger-pressed', 4.5],
  ['on-now', 'now', 4.5], ['on-message', 'message', 4.5], ['message-action', 'message', 4.5]);
for (const c of ['danger', 'success', 'warning']) pairs.push([`on-${c}-tint`, `${c}-tint`, 4.5]);
for (const c of ['flight', 'stay', 'transport', 'dining', 'attraction', 'entertainment', 'other']) {
  pairs.push([`on-${c}`, c, 4.5]);
}
for (let n = 1; n <= 8; n++) {
  pairs.push(['on-city', `city${n}`, 4.5], ['ink', `city${n}-tint`, 4.5], ['ink-muted', `city${n}-tint`, 4.5]);
}

let failed = 0;
for (const name of ['light', 'dark']) {
  const t = theme(name);
  for (const [fg, bg, min] of pairs) {
    if (!t[fg] || !t[bg]) throw new Error(`Missing token in ${name}: ${fg} or ${bg}`);
    const r = ratio(t[fg], t[bg]);
    if (r < min) {
      failed++;
      console.log(`FAIL ${name}: ${fg} on ${bg} is ${r.toFixed(2)}, needs ${min}`);
    }
  }
}
console.log(`${pairs.length * 2 - failed} of ${pairs.length * 2} pairs pass`);
process.exit(failed ? 1 : 0);
