// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Checks every line of the recorded walks, and of the JSON lines files given as arguments, against
// schema/walk.schema.json, and the expected lines of talkover diff in tests/diff/ against schema/diff.schema.json,
// with no keys a schema does not list. Exit 1 when a line does not fit, or a control fails.
import { glob, readdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import Ajv2020 from 'ajv/dist/2020.js';

const root = fileURLToPath(new URL('../../', import.meta.url));
const ajv = new Ajv2020({ allErrors: true });
const diffs = (await readdir(`${root}tests/diff`)).filter((file) => file.endsWith('.jsonl')).map((file) => `tests/diff/${file}`);
const walks = await Array.fromAsync(glob(['examples/*/lines.jsonl', 'examples/web/*.jsonl'], { cwd: root }));
const checks = [
  {
    name: 'walk',
    types: ['start', 'step', 'stay', 'end'],
    control: 'step',
    files: [...walks, 'docs/src/data/settings-walk.jsonl']
      .map((file) => root + file)
      .concat(process.argv.slice(2)),
  },
  { name: 'diff', types: ['added', 'removed', 'changed', 'same', 'different'], control: 'changed', files: diffs.map((file) => root + file) },
];

let failed = false;
const told = [];
for (const { name, types, control, files } of checks) {
  const published = JSON.parse(await readFile(`${root}schema/${name}.schema.json`, 'utf8'));
  const strict = structuredClone(published);
  // The published schema allows new keys; TalkOver's own lines may hold only the listed ones.
  for (const def of Object.values(strict.$defs)) if (def.properties) def.additionalProperties = false;
  ajv.addSchema(strict, name).addSchema(published, `${name}-published`);
  const validate = ajv.getSchema(name);
  const lenient = ajv.getSchema(`${name}-published`);
  // The errors of the line's own type, not those of every other type in the schema's oneOf.
  const errors = (line) => {
    const own = types.includes(line.type) && ajv.getSchema(`${name}#/$defs/${line.type}`);
    return own && !own(line) ? own.errors : validate.errors;
  };

  let count = 0;
  let first;
  for (const file of files) {
    for (const [index, text] of (await readFile(file, 'utf8')).trimEnd().split('\n').entries()) {
      count += 1;
      let line;
      try {
        line = JSON.parse(text);
      } catch (error) {
        failed = true;
        console.error(`${file}:${index + 1}: not JSON: ${error.message}`);
        continue;
      }
      first ??= line.type === control ? line : undefined;
      if (!validate(line)) {
        failed = true;
        console.error(`${file}:${index + 1}: ${ajv.errorsText(errors(line))}`);
      }
    }
  }

  if (!first) {
    failed = true;
    console.error(`The control failed: no ${control} line to plant.`);
    continue;
  }
  const { schemaVersion, ...planted } = first;
  if (validate(planted) || lenient(planted)) {
    failed = true;
    console.error(`The control failed: a ${control} line without schemaVersion fits schema/${name}.schema.json.`);
  }
  const extra = { ...first, newField: true };
  if (!lenient(extra) || validate(extra)) {
    failed = true;
    console.error(`The control failed: a ${control} line with an extra key must fit the published schema/${name}.schema.json and not the strict one.`);
  }
  told.push(`${count} lines in ${files.length} files fit schema/${name}.schema.json.`);
}

console.log(
  failed
    ? 'Some lines do not fit their schema.'
    : `${told.join(' ')} In each, the planted line without schemaVersion does not, as it should, and a line with an extra key fits the published schema and not the strict one, as it should.`,
);
process.exit(failed ? 1 : 0);
