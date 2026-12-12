#!/usr/bin/env node
// Validates every GraphQL document in the app's Swift """ literals against the
// catalog backend's schema. The app has no codegen, so a renamed field would
// otherwise only show up at runtime, as a decode error or a silent nil.
//
//   node scripts/check-graphql.mjs                 every document in Trophy Rooms/
//   node scripts/check-graphql.mjs <file.swift>…   only the documents in these files
//
// A \(Type.name) inside a document is replaced by the """ literal bound to
// `name` in `Type`, as Swift composes it; anything else interpolated is an error.
// Exits 1 if a checked document has an error, or a file named holds no document.
import { createRequire } from "node:module";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const backend = resolve(root, "../trophy-rooms-backend-catalog");
const { buildSchema, parse, validate } = createRequire(join(backend, "package.json"))("graphql");
const schema = buildSchema(readFileSync(join(backend, "schema.graphql"), "utf8"));

const swiftFiles = (dir) =>
  readdirSync(dir, { withFileTypes: true }).flatMap((entry) =>
    entry.isDirectory() ? swiftFiles(join(dir, entry.name)) : entry.name.endsWith(".swift") ? [join(dir, entry.name)] : []
  );

// An operation starts a line: keyword, an optional name (interpolation allowed), then ( or {
// on the same line. A field called subscription with no arguments or selection doesn't match.
const isOperation = (raw) => /^[ \t]*(query|mutation|subscription)\b[ \t]*(\w|\\\([^)]*\))*[ \t]*[({]/m.test(raw);

// Every """ literal, with the name it's bound to and the type declared nearest above it
const literals = swiftFiles(join(root, "Trophy Rooms")).flatMap((file) => {
  const source = readFileSync(file, "utf8");
  return [...source.matchAll(/(?:\b(?:let|var)\s+(\w+)\s*(?::\s*String\s*)?=\s*)?"""\n([\s\S]*?)\n[ \t]*"""/g)].map((m) => {
    const before = source.slice(0, m.index);
    const owner = [...before.matchAll(/\b(?:struct|class|enum|extension|actor)\s+(\w+)/g)].at(-1)?.[1];
    return { file, line: before.split("\n").length, name: m[1], owner, raw: m[2] };
  });
});
const snippets = literals.filter((lit) => lit.name && !isOperation(lit.raw));

// The text Swift builds from a literal: escapes decoded, snippets interpolated
function swiftText(lit, problems, seen = [lit]) {
  let out = "";
  for (let i = 0; i < lit.raw.length; i++) {
    const c = lit.raw[i];
    if (c !== "\\") {
      out += c;
      continue;
    }
    const next = lit.raw[++i];
    if (next !== "(") {
      out += { n: "\n", t: "\t", '"': '"', "'": "'", "\\": "\\", "\n": "" }[next] ?? `\\${next}`;
      continue;
    }
    let depth = 1;
    let end = i + 1;
    for (; end < lit.raw.length && depth > 0; end++) depth += { "(": 1, ")": -1 }[lit.raw[end]] ?? 0;
    const expr = lit.raw.slice(i + 1, end - 1).trim();
    i = end - 1;
    const [, type, name] = expr.match(/^(?:(?:\w+\.)*(\w+)\.)?(\w+)$/) ?? [];
    const found = snippets.filter((s) =>
      s.name === name && (type && type !== "Self" ? s.owner === type : s.file === lit.file && s.owner === lit.owner)
    );
    if (found.length !== 1 || seen.includes(found[0])) {
      problems.push(`can't resolve \\(${expr}): only a """ literal bound with let can be interpolated`);
      continue;
    }
    out += swiftText(found[0], problems, [...seen, found[0]]);
  }
  return out;
}

const only = process.argv.slice(2).map((path) => resolve(path));
const documents = literals.filter((lit) => isOperation(lit.raw) && (only.length === 0 || only.includes(lit.file)));
let unchecked = 0;
for (const path of only) {
  if (documents.some((lit) => lit.file === path)) continue;
  unchecked++;
  console.log(`${relative(root, path)}: ${existsSync(path) ? "no GraphQL document in this file" : "no such file"}`);
}
let failing = 0;
for (const lit of documents) {
  const problems = [];
  const text = swiftText(lit, problems);
  let operation = text.match(/^[ \t]*(?:query|mutation|subscription)[ \t]+(\w+)/m)?.[1] ?? "(unnamed)";
  if (problems.length === 0) {
    try {
      const document = parse(text);
      operation = document.definitions.find((d) => d.kind === "OperationDefinition")?.name?.value ?? operation;
      problems.push(...validate(schema, document).map((error) => error.message));
    } catch (error) {
      problems.push(error.message);
    }
  }
  if (problems.length === 0) continue;
  failing++;
  console.log(`${relative(root, lit.file)}:${lit.line} ${operation}`);
  for (const problem of problems) console.log(`  ${problem}`);
}

console.log(`\n${documents.length} documents: ${documents.length - failing} valid, ${failing} still on the old schema or broken`);
process.exit(failing + unchecked > 0 ? 1 : 0);
