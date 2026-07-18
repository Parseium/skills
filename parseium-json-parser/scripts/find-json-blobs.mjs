const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const html = Buffer.concat(chunks).toString('utf8');

function attr(attrs, name) {
  const quoted = attrs.match(new RegExp(`\\b${name}\\s*=\\s*(["'])(.*?)\\1`, 'i'));
  if (quoted) return quoted[2];
  const bare = attrs.match(new RegExp(`\\b${name}\\s*=\\s*([^\\s>]+)`, 'i'));
  return bare ? bare[1] : '';
}

function cssString(value) {
  return value.replace(/\\/g, '\\\\').replace(/"/g, '\\"');
}

function topKeys(value) {
  if (Array.isArray(value)) {
    const first = value.find((item) => item && typeof item === 'object' && !Array.isArray(item));
    return [`(array:${value.length})`, ...(first ? Object.keys(first) : [])].slice(0, 8);
  }
  return value && typeof value === 'object' ? Object.keys(value).slice(0, 8) : [];
}

function balancedValue(text, open) {
  const stack = [];
  let inString = false;
  let escaped = false;
  for (let i = open; i < text.length; i += 1) {
    const ch = text[i];
    if (inString) {
      if (escaped) escaped = false;
      else if (ch === '\\') escaped = true;
      else if (ch === '"') inString = false;
      continue;
    }
    if (ch === '"') {
      inString = true;
    } else if (ch === '{' || ch === '[') {
      stack.push(ch);
    } else if (ch === '}' || ch === ']') {
      const want = ch === '}' ? '{' : '[';
      if (stack.pop() !== want) return null;
      if (stack.length === 0) return text.slice(open, i + 1);
    }
  }
  return null;
}

function assignment(text) {
  const re = /\b(?:(window)\s*\.\s*([A-Za-z_$][\w$]*)|(var|let|const)\s+([A-Za-z_$][\w$]*))\s*=\s*([{[])/g;
  const match = re.exec(text);
  if (!match) return null;
  const open = match.index + match[0].lastIndexOf(match[5]);
  const blob = balancedValue(text, open);
  const name = match[1] ? `window.${match[2]}` : match[4];
  const escapedName = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const prefix = match[1] ? escapedName : `${match[3]}\\s+${escapedName}`;
  const brackets = match[5] === '{' ? '\\{.*?\\}' : '\\[.*?\\]';
  return {blob, pattern: `(?s)${prefix}\\s*=\\s*(${brackets})\\s*;`};
}

const scripts = [];
const scriptRE = /<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi;
let match;
while ((match = scriptRE.exec(html)) !== null) {
  scripts.push({attrs: match[1], text: match[2]});
}

const out = [];
for (let index = 0; index < scripts.length && out.length < 20; index += 1) {
  const {attrs, text} = scripts[index];
  const id = attr(attrs, 'id');
  const type = attr(attrs, 'type');
  let direct;
  let parses = false;
  try {
    direct = JSON.parse(text);
    parses = true;
  } catch {
    direct = undefined;
  }

  const assign = parses ? null : assignment(text);
  if (!parses && !assign) continue;

  let embedded;
  if (assign?.blob) {
    try { embedded = JSON.parse(assign.blob); } catch { embedded = undefined; }
  }
  const locator = id
    ? (/^[A-Za-z_][\w-]*$/.test(id) ? `script#${id}` : `script[id="${cssString(id)}"]`)
    : type ? `script[type="${cssString(type)}"]`
      : `script:nth-of-type(${index + 1})`;
  const row = {
    locator,
    bytes: Buffer.byteLength(text),
    parses_as_json: parses,
    top_keys: topKeys(parses ? direct : embedded),
  };
  if (assign) row.pattern = assign.pattern;
  out.push(row);
}

process.stdout.write(`${JSON.stringify(out)}\n`);
