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
- __Picking work:__ follow [Picking work](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md#picking-work) in docs/workflow.md: finish what is in flight, then any P0, then the next unblocked slice of an already-open parent, then a new top-level issue.

### Priorities and state labels

Priority labels (`P0`, `P1`, `P2`) and state labels (`in-progress`, `need-manager`, `waiting-on`,
`needs-verify`, `blocked`, `deferred`) are defined once, in [docs/workflow.md](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md). Every issue is
created with exactly one priority label.

Then:

- Security comes first. Scanner alerts (Dependabot / code-scanning / GitGuardian / the ecosystem audit, e.g. `npm audit`) become issues labeled `security` + a graded priority: critical/high → `P0`, medium → `P1`, low → `P2`.
- Test credentials are generated at run time (e.g. `randomUUID()`), never written as literals, and no real secret is committed anywhere, tests and fixtures included. `.gitguardian.yaml` ignores test paths on that basis; gitleaks (`secret-scan.yml`) still scans them.
- Kit files are overwritten wholesale on every sync — `.claude/commands/*.md`, `utility/sync-labels.sh`, `.markdownlint-cli2.jsonc`. Never add a rule to one of them: it is destroyed at the next sync (the installer now warns, but the rule still goes). A __generic__ rule belongs upstream in [mjs-project-template](https://github.com/jwilleke/mjs-project-template) so every repo gets it. A __repo-specific__ note about a command — a package manager the kit does not name, a scanner only this repo has — goes in `.claude/commands/<command>.local.md`, which the kit never writes, reads, or deletes. Read that file, if present, as part of the command; commit it, so it travels with the repo.

### Working agreement

- Think before coding: state assumptions, surface trade-offs, ask when scope is ambiguous.
- Simplicity first: the minimum that solves the problem; nothing speculative.
- Use Conventional Commits for messages.
- Issue decomposition, parents and sub-issues, and native relationships: see [Issues, parents and sub-issues](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md#issues-parents-and-sub-issues) in docs/workflow.md.
- Issue/PR links — Never use a bare `#N` reference alone. Always pair it with the full GitHub URL: `[#333](https://github.com/owner/repo/issues/333)`. This applies in commit messages, PR descriptions, comments, and any agent output. Use `/issues/N` for issues and `/pull/N` for PRs.
- When stuck — never stop to ask. Set the state label (`need-manager` or `blocked`), comment what is needed, and move to the next issue.
- __Workflow:__ [docs/workflow.md](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md) is the one rulebook for how we work: labels, planning, picking work, assignees and reviewers, review and merge, verification, worktrees. Read it before starting. The rules are stated there, not here.
- Operator first: what needs the operator's answer before work starts is in [Planning](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md#planning) in docs/workflow.md.
- Peer verification and who merges: see [Review and merge](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md#review-and-merge) in docs/workflow.md. The assignee merges once the reviewer approves and the required checks are green; the reviewer approves only.
- Assignees and reviewers: see [Assignees and reviewers](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md#assignees-and-reviewers) in docs/workflow.md. `jwilleke` is never an assignee or a reviewer.
- Closing issues — __Always remove the state label when closing__ an issue or PR (`gh issue edit N --remove-label needs-verify`, or whichever it carries, before or with the close). Closed items must not keep one, or the label stops meaning what it says and the queue it drives can no longer be trusted.
- Commits — always use the `/session-commit` skill. Never run a bare `git commit` directly. `/session-commit` enforces the session log update, conventional commit format, and co-author trailer.
- Direct commits only without a peer — in a repo with one agent, commit to the default branch; do not open a pull request unless someone other than you will actually look at it before it lands. Repos with a peer agent use Peer verification instead. On a single-maintainer repo a self-opened, self-merged PR reviews nothing: it just splits one explanation across a commit message and a near-identical PR body. Put the reasoning in the commit message. A change touching a "risky" path, closing an issue, or feeling significant is __not__ a reason to open one — CI runs on `push` as well as `pull_request`, so a direct commit is still tested. Where a PR does exist, its body points at the commit message rather than restating it.

### GitHub relationships — native links, not body text

Parent / sub-issue links and "Blocked by" dependencies are recorded as native GitHub
relationships, as GitHub defines them: a sub-issue means "part of" its parent and never blocks it.
How to record them is in [Native relationships](https://github.com/jwilleke/mjs-project-template/blob/master/docs/workflow.md#native-relationships-not-body-text) in docs/workflow.md.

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
