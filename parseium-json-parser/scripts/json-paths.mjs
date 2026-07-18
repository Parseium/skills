import fs from 'node:fs';

const [file, needle] = process.argv.slice(2);
let root;
try {
  root = JSON.parse(fs.readFileSync(file, 'utf8'));
} catch (error) {
  process.stderr.write(`json-paths.sh: invalid JSON: ${error.message}\n`);
  process.exit(1);
}

function kind(value) {
  if (value === null) return 'null';
  if (Array.isArray(value)) return 'array';
  return typeof value;
}

function short(value, max = 120) {
  return value.length <= max ? value : `${value.slice(0, max - 1)}…`;
}

if (needle === undefined) {
  let result;
  if (Array.isArray(root)) {
    const first = root[0];
    result = {kind: 'array', length: root.length, item_kind: kind(first)};
    if (first && typeof first === 'object' && !Array.isArray(first)) {
      result.item_keys = Object.entries(first).slice(0, 30).map(([key, value]) => {
        const row = {key: short(key), kind: kind(value)};
        if (Array.isArray(value)) row.length = value.length;
        return row;
      });
      if (Object.keys(first).length > result.item_keys.length) result.truncated = true;
    }
  } else if (root && typeof root === 'object') {
    result = {kind: 'object', keys: []};
    for (const [key, value] of Object.entries(root).slice(0, 30)) {
      const row = {key: short(key), kind: kind(value)};
      if (Array.isArray(value)) row.length = value.length;
      result.keys.push(row);
      if (Buffer.byteLength(JSON.stringify(result)) > 1900) {
        result.keys.pop();
        result.truncated = true;
        break;
      }
    }
    if (Object.keys(root).length > result.keys.length) result.truncated = true;
  } else {
    result = {kind: kind(root)};
  }
  process.stdout.write(`${JSON.stringify(result)}\n`);
  process.exit(0);
}

const numericNeedle = /^[-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?$/i.test(needle)
  ? Number(needle) : null;
const foldedNeedle = needle.toLowerCase();
const matches = [];
const stack = [{value: root, parts: []}];
let truncated = false;

function escapeKey(key) {
  return key.replace(/([\\.*?#|!@])/g, '\\$1');
}

function render(parts, fanout) {
  return parts.map((part) => part.index && fanout ? '#' : part.value).join('.');
}

function isMatch(value) {
  if (typeof value === 'string') return value.toLowerCase().includes(foldedNeedle);
  return typeof value === 'number' && numericNeedle !== null && value === numericNeedle;
}

while (stack.length > 0) {
  const current = stack.pop();
  const value = current.value;
  if (Array.isArray(value)) {
    for (let i = value.length - 1; i >= 0; i -= 1) {
      stack.push({value: value[i], parts: [...current.parts, {value: String(i), index: true}]});
    }
  } else if (value && typeof value === 'object') {
    const entries = Object.entries(value);
    for (let i = entries.length - 1; i >= 0; i -= 1) {
      stack.push({value: entries[i][1], parts: [...current.parts, {value: escapeKey(entries[i][0]), index: false}]});
    }
  } else if (isMatch(value)) {
    const path = render(current.parts, false);
    const arrayHint = current.parts.some((part) => part.index) ? render(current.parts, true) : undefined;
    const row = {path};
    if (arrayHint) row.array_hint = arrayHint;
    const candidate = {needle, matches: [...matches, row], truncated: stack.length > 0};
    if (matches.length >= 20 || Buffer.byteLength(JSON.stringify(candidate)) > 1900) {
      truncated = true;
      break;
    }
    matches.push(row);
  }
}
if (stack.length > 0) truncated = true;
process.stdout.write(`${JSON.stringify({needle, matches, truncated})}\n`);
