// Selects the check workflows that utility/kit-sync.sh starts for a sync PR.
// Runs from the kit checkout, alongside the installer.
import { execFileSync } from 'node:child_process';
import path from 'node:path';

function strip(line) {
  let quote = '';
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (quote) {
      if (c === quote) quote = '';
    } else if ((c === "'" || c === '"') && (i === 0 || /[\s[\]{},:>=-]/.test(line[i - 1]))) {
      quote = c;
    } else if (c === '#' && (i === 0 || /\s/.test(line[i - 1]))) {
      return line.slice(0, i);
    }
  }
  return line;
}
const scalar = (v) => {
  v = v.trim();
  if (v.length >= 2 && ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")))) return v.slice(1, -1);
  return v;
};
const indent = (l) => l.match(/^ */)[0].length;
const pair = (l) => {
  const text = l.trim();
  const quoted = /^(['"])(.+?)\1\s*:(?:\s+(.*)|$)/.exec(text);
  if (quoted) return { key: quoted[2], value: scalar(quoted[3] ?? '') };
  const m = /:(?:\s|$)/.exec(text);
  if (!m || m.index === 0) return null;
  return { key: scalar(text.slice(0, m.index)), value: scalar(text.slice(m.index + 1)) };
};

function parse(text) {
  const lines = text.split(/\r?\n/).map(strip).filter((l) => l.trim() && l.trim() !== '---');
  const triggers = new Set();
  const checks = [];
  for (let i = 0; i < lines.length; i++) {
    if (indent(lines[i]) !== 0) continue;
    const top = pair(lines[i]);
    if (!top || (top.key !== 'on' && top.key !== 'jobs')) continue;
    const body = [];
    while (i + 1 < lines.length && (indent(lines[i + 1]) > 0 || lines[i + 1].startsWith('- '))) body.push(lines[++i]);
    const level = body.length ? indent(body[0]) : 0;
    if (top.key === 'on') {
      if (top.value) top.value.replace(/^\[|\]$/g, '').split(',').forEach((t) => triggers.add(scalar(t)));
      for (const l of body) {
        if (indent(l) !== level) continue;
        if (l.trim().startsWith('- ')) triggers.add(scalar(l.trim().slice(2)));
        else {
          const p = pair(l);
          if (p) triggers.add(p.key);
        }
      }
    } else {
      let job = null;
      let child = null;
      const finish = () => { if (job) checks.push(job); };
      for (const l of body) {
        const n = indent(l);
        const p = pair(l);
        if (!p) continue;
        if (n === level) {
          finish();
          job = { id: p.key, name: p.key };
          child = null;
        } else if (job && n > level) {
          if (child === null) child = n;
          if (n === child && p.key === 'name' && p.value && !l.trim().startsWith('- ')) job.name = p.value;
        }
      }
      finish();
    }
  }
  return { triggers, checks };
}

function matches(job, context) {
  if (job.name === context) return true;
  if (context.startsWith(job.name + ' / ') || (context.startsWith(job.name + ' (') && context.endsWith(')'))) return true;
  if (!job.name.includes('\u0024{{')) return false;
  const escape = (s) => s.replace(/[.*+?^(){}|[\]\\]/g, '\\$&');
  const pattern = job.name.split(/\u0024\{\{.*?\}\}/).map(escape).join('.*');
  return new RegExp('^' + pattern + '$').test(context);
}

// Read the pushed commit: the installer may have changed workflow files locally,
// but GITHUB_TOKEN cannot push those changes.
const git = (...args) => execFileSync('git', args, { encoding: 'utf8', maxBuffer: 10 * 1024 * 1024 });
const files = git('ls-tree', '--name-only', 'HEAD', '--', '.github/workflows/').split('\n')
  .filter((f) => /^\.github\/workflows\/[^/]+\.ya?ml$/.test(f));
const workflows = files.map((f) => ({ file: path.basename(f), ...parse(git('show', 'HEAD:' + f)) }))
  .filter((w) => w.file !== 'kit-sync.yml');

const selected = new Set();
for (const w of workflows) {
  if (w.triggers.has('workflow_dispatch') && w.triggers.has('pull_request')) selected.add(w.file);
}

const rules = JSON.parse(process.env.KIT_RULES || '[]');
const classic = JSON.parse(process.env.KIT_CLASSIC || '[]').map((context) => ({ context }));
const required = [...rules, ...classic].filter((c, i, all) =>
  all.findIndex((o) => o.context === c.context && (o.integration_id || null) === (c.integration_id || null)) === i);
const missing = [];
for (const check of required) {
  const context = check.context;
  if (check.integration_id && check.integration_id !== 15368) continue;
  let found = workflows.filter((w) => w.checks.some((j) => j.name === context));
  if (!found.length) found = workflows.filter((w) => w.checks.some((j) => matches(j, context)));
  const runnable = found.filter((w) => w.triggers.has('workflow_dispatch'));
  runnable.forEach((w) => selected.add(w.file));
  if (!runnable.length) {
    if (found.length) {
      const f = found[0].file;
      missing.push('- \u0060' + context + '\u0060: add \u0060workflow_dispatch:\u0060 under \u0060on:\u0060 in [' + f + '](' +
        (process.env.GITHUB_SERVER_URL || 'https://github.com') + '/' + process.env.GITHUB_REPOSITORY + '/edit/' +
        process.env.GITHUB_REF_NAME + '/.github/workflows/' + f + ')');
    } else {
      missing.push('- \u0060' + context + '\u0060: no workflow in this branch reports a check with this name');
    }
  }
}

if (process.env.KIT_RULES_OK !== '1') {
  for (const w of workflows) {
    if (['secret-scan.yml', 'markdown-lint.yml'].includes(w.file) && w.triggers.has('workflow_dispatch')) selected.add(w.file);
  }
}

process.stdout.write(JSON.stringify({ dispatchable: [...selected], missing }));