import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';

// semver ReDoS in range parsing, GHSA-rfgr-cjwv-66j6 (#140): fixed in 7.8.6.
const MINIMUM = [7, 8, 6];

const lockfile = JSON.parse(
  readFileSync(new URL('../package-lock.json', import.meta.url), 'utf8')
);

function atLeast(version, minimum) {
  const [major, minor, patch] = version.split(/[-+]/)[0].split('.').map(Number);
  const parts = [major, minor, patch];
  for (let i = 0; i < 3; i += 1) {
    if (parts[i] !== minimum[i]) return parts[i] > minimum[i];
  }
  return true;
}

describe('package-lock.json semver', () => {
  const entries = Object.entries(lockfile.packages).filter(([path]) =>
    /(?:^|\/)node_modules\/semver$/.test(path)
  );

  it('has at least one semver entry, so the check cannot pass on nothing', () => {
    expect(entries.length).toBeGreaterThan(0);
  });

  it.each(entries)('%s is 7.8.6 or later', (path, entry) => {
    expect(atLeast(entry.version, MINIMUM), `${path} is ${entry.version}`).toBe(true);
  });
});
