## Agent Kit Protocols

This section is __managed by the kit__ (`install-kit.sh`) — it is identical across repos. Put repo-specific context __below the `KIT:END` marker__; do not edit here.

The heading above names the kit on purpose. It used to read `Agent Context & Protocols`, which is the
same wording a repo naturally picks for its own agent section below `KIT:END` — two identical `##`
headings in one file, and `markdownlint` MD024 fails on it. The kit owns one heading string in every
repo that installs it, so that string says whose it is.

### Don't Repeat Yourself

Three parts of one rule. All fire before you write anything.

- __Knowledge: one representation.__ Every fact — a rule, a decision, a version, a list — has exactly one authoritative home. Point at it; never restate it. A second copy is not redundancy, it is a future contradiction: the copies drift, and nothing tells you which one is current. Before writing a fact down, find where it already lives. If it lives in two places already, that is a defect worth fixing, not a pattern to follow.
- __Work: check it is not already done.__ Before starting, read the board's In Progress column and the latest `▶ Resume here` comment on each card, recent `git log`, and the related GitHub issue. Repeating finished work is the most common avoidable mistake.
- __Reuse: check the platform first.__ If this repo builds on a platform (for example an ngdpbase addon), search the platform's code for the feature before writing it — managers, helpers, config, routes, UI pieces. If it exists, use it. If it almost fits, extend it in the platform, not here. If it is missing and other addons would need it too, __open a P1 issue on the platform repo__ and link it, rather than building a private copy in the addon. Recreating platform code in an addon is a DRY defect.

The long form is the operator's __Do NOT Repeat Yourself (DRY)__ page. It lives on a private wiki, so it is named here, not linked. It is not copied here on purpose — copying it would be the very defect this protocol names. The kit owns this paragraph; the page owns the rest.

### Session continuity

- Before starting, read the issues labelled `in-progress` (the board's In Progress column) and the latest `▶ Resume here` comment on each, plus recent `git log`. That is where the last session left off, on any machine — repeating finished work is the most common avoidable mistake.
- Commit a chunk of work with `/session-commit`: commits code, appends a journal entry to `private/project_log.md` (the log is never committed).
- Run `/pstatus` often (after every `/session-commit`): it ranks open work in chat, links the board, and recommends the next step. It writes no file.
- End a session with `/wrap`: commits anything outstanding, comments a `▶ Resume here` pointer on each issue left `in-progress`, and reports whether it is safe to shut down the editor.
- __Picking work:__ review the other agent's pull requests that are waiting on a review before starting new issue work. Skip an issue while any of its native `blocked_by` dependencies is open. Take issues that block other open work first, then `P0`, `P1`, `P2`, oldest first within each. Skip items waiting on someone else (`need-manager`, `needs-verify`, `blocked`, `deferred`) and `in-progress` work another agent holds, unless its newest comment is a `▶ Resume here` handoff. When nothing is left, stop: do not invent work. What needs the operator (Jim) goes on the issue as a comment plus `need-manager`; there is no separate log file.

### Priorities — GitHub labels are the source of truth

Priority labels are mutually exclusive and mean:

- `P0` — __Broken. Stop all work and fix it.__ (production down / blocked / security breach)
- `P1` — __Delivers value to the mission.__
- `P2` — __Nice to have.__
- No priority label — a defect to fix, not a state. There is no label for it.

__Every issue is created with exactly one priority label__ (`P0`, `P1` or `P2`). Never open an issue
without one, and give an existing issue that lacks one its priority as soon as you touch it. Label
spelling differs by repo, so check the repo's labels case-insensitively (`gh label list`) and use its
exact spelling, for example `P1` in one repo and `p1` in another.

State labels say why an issue is not being worked right now. At most one per issue, kept alongside its priority; none means ready to work:

- `in-progress` — an agent is working on it. Set it on start, clear it on stop.
- `need-manager` — only the operator (Jim) can do the next step, including answering a question. The responsible agent stays the assignee. Comment what Jim needs to do. Never put `need-manager` on a kit-sync PR; review it and let the assignee merge it.
- `needs-verify` — done, but needs a check a PR review cannot cover, such as a live run.
- `blocked` — waiting on an outside party; comment what is needed and from whom.
- `deferred` — consciously postponed.

Then:

- Security comes first. Scanner alerts (Dependabot / code-scanning / GitGuardian / the ecosystem audit, e.g. `npm audit`) become issues labeled `security` + a graded priority: critical/high → `P0`, medium → `P1`, low → `P2`.
- Test credentials are generated at run time (e.g. `randomUUID()`), never written as literals, and no real secret is committed anywhere, tests and fixtures included. `.gitguardian.yaml` ignores test paths on that basis; gitleaks (`secret-scan.yml`) still scans them.
- The board is the backlog view. It is built from the labels, so keep the labels right; there is no `TODO.md` or other committed copy of the backlog. Board mechanics are in [docs/workflow.md](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md).
- Kit files are overwritten wholesale on every sync — `.claude/commands/*.md`, `utility/sync-labels.sh`, `.markdownlint-cli2.jsonc`. Never add a rule to one of them: it is destroyed at the next sync (the installer now warns, but the rule still goes). A __generic__ rule belongs upstream in [mjs-project-template](https://github.com/jwilleke/mjs-project-template) so every repo gets it. A __repo-specific__ note about a command — a package manager the kit does not name, a scanner only this repo has — goes in `.claude/commands/<command>.local.md`, which the kit never writes, reads, or deletes. Read that file, if present, as part of the command; commit it, so it travels with the repo.

### Working agreement

- Think before coding: state assumptions, surface trade-offs, ask when scope is ambiguous.
- Simplicity first: the minimum that solves the problem; nothing speculative.
- Use Conventional Commits for messages.
- Issue decomposition — NEVER put "Steps", "Phases", or numbered sequences inside a single GitHub issue. Break each step into its own issue and link them with native GitHub issue relationships (see below): parent / sub-issue for hierarchy, `blocked_by` for dependencies. Example: a 3-phase migration = 3 issues chained with native `blocked_by` links, not one issue with Phase headings.
- Issue/PR links — Never use a bare `#N` reference alone. Always pair it with the full GitHub URL: `[#333](https://github.com/owner/repo/issues/333)`. This applies in commit messages, PR descriptions, comments, and any agent output. Use `/issues/N` for issues and `/pull/N` for PRs.
- When stuck — never stop to ask. Set the state label (`need-manager` or `blocked`), comment what is needed, and move to the next issue.
- Workflow — labels, board columns, who acts next, and verification are in [docs/workflow.md](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md). The rules below are the ones an agent acts on; the doc has the rest.
- Operator first — changes to architecture (anything that would change the repo's `ARCHITECTURE.md`; without one, the [fallback list](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md#questions-before-code)), security, or auth need the operator's answer before work starts: post the plan and questions, set `need-manager`, move on.
- Peer verification — where a second agent account reviews the repo's work (every repo on project 5 or 6), work lands through a PR that the account other than the author reviews; the other agent approves, and the assignee merges once that approval is in and the required checks are green. The reviewer approves only and does not merge. An agent never approves its own PR. Before review, the author comments how to verify: what changed, the commands run and their output, what to check.
- Assignees and reviewers — in the repos we work with (the repos configured in gh-radar):
  - Every open issue and pull request has an assignee. When a pull request needs an approval, its Reviewers field is filled in. The assignee is typically never the reviewer. `jwilleke` is never an assignee or a reviewer.
  - Pull requests: the author is normally the assignee, and the other agent (`guswillecke` or `cwillecke`) is requested as reviewer. The assignee merges once the reviewer has approved and the required checks are green. The reviewer approves only and does not merge; this replaces the older 2026-12-18 rule that the reviewer approves and merges. A draft gets its assignee when it opens and its reviewer when it is marked ready.
  - A pull request opened by `jwilleke` or by a bot (Dependabot, kit sync): the assignee is the agent who looks after that repo, the reviewer is the other agent, and the assignee merges.
  - Issues: the assignee is the agent who looks after the repo. An issue already assigned to an agent keeps that agent. phr add-on issues go to `guswillecke` in any repo.
  - The agent who looks after a repo is whichever of `guswillecke` or `cwillecke` Jim made responsible for it.
  - When only the operator (Jim) can do the next step, the responsible agent stays the assignee and the item gets the label `need-manager`. Comment what Jim needs to do.
- Closing issues — __Always remove the state label when closing__ an issue or PR (`gh issue edit N --remove-label needs-verify`, or whichever it carries, before or with the close). Closed items must not keep one, or the label stops meaning what it says and the queue it drives can no longer be trusted.
- Commits — always use the `/session-commit` skill. Never run a bare `git commit` directly. `/session-commit` enforces the session log update, conventional commit format, and co-author trailer.
- Direct commits only without a peer — in a repo with one agent, commit to the default branch; do not open a pull request unless someone other than you will actually look at it before it lands. Repos with a peer agent use Peer verification instead. On a single-maintainer repo a self-opened, self-merged PR reviews nothing: it just splits one explanation across a commit message and a near-identical PR body. Put the reasoning in the commit message. A change touching a "risky" path, closing an issue, or feeling significant is __not__ a reason to open one — CI runs on `push` as well as `pull_request`, so a direct commit is still tested. Where a PR does exist, its body points at the commit message rather than restating it.

### GitHub relationships — native links, not body text

Every parent/child hierarchy and every dependency, for issues and for pull requests, is recorded as a
__native GitHub relationship__: Parent / Sub-issue, `blocked_by` / `blocking`, and a pull request's
closing link to its issue. Never rely on body text alone (`Blocked by #N`, `Depends on #N`,
`Refs #N`, a checklist of `#N`): boards and agents query the native graph and miss prose mentions.
A body mention may add context, but it never replaces the native link.

- Attach every child of an epic or parent as a real sub-issue.
- Record every dependency as a native `blocked_by` link on the blocked issue.
- An epic is blocked by each of its required sub-issues, so it cannot be treated as ready while a
  child is open.
- Link a pull request to the issue it finishes with a closing keyword in its body (`Closes #N`,
  `Fixes #N`), which GitHub records as the native closing link. `Refs #N` is only a mention.
- When a pull request does part of a larger issue or epic, open an issue for that part, attach it as a
  native sub-issue of the larger issue, and have the pull request close the sub-issue (`Closes #N`)
  rather than only mentioning the parent with `Refs #N`.
- If a native link cannot be created, report the issue setup as __incomplete__; do not fall back to
  body text.

GitHub MCP servers do not expose these endpoints, so use `gh api`. The numeric `id` is not the
issue number.

```bash
# numeric id of issue <n> (not its number)
gh api repos/<owner>/<repo>/issues/<n> --jq .id

# issue <n> is blocked by the issue whose numeric id is <blocker_numeric_id>
gh api -X POST repos/<owner>/<repo>/issues/<n>/dependencies/blocked_by -F issue_id=<blocker_numeric_id>

# attach a child to its parent / epic
gh api -X POST repos/<owner>/<repo>/issues/<parent_n>/sub_issues -F sub_issue_id=<child_numeric_id>

# list the issues that block <n>; skip <n> while any of them is still open
gh api repos/<owner>/<repo>/issues/<n>/dependencies/blocked_by
```

### Worktrees and temp files

- A worktree goes in `<repo>/.worktrees/<issue-number>`, never in a sibling folder. List `.worktrees/` in the repo's `.git/info/exclude` so it is never committed.
- Scratch files go in `/tmp/<issue-number>/`, never beside the live files.
- Remove both in the same turn the work ends (PR merged or closed, check done): `git worktree remove .worktrees/<issue-number>`, then `git worktree prune`, then delete the scratch folder.
- A backup, safety copy or verify copy is written to the backup folder or `/tmp`, and the issue or PR that makes it states how and when it is removed.
- Before deleting a worktree you did not just create, check `git status --porcelain`, commits no remote has (`git log --oneline HEAD --not --remotes`) and an open PR on its branch. Delete only one with none of them.

### Markdown conventions

__Read `.markdownlint-cli2.jsonc` before writing markdown.__ It is the control file — rules, globs
and ignores in one place, read by the editor, the CLI, CI and you, and identical in every repo the
kit installs into. Do not rely on a summary: this section deliberately does not restate the rules,
because a second copy drifts from the first the moment someone changes one.

Most markdown here is written by agents, so these are writing rules, not review rules — conform on
the first draft rather than relying on `--fix`. There is no exemption mechanism and none is wanted;
a disabled check is a check nobody revisits. Verify with `npm run lint:md`, or `npx markdownlint-cli2`
where there is no `package.json`.

Only committed files are linted: anything `.gitignore`d is generated or vendored, so its source is
linted instead.
