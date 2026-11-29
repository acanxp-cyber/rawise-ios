import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

/**
 * Every string the Swift code asks for must exist in the generated table, or the screen shows a raw key
 * like "overview.save". This cannot be a compiler check, so it is done here.
 */

const ROOT = 'RateWise';
const tablePath = join(ROOT, 'Generated', 'Strings.swift');
const table = new Set();
for (const line of readFileSync(tablePath, 'utf8').split('\n')) {
  const match = line.match(/^ {8}"([^"]+)": "/);
  if (match) table.add(match[1]);
}

function walk(dir, out = []) {
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry);
    if (statSync(full).isDirectory()) {
      if (entry.endsWith('.xcassets') || entry.endsWith('.lproj')) continue;
      walk(full, out);
    } else if (entry.endsWith('.swift')) {
      out.push(full);
    }
  }
  return out;
}

const files = walk(ROOT).filter((file) => !file.includes('Generated'));

const used = new Map(); // key -> [file]
const dynamic = [];

for (const file of files) {
  const text = readFileSync(file, 'utf8');
  for (const match of text.matchAll(/L\.(?:s|f)\("([^"\\]+)"/g)) {
    const key = match[1];
    if (!used.has(key)) used.set(key, []);
    used.get(key).push(file);
  }
  // A key built at runtime cannot be checked here; list them so they are not forgotten.
  for (const match of text.matchAll(/L\.(?:s|f)\("([^"]*\\\([^"]*)"/g)) {
    dynamic.push(`${file}: ${match[1]}`);
  }
  for (const match of text.matchAll(/summaryKey: "([^"]+)"/g)) {
    const key = match[1];
    if (!used.has(key)) used.set(key, []);
    used.get(key).push(file);
  }
  // Navigation titles are built from the page name.
  for (const match of text.matchAll(/titleKey \{ "page\.\\\(rawValue\)" \}/g)) {
    dynamic.push(`${file}: page.\\(rawValue)`);
  }
}

const missing = [...used.entries()].filter(([key]) => !table.has(key));

console.log(`table: ${table.size} keys`);
console.log(`referenced: ${used.size} keys in ${files.length} files`);

if (dynamic.length > 0) {
  console.log('\nbuilt at runtime (checked by the plan and page lists below):');
  for (const line of new Set(dynamic)) console.log(`  ${line}`);
}

// The runtime-built keys, resolved the same way the app resolves them.
const runtimeKeys = [];
for (const file of files) {
  const text = readFileSync(file, 'utf8');
  for (const match of text.matchAll(/summaryKey: "([^"]+)"/g)) runtimeKeys.push(match[1]);
  for (const match of text.matchAll(/case (overview|homes|plans|usage|alerts|data|settings|pricing|legal)\b/g)) {
    runtimeKeys.push(`page.${match[1]}`);
  }
}
for (const name of ['hourly', 'gaps', 'short', 'multiYear']) runtimeKeys.push(`warn.${name}`);
for (const name of ['notGreenButton', 'noIntervals', 'wrongUnits', 'tooCoarse', 'unreadable']) {
  runtimeKeys.push(`err.${name}`);
}

const runtimeMissing = [...new Set(runtimeKeys)].filter((key) => !table.has(key));

if (missing.length === 0 && runtimeMissing.length === 0) {
  console.log('\nAll keys resolve.');
} else {
  for (const [key, where] of missing) console.log(`MISSING ${key}  (${where.join(', ')})`);
  for (const key of runtimeMissing) console.log(`MISSING at runtime ${key}`);
  process.exitCode = 1;
}
