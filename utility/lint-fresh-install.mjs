#!/usr/bin/env node
// lint-fresh-install.mjs — run install-kit.sh into an empty repo and check the result.
//
// utility/lint-templates.mjs lints each template rendered on its own. This lints
// the thing a consumer actually receives: a full install, in file layout, with
// every seeded workflow and issue template present and .gitignore already
// applied. All three failures in issue #49 only appeared at that level —
// on a repo's FIRST use, which is exactly when nobody is watching the build.
//
// Checks:
//   1. every markdown file the install produced passes the kit's own rules
//   2. `private/` is ignored BEFORE private/project_log.md is created, so a
//      stray `git add -A` cannot track the personal journal
//   3. the install is idempotent — a second run changes nothing
//
// Usage: node utility/lint-fresh-install.mjs

import { appendFileSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const repo = mkdtempSync(join(tmpdir(), 'kit-fresh-'));

const failures = [];

// What earlier kits generated as TODO.md (#141): a resume block, the bands between
// the KIT markers, and the kit's own comment below KIT:END.
const KIT_TODO = [
  '# TODO',
  '',
  '<!-- RESUME:START -->',
  '## ▶ Resume here',
  '',
  '- Next steps: none',
  '<!-- RESUME:END -->',
  '',
  '<!-- KIT:START v0.0.0 — managed by mjs-project-template; add your own sections below KIT:END -->',
  '',
  '## 🔴 P0 — Security & Critical',
  '',
  '*None.*',
  '',
  '<!-- KIT:END -->',
  '',
  '<!-- Everything below this marker is yours. /pstatus regenerates the bands above and',
  '     never touches anything down here. -->',
  ''
].join('\n');

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: repo,
    encoding: 'utf8',
    ...options
  });
  if (result.error) throw result.error;
  return result;
}

// js/file-system-race (#69): testing a path with existsSync and then writing it
// later is a check-then-use pair, and CodeQL flags the write even when — as here
// — the path is inside a temp repo this harness alone creates and deletes. Read
// the file instead: the read IS the evidence it was seeded, so there is no
// window between the two operations to reason about.
function readOrNull(path) {
  try {
    return readFileSync(path, 'utf8');
  } catch {
    return null;
  }
}

function check(label, ok, detail) {
  if (ok) {
    console.log(`  ok   ${label}`);
    return;
  }
  console.error(`  FAIL ${label}`);
  if (detail) console.error(detail.replace(/^/gm, '       '));
  failures.push(label);
}

try {
  run('git', ['init', '-q']);
  console.log(`fresh install into ${repo}`);

  const install = run(join(root, 'install-kit.sh'), [repo]);
  check('install-kit.sh exits 0', install.status === 0, install.stderr);

  // A warning on a CLEAN install means the kit is shipping its own collision —
  // there is no repo content here for it to collide with.
  check(
    'install emits no warnings on an empty repo',
    !/WARNING/.test(install.stderr),
    install.stderr
  );

  // The kit's own binary by path: the temp repo has no node_modules, so `npx`
  // there resolves nothing and fails in a way that reads as a lint failure.
  const lint = run(join(root, 'node_modules', '.bin', 'markdownlint-cli2'), []);
  check('every installed markdown file lints clean', lint.status === 0, lint.stdout + lint.stderr);

  check('private/project_log.md was created', existsSync(join(repo, 'private/project_log.md')));

  // `.gitignore` has no effect on an already-tracked file, so the ordering
  // between "ignore private/" and "create private/project_log.md" decides
  // whether a personal journal starts pushing itself to the remote.
  const ignored = run('git', ['check-ignore', '-q', 'private/project_log.md']);
  check('private/project_log.md is ignored by the .gitignore the same run wrote', ignored.status === 0);

  run('git', ['add', '-A']);
  const staged = run('git', ['diff', '--cached', '--name-only']).stdout;
  check(
    'a git add -A does not stage the private journal',
    !staged.split('\n').includes('private/project_log.md'),
    staged
  );

  // Commit first, so the second run's effect is visible as a diff rather than
  // hidden among the untracked files of a repo that has never committed.
  run('git', ['-c', 'user.email=kit@example.invalid', '-c', 'user.name=kit', 'commit', '-qm', 'fresh install']);

  const second = run(join(root, 'install-kit.sh'), [repo]);
  check('a second install exits 0', second.status === 0, second.stderr);

  const dirty = run('git', ['status', '--porcelain']).stdout.trim();
  check('the second install changes nothing', dirty === '', dirty);

  // Issue #50: the managed block owns one heading string in every repo that
  // installs the kit. When a repo's own content below KIT:END uses that same
  // string, markdownlint MD024 fails — and it used to fail silently, after the
  // sync had already landed. The installer must say so at sync time.
  const agents = join(repo, 'AGENTS.md');
  const managedHeading = readFileSync(join(root, 'templates/agents-boilerplate.md'), 'utf8')
    .split('\n')
    .find((line) => line.startsWith('## '));

  appendFileSync(agents, `\n${managedHeading}\n\nRepo content that collides.\n`);
  const colliding = run(join(root, 'install-kit.sh'), [repo]);

  check(
    'a heading collision below KIT:END is warned about at sync time',
    /WARNING/.test(colliding.stderr) && colliding.stderr.includes(managedHeading),
    colliding.stderr
  );

  // The warning has to fire BEFORE anything is written, or it only tells you
  // about a file you have already changed. It compares the incoming boilerplate
  // against the target, so --dry-run sees exactly what a real run would.
  const dry = run(join(root, 'install-kit.sh'), ['--dry-run', repo]);

  check(
    'the collision warning fires in --dry-run too',
    /WARNING/.test(dry.stderr) && dry.stderr.includes(managedHeading),
    dry.stderr
  );
  // #54: the repo must be able to sync itself, so the workflow that does it has
  // to arrive — and it has to be valid YAML, which nothing else here checks.
  const syncWorkflow = join(repo, '.github/workflows/kit-sync.yml');
  check(
    'the self-sync workflow is seeded',
    readOrNull(syncWorkflow) !== null,
    'kit-sync.yml was not installed'
  );
  check(
    'the Dependabot config is seeded',
    readOrNull(join(repo, '.github/dependabot.yml')) ===
      readFileSync(join(root, '.github/dependabot.yml'), 'utf8'),
    '.github/dependabot.yml was not installed from the kit'
  );
  // #96: the secret gate. The workflow reads .gitleaks.toml, so both must land.
  check(
    'the secret gate is installed (secret-scan.yml + .gitleaks.toml + .gitguardian.yaml)',
    existsSync(join(repo, '.github/workflows/secret-scan.yml')) &&
      existsSync(join(repo, '.gitleaks.toml')) &&
      existsSync(join(repo, '.gitguardian.yaml')),
    'secret-scan.yml or .gitleaks.toml was not installed'
  );
  // The whole point of the split: logic lives in a file the sync can deliver.
  check(
    'the sync body ships as an ordinary kit file',
    existsSync(join(repo, 'utility/kit-sync.sh')),
    'utility/kit-sync.sh was not installed'
  );
  check(
    'kit-sync.yml stays thin, so it rarely needs a manual round',
    readFileSync(syncWorkflow, 'utf8').split('\n').length < 90,
    `kit-sync.yml is ${readFileSync(syncWorkflow, 'utf8').split('\n').length} lines`
  );

  check(
    'kit-sync.yml has no cron — it must not fire while nobody is looking',
    !/^[ \t]*schedule:/m.test(readFileSync(syncWorkflow, 'utf8')),
    'a schedule reappeared in the template'
  );
  // #61: the kit checkout lives inside the work tree, so a blank `git add -A`
  // stages it as an embedded git repository and every sync commit carries a
  // gitlink to the kit.
  check(
    ".gitignore excludes the workflow's own kit checkout",
    readFileSync(join(repo, '.gitignore'), 'utf8').includes('.kit-sync/'),
    readFileSync(join(repo, '.gitignore'), 'utf8')
  );
  // Naming an already-ignored path in a pathspec makes `git add` exit non-zero,
  // which under `bash -e` kills the step. .gitignore alone is the exclusion.
  check(
    'kit-sync.yml does not also exclude the kit checkout by pathspec',
    !/':!\.kit-sync'/.test(readFileSync(join(repo, 'utility/kit-sync.sh'), 'utf8')),
    'the pathspec that conflicts with .gitignore is back'
  );
  // A repo that has not ticked "Allow GitHub Actions to create and approve pull
  // requests" would otherwise go red on every push, for a reason that means
  // neither "checked" nor "could not run".
  check(
    'kit-sync.yml degrades rather than failing when it may not open a PR',
    /not permitted to create or approve pull requests/.test(readFileSync(join(repo, 'utility/kit-sync.sh'), 'utf8')),
    'the permission failure is no longer handled'
  );

  // #92: the sync dispatches the PR's check workflows, which needs actions: write
  // and a check workflow that accepts workflow_dispatch.
  check(
    'kit-sync.yml may dispatch the PR checks (actions: write)',
    /^[ \t]*actions:[ \t]*write[ \t]*$/m.test(readFileSync(syncWorkflow, 'utf8')),
    'actions: write is missing from kit-sync.yml'
  );
  check(
    'the seeded markdown-lint.yml accepts workflow_dispatch',
    /^[ \t]*workflow_dispatch:/m.test(readFileSync(join(repo, '.github/workflows/markdown-lint.yml'), 'utf8')),
    'markdown-lint.yml has no workflow_dispatch trigger'
  );

  check(
    'kit-sync.yml asks for no secret beyond GITHUB_TOKEN',
    !/secrets\.(?!GITHUB_TOKEN)/.test(readFileSync(syncWorkflow, 'utf8')),
    'the workflow now requires a PAT'
  );

  // Four consumers carried a .markdownlintignore whose entries markdownlint-cli2
  // silently stopped honouring when v1.4.0 moved to it — 25 exemptions dropped
  // without a word, surfacing later as generated output failing prose rules.
  writeFileSync(join(repo, '.markdownlintignore'), '# a comment\ndocs/api/generated/**\n');
  const unhonoured = run(join(root, 'install-kit.sh'), ['--dry-run', repo]);
  check(
    'an unhonoured .markdownlintignore is reported',
    /which markdownlint-cli2 does not read/.test(unhonoured.stderr),
    unhonoured.stderr
  );
  rmSync(join(repo, '.markdownlintignore'), { force: true });

  // Keeping .markdownlint.jsonc alive hinges on whether the v1 binary can run
  // here, which means whether markdownlint-cli is installed. Grepping for the
  // word was tried twice and was wrong both times — it matched a workflow step
  // named `markdownlint` and a comment about "the markdownlint step".
  writeFileSync(join(repo, 'package.json'), '{ "devDependencies": { "markdownlint-cli": "^0.49.1" } }\n');
  writeFileSync(join(repo, '.markdownlint.jsonc'), '{}\n');
  run(join(root, 'install-kit.sh'), [repo]);
  check(
    'the legacy config survives where a v1 caller remains',
    existsSync(join(repo, '.markdownlint.jsonc')),
    'it was retired out from under the v1 binary'
  );

  writeFileSync(join(repo, 'package.json'), '{ "devDependencies": { "markdownlint-cli2": "^0.18.1" } }\n');
  run(join(root, 'install-kit.sh'), [repo]);
  check(
    'the legacy config is retired once nothing reads it',
    !existsSync(join(repo, '.markdownlint.jsonc')),
    'it outlived its last caller'
  );
  rmSync(join(repo, 'package.json'), { force: true });
  // #67: a declared-but-unused markdownlint-cli, with no .markdownlint.jsonc on
  // disk, made the installer announce it was keeping a file that was not there —
  // and tell the operator to migrate callers that did not exist. Seen in
  // jwilleke/mjs-network and jwilleke/geohazardwatch. The two checks above both
  // write the file first, so neither covers this.
  writeFileSync(join(repo, 'package.json'), '{ "devDependencies": { "markdownlint-cli": "^0.49.1" } }\n');
  const noLegacy = run(join(root, 'install-kit.sh'), [repo]);
  check(
    'no legacy-config NOTE when there is no legacy config to keep',
    !/keeping \.markdownlint\.jsonc/.test(noLegacy.stderr),
    noLegacy.stderr
  );
  rmSync(join(repo, 'package.json'), { force: true });

  // #61: as create-if-absent, a bug in this workflow was permanent downstream —
  // the kit that wrote it could never replace it.
  writeFileSync(syncWorkflow, '# a stale copy with the bug in it\n');
  run(join(root, 'install-kit.sh'), [repo]);
  check(
    'a stale kit-sync.yml is replaced, not preserved',
    !readFileSync(syncWorkflow, 'utf8').startsWith('# a stale copy'),
    readFileSync(syncWorkflow, 'utf8').slice(0, 60)
  );

  // GITHUB_TOKEN may not push a workflow file, so the self-sync must not try:
  // the push is rejected outright and takes the whole sync with it. v1.10.0
  // promoted kit-sync.yml to overwrite-template and hit exactly that.
  check(
    'kit-sync.yml excludes .github/workflows from its own commit',
    /git add -A -- ':!\.github\/workflows'/.test(readFileSync(join(repo, 'utility/kit-sync.sh'), 'utf8')),
    'the self-sync would try to push a workflow file'
  );

  // #53: the manifest is the record of what landed. A stamp says what a file
  // claims to be; a hash says what it is.
  const manifest = JSON.parse(readFileSync(join(repo, '.agent-kit.json'), 'utf8'));
  check('a manifest is written', manifest.schema === 1 && Boolean(manifest.installed));
  check(
    'the manifest records a tag, not a git describe ref',
    /^v\d+\.\d+\.\d+$/.test(manifest.installed),
    manifest.installed
  );
  check('the manifest hashes every managed file it installed', Object.keys(manifest.files).length > 5);

  const target = Object.keys(manifest.files)[0];
  appendFileSync(join(repo, target), '\nlocal edit\n');
  const tampered = run(process.execPath, [join(root, 'bin/kit.mjs'), 'check', repo, '--kit', root]);
  check('a locally edited managed file is reported', /modified: /.test(tampered.stdout), tampered.stdout);
  run('git', ['checkout', '--', target]);

  // #58: a licence is text the repo holds, not text it wrote. Renumbering a GPL
  // copy's sections to satisfy MD029 edits a legal instrument.
  writeFileSync(join(repo, 'LICENSE.md'), '# License\n\n14. a\n15. b\n\nSee `show w\' for details.\n');
  const withLicence = run(join(root, 'node_modules', '.bin', 'markdownlint-cli2'), []);
  check('a LICENSE.md is not linted', withLicence.status === 0, withLicence.stdout + withLicence.stderr);

  // #56: a repo that already owns a command name keeps it. The kit yields and
  // installs alongside — clobbering someone's release tooling to deliver a
  // command they did not ask for is the worst outcome available here.
  const own = join(repo, '.claude/commands/semver.md');
  writeFileSync(own, '# Semver\n\nThis repo has its own release command.\n');
  const yielding = run(join(root, 'install-kit.sh'), [repo]);

  check(
    'a repo-owned command name is not clobbered',
    readFileSync(own, 'utf8').includes('This repo has its own release command'),
    yielding.stderr
  );
  check(
    "the kit's copy is installed alongside as -kit",
    existsSync(join(repo, '.claude/commands/semver-kit.md')),
    yielding.stdout
  );
  check(
    'the collision is announced, not silent',
    /NOTE:.*semver\.md/.test(yielding.stderr),
    yielding.stderr
  );

  // Once suffixed, always suffixed: reverting to the plain name on a later sync
  // would clobber the very file this behaviour exists to protect.
  const again = run(join(root, 'install-kit.sh'), [repo]);
  check(
    'a later sync keeps yielding rather than reclaiming the name',
    readFileSync(own, 'utf8').includes('This repo has its own release command'),
    again.stdout
  );

  // #141: the kit no longer ships TODO.md — the boards are the backlog view. A
  // sync deletes a TODO.md that holds only what the kit generated, and keeps one
  // with the repo's own content below KIT:END, saying so, because that content
  // was never the kit's to delete.
  const todo = join(repo, 'TODO.md');
  check('a fresh install creates no TODO.md', readOrNull(todo) === null);

  writeFileSync(todo, KIT_TODO);
  const todoDry = run(join(root, 'install-kit.sh'), ['--dry-run', repo]);
  check(
    '--dry-run reports the TODO.md retirement and leaves the file',
    readOrNull(todo) !== null && /\[dry-run\] remove retired: TODO\.md/.test(todoDry.stdout),
    todoDry.stdout
  );
  run(join(root, 'install-kit.sh'), [repo]);
  check('a kit-generated TODO.md is deleted', readOrNull(todo) === null);

  writeFileSync(todo, `${KIT_TODO}\n## Our links\n\n- REPO-OWNS-THIS\n`);
  const ownTodo = run(join(root, 'install-kit.sh'), [repo]);
  check(
    'a TODO.md with repo content below KIT:END is kept, with a warning',
    (readOrNull(todo) ?? '').includes('REPO-OWNS-THIS') &&
      /WARNING: keeping TODO\.md/.test(ownTodo.stderr),
    ownTodo.stderr
  );

  writeFileSync(todo, '# Our own list\n\n- something we wrote by hand\n');
  const handTodo = run(join(root, 'install-kit.sh'), [repo]);
  check(
    'a TODO.md the kit did not generate is kept, with a warning',
    readOrNull(todo) !== null && /WARNING: keeping TODO\.md/.test(handTodo.stderr),
    handTodo.stderr
  );

  // --retire removes a kit-generated one as well; it is checked with the rest below.
  writeFileSync(todo, KIT_TODO);

  // --retire (#66). The flag deletes a file in a repo the operator is not working
  // in, so it is checked here rather than left to a manual run: what it removes,
  // what it must not touch, and that it refuses the kit source repo — where
  // kit-sync.yml is a product, not a subscription.
  appendFileSync(join(repo, 'AGENTS.md'), '\n## Repo notes\n\nRETIRE-KEEPS-THIS\n');

  const workflow = join(repo, '.github/workflows/kit-sync.yml');
  check('the install seeded kit-sync.yml, so there is something to retire', existsSync(workflow));

  const retireDry = run(join(root, 'install-kit.sh'), ['--retire', '--dry-run', repo]);
  check(
    '--retire --dry-run leaves the workflow in place',
    retireDry.status === 0 && existsSync(workflow),
    retireDry.stdout
  );

  const retire = run(join(root, 'install-kit.sh'), ['--retire', repo]);
  check('--retire exits 0', retire.status === 0, retire.stderr);
  check('--retire removes kit-sync.yml', !existsSync(workflow), retire.stdout);
  // The rest of #66: what the kit owns goes, what the repo owns stays.
  check(
    '--retire removes the kit-owned canonical files',
    !existsSync(join(repo, '.claude/commands/pstatus.md')) &&
      !existsSync(join(repo, '.markdownlint-cli2.jsonc')) &&
      !existsSync(join(repo, 'utility/kit-sync.sh')),
    retire.stdout
  );
  check(
    '--retire removes .agent-kit.json, so discovery does not re-propose the repo',
    !existsSync(join(repo, '.agent-kit.json')),
    retire.stdout
  );
  check('--retire removes a kit-generated TODO.md (#141)', !existsSync(todo), retire.stdout);
  check(
    "--retire keeps create-if-absent files, which are the repo's own once written",
    existsSync(join(repo, 'CLAUDE.md')) &&
      existsSync(join(repo, 'private/project_log.md')),
    retire.stdout
  );
  check(
    '--retire keeps seed files',
    existsSync(join(repo, '.github/ISSUE_TEMPLATE/bug_report.md')) &&
      existsSync(join(repo, '.github/workflows/markdown-lint.yml')) &&
      existsSync(join(repo, '.vscode/extensions.json')) &&
      existsSync(join(repo, '.github/dependabot.yml')),
    retire.stdout
  );

  // overwrite-or-suffix: the earlier collision check left this repo owning
  // semver.md, so the kit's copy is semver-kit.md. Removing the plain name here
  // would clobber the file that behaviour exists to protect.
  check(
    "--retire removes the kit's -kit copy and leaves the repo's own command",
    !existsSync(join(repo, '.claude/commands/semver-kit.md')) &&
      (readOrNull(join(repo, '.claude/commands/semver.md')) ?? '').includes(
        'This repo has its own release command'
      ),
    retire.stdout
  );

  const agentsAfter = readOrNull(join(repo, 'AGENTS.md')) ?? '';
  check(
    '--retire strips the AGENTS.md managed block',
    !agentsAfter.includes('KIT:START') && !agentsAfter.includes('KIT:END'),
    agentsAfter
  );
  check(
    '--retire preserves the repo content below KIT:END',
    agentsAfter.includes('RETIRE-KEEPS-THIS'),
    agentsAfter
  );
  check(
    '--retire leaves no doubled blank line at the seam',
    !/\n\n\n/.test(agentsAfter),
    agentsAfter
  );

  check(
    '--retire strips the kit_version stamp, which the kit maintained every sync',
    !/^kit_version:/m.test(agentsAfter),
    agentsAfter
  );
  check(
    '--retire leaves the rest of the frontmatter intact',
    /^project_state:/m.test(agentsAfter) && /^agent_autonomy_level:/m.test(agentsAfter),
    agentsAfter
  );

  const retireAgain = run(join(root, 'install-kit.sh'), ['--retire', repo]);
  check(
    '--retire is idempotent — a repo already retired is not an error',
    retireAgain.status === 0,
    retireAgain.stderr
  );

  const retireSelf = run(join(root, 'install-kit.sh'), ['--retire', root]);
  // The source repo has no kit-sync.yml of its own — it ships kit-sync.yml.tmpl —
  // so the guard is what is being checked here, not a surviving file.
  check(
    '--retire refuses the kit source repo',
    retireSelf.status === 2 && /refuses to run against the kit source repo/.test(retireSelf.stderr),
    retireSelf.stderr
  );

} finally {
  rmSync(repo, { recursive: true, force: true });
}

if (failures.length) {
  console.error(`\na fresh install is not clean: ${failures.length} check(s) failed`);
  console.error('fix the kit, not this script — a consumer hits this on their first commit');
  process.exit(1);
}

console.log('\nfresh install is clean (lint, gitignore ordering, idempotence)');
