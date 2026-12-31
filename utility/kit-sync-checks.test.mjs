import { afterAll, describe, expect, it } from 'vitest';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const work = mkdtempSync(join(tmpdir(), 'kit-sync-checks-'));
afterAll(() => rmSync(work, { recursive: true, force: true }));

function repo(files, required = [], rulesOk = true) {
  const dir = mkdtempSync(join(work, 'repo-'));
  mkdirSync(join(dir, '.github/workflows'), { recursive: true });
  for (const [name, content] of Object.entries(files)) {
    writeFileSync(join(dir, '.github/workflows', name), content);
  }
  const git = (...args) => execFileSync('git', ['-C', dir, ...args], { stdio: 'pipe' });
  git('init', '-q');
  git('add', '-A');
  git('-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'workflows');
  const plan = (overwrite) => {
    for (const [name, content] of Object.entries(overwrite ?? {})) {
      writeFileSync(join(dir, '.github/workflows', name), content);
    }
    return JSON.parse(execFileSync(process.execPath, [join(root, 'utility/kit-sync-checks.mjs')], {
      cwd: dir,
      encoding: 'utf8',
      env: {
        ...process.env,
        KIT_RULES: JSON.stringify(required),
        KIT_CLASSIC: '[]',
        KIT_RULES_OK: rulesOk ? '1' : '0',
        GITHUB_SERVER_URL: 'https://github.com',
        GITHUB_REPOSITORY: 'owner/repo',
        GITHUB_REF_NAME: 'main'
      }
    }));
  };
  return plan;
}

const workflow = (on, job = 'check', name = '') =>
  'name: Test\non:\n' + on + 'jobs:\n  ' + job + ':\n' +
  (name ? '    name: ' + name + '\n' : '') +
  '    runs-on: ubuntu-latest\n    steps:\n      - name: workflow_dispatch\n        run: echo pull_request\n';

describe('kit sync check selection', () => {
  it('starts check workflows and required checks without starting deployments', () => {
    const plan = repo({
      'secret-scan.yml': workflow('  pull_request:\n  workflow_dispatch:\n', 'secret-scan'),
      'custom.yml': workflow('  workflow_dispatch:\n', 'custom', 'Custom check'),
      'matrix.yml': workflow('  pull_request:\n  workflow_dispatch:\n', 'test'),
      'deploy.yml': 'on:\n  workflow_dispatch:\njobs:\n  deploy:\n    steps:\n      - name: pull_request\n',
      'kit-sync.yml': workflow('  pull_request:\n  workflow_dispatch:\n')
    }, ['secret-scan', 'Custom check', 'test (20.x)'].map((context) => ({ context, integration_id: 15368 })));
    expect(plan().dispatchable.sort()).toEqual(['custom.yml', 'matrix.yml', 'secret-scan.yml']);
    expect(plan().missing).toEqual([]);
  });

  it('reports a required check whose pushed workflow cannot be dispatched', () => {
    const old = workflow('  pull_request:\n', 'markdown-lint');
    const plan = repo({ 'markdown-lint.yml': old }, [
      { context: 'markdown-lint', integration_id: 15368 },
      { context: 'External check', integration_id: 1 }
    ]);
    const result = plan({ 'markdown-lint.yml': workflow('  pull_request:\n  workflow_dispatch:\n', 'markdown-lint') });
    expect(result.dispatchable).toEqual([]);
    expect(result.missing).toHaveLength(1);
    expect(result.missing[0]).toContain('https://github.com/owner/repo/edit/main/.github/workflows/markdown-lint.yml');
  });

  it('starts both kit checks when branch rules cannot be read', () => {
    const files = {};
    for (const name of ['markdown-lint.yml', 'secret-scan.yml']) {
      files[name] = readFileSync(join(root, '.github/workflows', name), 'utf8');
    }
    files['deploy.yml'] = readFileSync(join(root, '.github/workflows/deploy.yml'), 'utf8');
    const result = repo(files, [], false)();
    expect(result.dispatchable).toEqual(['markdown-lint.yml', 'secret-scan.yml']);
  });
});

describe('installer adds manual dispatch to existing Markdown lint', () => {
  it('preserves customizations, respects dry runs, and is idempotent', () => {
    const dir = mkdtempSync(join(work, 'install-'));
    execFileSync('git', ['init', '-q', dir]);
    mkdirSync(join(dir, '.github/workflows'), { recursive: true });
    const file = join(dir, '.github/workflows/markdown-lint.yml');
    const original = 'name: Custom lint\n\non:\n  pull_request:\n    branches: [main]\n\njobs:\n  markdown-lint:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo custom\n';
    writeFileSync(file, original);
    const install = (...args) => execFileSync(join(root, 'install-kit.sh'), [...args, dir], { stdio: 'pipe' });

    install('--dry-run');
    expect(readFileSync(file, 'utf8')).toBe(original);
    install();
    const updated = original.replace('on:\n', 'on:\n  workflow_dispatch:\n');
    expect(readFileSync(file, 'utf8')).toBe(updated);
    install();
    expect(readFileSync(file, 'utf8')).toBe(updated);
  }, 120_000);
});
