#!/usr/bin/env node
import fs from "node:fs";

const [, , file, ...paths] = process.argv;
if (!file || paths.length === 0) {
  process.stderr.write("Usage: probe-gjson.mjs <json-file> <path>...\n");
  process.exit(1);
}

let root;
try {
  root = JSON.parse(fs.readFileSync(file, "utf8"));
} catch (error) {
  process.stderr.write(`Invalid JSON: ${String(error.message || error)}\n`);
  process.exit(1);
}

function splitPath(path) {
  const parts = [];
  let part = "";
  let escaped = false;
  for (const char of path) {
    if (escaped) {
      part += char;
      escaped = false;
    } else if (char === "\\") {
      escaped = true;
    } else if (char === ".") {
      parts.push(part);
      part = "";
    } else {
      part += char;
    }
  }
  if (escaped) part += "\\";
  parts.push(part);
  return parts;
}

function resolve(value, parts) {
  if (parts.length === 0) return value;
  const [part, ...rest] = parts;
  if (part === "#") {
    if (!Array.isArray(value)) return undefined;
    if (rest.length === 0) return value.length;
    return value.map(item => resolve(item, rest)).filter(item => item !== undefined);
  }
  if (Array.isArray(value) && /^(0|[1-9][0-9]*)$/.test(part)) {
    return resolve(value[Number(part)], rest);
  }
  if (value !== null && typeof value === "object" && Object.hasOwn(value, part)) {
    return resolve(value[part], rest);
  }
  return undefined;
}

function kind(value) {
  if (value === undefined) return "missing";
  if (value === null) return "null";
  if (Array.isArray(value)) return "array";
  return typeof value === "object" ? "object" : typeof value;
}

function capped(value) {
  if (typeof value === "string") return value.slice(0, 120);
  if (value !== null && typeof value === "object") {
    const encoded = JSON.stringify(value);
    return encoded.length <= 120 ? value : encoded.slice(0, 120);
  }
  return value;
}

for (const path of paths) {
  const value = resolve(root, splitPath(path));
  const values = value === undefined ? [] : Array.isArray(value) ? value.slice(0, 2) : [value];
  process.stdout.write(JSON.stringify({ path, kind: kind(value), sample: values.map(capped) }) + "\n");
}
