// #79: install-kit.sh reads "Allow GitHub Actions to create and approve pull
// requests" for the target repo, because nothing else can — the workflow's
// GITHUB_TOKEN lacks the admin scope the endpoint needs. These run the real
// installer in --dry-run against an empty repo, with a stub `gh` on PATH
// standing in for the API, so no network or token is involved.

import { afterAll, describe, expect, it } from 'vitest';
import { execFileSync } from 'node:child_process';
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { parseManifest } from '../bin/kit.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const work = mkdtempSync(join(tmpdir(), 'install-kit-test-'));

afterAll(() => rmSync(work, { recursive: true, force: true }));

// `answer` is what the stub prints for the workflow-permissions call; null makes
// it fail the way a 403 or a missing remote does.
function nextSteps(answer) {
  const target = mkdtempSync(join(work, 'repo-'));
  execFileSync('git', ['init', '-q', target]);

  const bin = mkdtempSync(join(work, 'bin-'));
  const stub = join(bin, 'gh');
  writeFileSync(
    stub,
    answer === null
      ? '#!/bin/sh\necho "HTTP 403" >&2\nexit 1\n'
      : `#!/bin/sh\ncase "$*" in *actions/permissions/workflow*) echo ${answer} ;; *) exit 1 ;; esac\n`
  );
  chmodSync(stub, 0o755);

  const out = execFileSync(join(root, 'install-kit.sh'), ['--dry-run', target], {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
    env: { ...process.env, PATH: `${bin}:${process.env.PATH}` }
  });
  return out.slice(out.lastIndexOf('Next:'));
}

describe('install-kit.sh Actions PR setting (#79)', () => {
  it('confirms the setting when it is on', () => {
    const out = nextSteps('true');
    expect(out).toContain('(checked) Actions may create pull requests here');
    expect(out).not.toContain('Workflow permissions');
  });

  it('says the setting is off, and how to fix it, when it is off', () => {
    // The WARNING lines go to stderr; stdout must still carry the fix.
    const out = nextSteps('false');
    expect(out).toContain('Workflow permissions:');
    expect(out).not.toContain('could not read it');
  });

  it('does not claim the setting is off when it cannot be read', () => {
    const out = nextSteps(null);
    expect(out).toContain('could not read it from here');
    expect(out).not.toContain('(checked)');
  });
}, 120_000);

// Date-only kit sync PRs (mjs-ha #160, mj-infra-flux #329): write_manifest used to
// stamp today's date into installed_at on every run, so a re-run on a later day
// changed .agent-kit.json by that one line and kit-sync opened a no-op PR.
describe('install-kit.sh keeps installed_at stable on a no-op re-run', () => {
  const installer = join(root, 'install-kit.sh');
  const git = (dir, ...args) =>
    execFileSync('git', ['-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@t', ...args], {
      encoding: 'utf8'
    });
  const install = (dir) =>
    execFileSync(installer, [dir], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });

  function installedRepo() {
    const target = mkdtempSync(join(work, 'idem-'));
    execFileSync('git', ['init', '-q', target]);
    install(target);
    git(target, 'add', '-A');
    git(target, 'commit', '-qm', 'install');
    const manifest = join(target, '.agent-kit.json');
    writeFileSync(
      manifest,
      readFileSync(manifest, 'utf8').replace(/"installed_at": "[^"]*"/, '"installed_at": "2000-01-01"')
    );
    git(target, 'commit', '-qam', 'older date');
    return target;
  }

  it('leaves .agent-kit.json untouched when nothing else changed', () => {
    const target = installedRepo();
    install(target);
    expect(git(target, 'status', '--porcelain')).toBe('');
    expect(readFileSync(join(target, '.agent-kit.json'), 'utf8')).toContain('"installed_at": "2000-01-01"');
  });

  it('leaves .agent-kit.json untouched when it only restores a drifted kit file', () => {
    const target = installedRepo();
    const drifted = join(target, '.github/workflows/secret-scan.yml');
    writeFileSync(drifted, readFileSync(drifted, 'utf8') + '\n# local edit\n');
    git(target, 'commit', '-qam', 'drift');
    install(target);
    expect(git(target, 'status', '--porcelain').trim()).toBe('M .github/workflows/secret-scan.yml');
    expect(readFileSync(join(target, '.agent-kit.json'), 'utf8')).toContain('"installed_at": "2000-01-01"');
  });

  it('stamps today when the recorded kit version changes', () => {
    const target = installedRepo();
    const manifest = join(target, '.agent-kit.json');
    writeFileSync(manifest, readFileSync(manifest, 'utf8').replace(/"installed": "[^"]*"/, '"installed": "v0.0.1"'));
    git(target, 'commit', '-qam', 'old version');
    install(target);
    const now = new Date();
    const pad = (n) => String(n).padStart(2, '0');
    const stamp = now.getFullYear() + '-' + pad(now.getMonth() + 1) + '-' + pad(now.getDate());
    expect(readFileSync(manifest, 'utf8')).toContain('"installed_at": "' + stamp + '"');
  });
}, 120_000);

// cwillecke's review of #145: the scratch file from mktemp is 0600, and a fresh
// install must still succeed and leave a normally readable manifest.
describe('install-kit.sh fresh install writes a readable manifest', () => {
  it('exits 0 and leaves .agent-kit.json mode 0644', () => {
    const target = mkdtempSync(join(work, 'fresh-'));
    execFileSync('git', ['init', '-q', target]);
    execFileSync(join(root, 'install-kit.sh'), [target], { stdio: ['ignore', 'pipe', 'pipe'] });
    expect(statSync(join(target, '.agent-kit.json')).mode & 0o777).toBe(0o644);
  });
});

describe('install-kit.sh seeds the Dependabot config (#158)', () => {
  const installer = join(root, 'install-kit.sh');
  const file = '.github/dependabot.yml';
  const run = (target, ...args) =>
    execFileSync(installer, [...args, target], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe']
    });
  const newRepo = () => {
    const target = mkdtempSync(join(work, 'dependabot-'));
    execFileSync('git', ['init', '-q', target]);
    return target;
  };

  it('declares one weekly github-actions update and a seed row', () => {
    expect(
      parseManifest(readFileSync(join(root, 'kit-files.tsv'), 'utf8')).filter(
        (row) => row.path === file
      )
    ).toEqual([{ behavior: 'seed', path: file, template: null, group: 'workflows' }]);

    const content = readFileSync(join(root, file), 'utf8')
      .split('\n')
      .filter((line) => line && !line.startsWith('#'))
      .join('\n');
    expect(content).toBe(
      [
        'version: 2',
        'updates:',
        '  - package-ecosystem: github-actions',
        '    directory: "/"',
        '    schedule:',
        '      interval: weekly'
      ].join('\n')
    );
  });

  it('installs the file when absent and keeps local edits on reinstall', () => {
    const target = newRepo();
    run(target, '--dry-run');
    expect(existsSync(join(target, file))).toBe(false);

    run(target);
    expect(readFileSync(join(target, file), 'utf8')).toBe(readFileSync(join(root, file), 'utf8'));

    const edited = 'version: 2\nupdates:\n  - package-ecosystem: npm\n    directory: "/"\n';
    writeFileSync(join(target, file), edited);
    run(target);
    expect(readFileSync(join(target, file), 'utf8')).toBe(edited);
  });

  it.each(['.github/dependabot.yml', '.github/dependabot.yaml'])(
    'preserves an existing consumer config at %s',
    (existing) => {
      const target = newRepo();
      const own = '# consumer-owned\nversion: 2\nupdates:\n  - package-ecosystem: docker\n';
      mkdirSync(join(target, '.github'));
      writeFileSync(join(target, existing), own);
      run(target);
      expect(readFileSync(join(target, existing), 'utf8')).toBe(own);
      expect(
        readdirSync(join(target, '.github')).filter((name) => name.startsWith('dependabot'))
      ).toEqual([basename(existing)]);
    }
  );
}, 120_000);

describe('install-kit.sh keeps newer GitHub Action versions (#169)', () => {
  const installer = join(root, 'install-kit.sh');
  const run = (target, ...args) =>
    execFileSync(installer, [...args, target], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe']
    });
  const setup = () => {
    const target = mkdtempSync(join(work, 'actions-'));
    execFileSync('git', ['init', '-q', target]);
    run(target);
    return {
      target,
      sync: join(target, '.github/workflows/kit-sync.yml'),
      secret: join(target, '.github/workflows/secret-scan.yml')
    };
  };
  const read = (file) => readFileSync(file, 'utf8');

  it('installs actions/checkout@v7 and upgrades older actions', () => {
    const { target, sync, secret } = setup();
    expect(read(sync)).toBe(read(join(root, 'templates/kit-sync.yml.tmpl')));
    expect(read(sync).split('uses: actions/checkout@v7')).toHaveLength(3);
    writeFileSync(sync, read(sync).replaceAll('actions/checkout@v7', 'actions/checkout@v4'));
    writeFileSync(secret, read(secret).replace('actions/cache@v6', 'actions/cache@v4'));
    run(target);
    expect(read(sync)).toBe(read(join(root, 'templates/kit-sync.yml.tmpl')));
    expect(read(secret)).toBe(read(join(root, '.github/workflows/secret-scan.yml')));
  });

  it('keeps higher major versions while applying other kit changes', () => {
    const { target, sync, secret } = setup();
    const newerSync = read(sync).replaceAll('actions/checkout@v7', 'actions/checkout@v8');
    const newerSecret = read(secret)
      .replace('actions/checkout@v7', 'actions/checkout@v10.1.0')
      .replace('actions/cache@v6', 'actions/cache@v7');
    writeFileSync(sync, newerSync);
    writeFileSync(secret, newerSecret);

    const dry = run(target, '--dry-run');
    expect(dry).toContain('unchanged: .github/workflows/kit-sync.yml');
    expect(dry).toContain('unchanged: .github/workflows/secret-scan.yml');
    expect(read(sync)).toBe(newerSync);

    writeFileSync(sync, newerSync + '# local edit\n');
    writeFileSync(secret, newerSecret + '# local edit\n');
    run(target);
    expect(read(sync)).toBe(newerSync);
    expect(read(secret)).toBe(newerSecret);
    expect(run(target)).toContain('unchanged: .github/workflows/kit-sync.yml');
  });

  it('ignores commented actions and reads quoted action versions', () => {
    const { target, sync } = setup();
    const original = read(join(root, 'templates/kit-sync.yml.tmpl'));
    writeFileSync(sync, '# - uses: actions/checkout@v9\n' + original);
    run(target);
    expect(read(sync)).toBe(original);

    writeFileSync(sync, original.replace('actions/checkout@v7', '"actions/checkout@v8" # newer'));
    run(target);
    expect(read(sync)).toBe(original.replaceAll('actions/checkout@v7', 'actions/checkout@v8'));
  });
}, 120_000);
