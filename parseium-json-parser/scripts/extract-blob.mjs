import fs from 'node:fs';

const [rawLocator, outFile] = process.argv.slice(2);
const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const html = Buffer.concat(chunks).toString('utf8');

function attr(attrs, name) {
  const quoted = attrs.match(new RegExp(`\\b${name}\\s*=\\s*(["'])(.*?)\\1`, 'i'));
  if (quoted) return quoted[2];
  const bare = attrs.match(new RegExp(`\\b${name}\\s*=\\s*([^\\s>]+)`, 'i'));
  return bare ? bare[1] : '';
}

const scripts = [];
for (const match of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi)) {
  scripts.push({attrs: match[1], text: match[2]});
}

function selectorBlob(locator) {
  let match = locator.match(/^#([A-Za-z_][\w-]*)$/) || locator.match(/^script#([A-Za-z_][\w-]*)$/);
  if (match) return scripts.find((script) => attr(script.attrs, 'id') === match[1])?.text;

  match = locator.match(/^script\[id=(['"])(.*?)\1\]$/i);
  if (match) return scripts.find((script) => attr(script.attrs, 'id') === match[2])?.text;

  match = locator.match(/^script\[type=(['"])(.*?)\1\](?::nth-of-type\((\d+)\))?$/i);
  if (match) {
    const candidates = scripts.filter((script) => attr(script.attrs, 'type') === match[2]);
    return candidates[(Number(match[3] || 1) - 1)]?.text;
  }

  match = locator.match(/^script:nth-of-type\((\d+)\)$/i);
  if (match) return scripts[Number(match[1]) - 1]?.text;
  if (locator === 'script') return scripts[0]?.text;
  return undefined;
}

let blob = selectorBlob(rawLocator);
if (blob === undefined) {
  let pattern = rawLocator.startsWith('regex:') ? rawLocator.slice(6) : rawLocator;
  let flags = '';
  if (pattern.startsWith('(?s)')) {
    pattern = pattern.slice(4);
    flags = 's';
  }
  let regex;
  try { regex = new RegExp(pattern, flags); }
  catch (error) {
    process.stderr.write(`extract-blob.sh: invalid selector or regex: ${error.message}\n`);
    process.exit(1);
  }
  const match = regex.exec(html);
  if (!match || match[1] === undefined) {
    process.stderr.write('extract-blob.sh: selector matched no script, or regex matched no capture group 1\n');
    process.exit(1);
  }
  blob = match[1];
}

fs.writeFileSync(outFile, blob);
let value;
try { value = JSON.parse(blob); } catch { value = undefined; }
let topKeys = [];
if (Array.isArray(value)) {
  const first = value.find((item) => item && typeof item === 'object' && !Array.isArray(item));
  topKeys = [`(array:${value.length})`, ...(first ? Object.keys(first) : [])].slice(0, 8);
} else if (value && typeof value === 'object') {
  topKeys = Object.keys(value).slice(0, 8);
}
process.stdout.write(`${JSON.stringify({bytes: Buffer.byteLength(blob), top_keys: topKeys})}\n`);
