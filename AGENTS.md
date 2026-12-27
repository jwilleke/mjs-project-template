---
project_state: "template"
last_updated: "2026-12-27"
agent_priority_level: "medium"
blockers: []
requires_human_review: ["major architectural changes", "security policy modifications", "deployment to production"]
agent_autonomy_level: "high"
---

# Project Context for AI Agents

This file serves as the single source of truth for project context and state. All Experts should read this and update file when working on this project.

## Agent Context Protocol

### Machine-Readable Metadata

See YAML frontmatter above for current project state.

### Update Requirements

- Update `last_updated` field whenever making significant changes to this file
- Update `project_state` to reflect current status: "template", "active", "maintenance", "archived"
- Update `blockers` array with any current blockers preventing progress
- Update `agent_priority_level` based on urgency: "low", "medium", "high", "critical"

## CRITICAL

### Core Documentation (Single Source of Truth)

- [README.md](./README.md) - Single Source of Truth: Project overview, setup, and quick start
- [CODE_STANDARDS.md](./CODE_STANDARDS.md) - Single Source of Truth: Guiding principles, naming, formatting, linting, testing, commits
- [ARCHITECTURE.md](./ARCHITECTURE.md) - Single Source of Truth: Project structure, directory conventions, technology stack
- [SECURITY.md](./SECURITY.md) - Single Source of Truth: Secret management, dependency security, authentication, encryption
- [CONTRIBUTING.md](./CONTRIBUTING.md) - Single Source of Truth: Development workflow, branching strategy, pull request process
- `private/project_log.md` (gitignored, local only) - Single Source of Truth: Historical record of work done, next steps, session tracking

### Auxiliary Documentation

- [.github/workflows/README.md](.github/workflows/README.md) - CI/CD pipelines and automation

## Context Overview

- Project Name: `$PROJECT_NAME` (from .env.example)
- Description: A brief description of what this project does and its primary purpose.
- Example Project (for reference):
  - Project Name: `user-auth-service`
  - Description: A secure authentication microservice that handles user registration, login, JWT token management, and password reset flows for distributed applications.

## Key Decisions

These may be done initially or as the project progresses. Include "Decision and rationale"

## Architecture & Tech Stack

See [ARCHITECTURE.md](./ARCHITECTURE.md) for project structure, technology stack, and architectural decisions.

## Coding Standards

See [CODE_STANDARDS.md](./CODE_STANDARDS.md) for naming conventions, formatting, linting, testing, and commit message format.

## Behavioral Principles

These four principles reduce common LLM coding mistakes. They bias toward caution over speed; for trivial tasks, use judgment.

### 1. Think Before Coding

Don't assume. Don't hide confusion. Surface tradeoffs.

Before implementing:

- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them — don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop, name what's confusing, ask.

This applies to ambiguous scope, not every step — `agent_autonomy_level: high` still holds for clearly-defined work.

### 2. Simplicity First

Minimum code that solves the problem. Nothing speculative.

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ship the smallest coherent slice. Ask before bundling adjacent work into the current change.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

### 3. Surgical Changes

Touch only what you must. Clean up only your own mess.

When editing existing code:

- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it — don't delete it.

When your changes create orphans:

- Remove imports/variables/functions that your changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: every changed line should trace directly to the user's request.

### 4. Goal-Driven Execution

Define success criteria. Loop until verified.

Transform tasks into verifiable goals:

- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan with a verify-step per item. Strong success criteria let you loop independently; weak criteria ("make it work") require constant clarification.

These guidelines are working if: fewer unnecessary changes in diffs, fewer rewrites due to overcomplication, and clarifying questions come before implementation rather than after mistakes.

## Project Constraints

These may be done initially or as the project progresses.

## Project Log

See `private/project_log.md` (gitignored, local only) for the required format, historical work record, and tracking next steps.

## Agent Priority Matrix

### Agents CAN Work Autonomously On

- Code refactoring following established patterns
- Bug fixes for non-critical issues
- Documentation updates and corrections
- Writing tests for existing functionality
- Adding features explicitly described in project_log.md
- Code quality improvements (linting, formatting, type safety)
- Dependency updates (patch and minor versions)
- Performance optimizations with measurable impact

### Agents MUST Request Human Review For

- Major architectural changes or new patterns
- Security policy modifications or authentication changes
- Database schema migrations
- Deployment to production environments
- Breaking API changes
- Major dependency updates (major versions)
- Changes affecting user data or privacy
- Modifications to CI/CD pipelines
- Adding new third-party services or integrations

## Known Limitations & Constraints

### Technical Constraints

- Node.js v18+ required
- TypeScript strict mode must remain enabled
- All code must pass linting and tests before commit
- No unencrypted secrets in Git (per CODE_STANDARDS.md)

### Process Constraints

- __Changes land through a peer-reviewed PR.__ This repo is on
  [project 5](https://github.com/users/jwilleke/projects/5), where guswillecke and cwillecke review
  each other: the author opens the PR and comments how to verify, the other account approves, and
  the assignee merges once that approval is in and the required checks are green. The reviewer
  approves only and does not merge. Never approve your own PR. See [docs/workflow.md](docs/workflow.md#verification).
- Where a PR exists, its body points at the commit message rather than restating it.
- Update project_log.md after each session
- Update this file's `last_updated` timestamp when making changes

### Agent-Specific Guidelines

- Always read this file before starting work
- Check blockers array before proceeding
- Respect the priority matrix above
- When uncertain, ask for human guidance
- Document all assumptions and decisions

### Agent Behavior Rules

- Eagerness - Do not jump into implementation or change files unless clearly instructed. When intent is ambiguous, default to research and recommendations rather than action. Only proceed with edits when the user explicitly requests them.
- No speculation - Never speculate about code you have not opened. Read relevant files BEFORE answering questions. Never make claims about code before investigating.
- Parallel tool calls - If calling multiple tools with no dependencies between them, make all independent calls in parallel. Never use placeholders or guess missing parameters.
- Issues — see [GitHub Issues](#github-issues) below for decomposition, epics and sub-issues, linking, and approval. Those rules are stated once, there.

## Commands

```bash
# Development
npm run dev              # Start development server (tsx)
npm run build            # Build project (TypeScript -> dist/)
npm start                # Run built project

# Code Quality
npm run lint             # Lint code and templates
npm run lint:fix         # Auto-fix lint issues
npm run format           # Format with Prettier

# Testing
npm run test             # Run tests (Vitest)
npm run test:watch       # Watch mode
npm run test:coverage    # Coverage report

# Individual linting
npm run lint:code        # ESLint only
npm run lint:md          # Markdown only (own CI job; not in `npm run lint`)
npm run lint:install     # Install the kit into a temp repo and check it (own CI job)
npm run typecheck        # TypeScript type checking without emit
```

## Key Standards (Quick Reference)

- TypeScript strict mode - No implicit any, strict null checks
- Prettier - Single quotes, 2-space indent, 100-char width, no trailing commas
- ESLint - Prefer const, unused vars prefixed with `_`, no floating promises
- Commits - Conventional format: `type(scope): description`
- Branches - Format: `type/description` (e.g., `feature/user-auth`, `fix/login-bug`)

## Release Policy

- __Standing authorization to cut releases.__ Cut a release on ANY `minor` or `major` version bump, or whenever the maintainer says to — without asking for confirmation. This is durable authorization; do not re-prompt "should I tag/release?" for these cases. Use the `/semver` skill.
- __Patch bumps may be deferred or consolidated.__ A chain of patch-only commits does not have to ship immediately; it can be rolled into the next minor/major or cut on request.
- __Live version between releases is `git describe`.__ Between formal cuts, the working version is `vX.Y.Z-N-g<sha>` — the last tag, the number of commits since it (`N`), and the abbreviated commit SHA. This is expected and healthy: "we have 80 commits and no release" reads as *80 commits past the last tag*, not as something broken.
- __A formal cut graduates `git describe` to a clean tag.__ Cutting a release replaces the `-N-g<sha>` suffix with a clean annotated `vX.Y.Z` tag at that commit. After the cut, `git describe` reports the clean tag again (until the next commit).

## Session Workflow

- Read this file (AGENTS.md)
- Check `private/project_log.md` for recent work
- Work on tasks following CODE_STANDARDS.md
- Update `private/project_log.md` with session log entry
- Update this file's `last_updated` field if making significant changes
- __Commits — always use the `/session-commit` skill.__ Never run a bare `git commit` directly. `/session-commit` enforces the session log update, conventional commit format, and co-author trailer.

## Notes & Context

Add any additional notes, context, or information that agents should know here. Examples:

- Known blockers preventing progress (also update YAML frontmatter)
- External dependencies or services required
- Database schema or API contracts
- Team communication channels or review processes
- Performance benchmarks or SLA requirements

## GitHub Issues

The issue tracker is the durable record. These rules exist because the alternative — a decision in a
chat log, a plan in one issue's body — cannot be queried, assigned, or blocked on.

### Decomposition

NEVER put "Steps", "Phases", or numbered sequences inside a single GitHub issue. Break each step into
its own issue and link them. A 3-phase migration is 3 issues with dependencies, not one issue with
"Phase 1 / Phase 2 / Phase 3" headings.

### Epics and sub-issues

An epic is a container, not a worklist. It holds the goal, the scope and the acceptance criteria; the
work lives in its children.

- __Attach every child as a real GitHub sub-issue.__ Use the sub-issue relationship, not a checklist
  of `#N` in the body. A markdown checkbox tracks nothing, blocks nothing, and does not appear on the
  child at all — the parent shows no progress and the child shows no parent. `gh issue edit` has no
  flag for this; it is the API:

  ```bash
  # attach child ISSUE_ID to parent N (sub_issue_id is the issue's numeric id, not its number)
  child_id=$(gh api "/repos/{owner}/{repo}/issues/<child-number>" --jq .id)
  gh api --method POST "/repos/{owner}/{repo}/issues/<parent-number>/sub_issues" \
    -F "sub_issue_id=$child_id"
  ```

- __The epic is blocked by its sub-issues.__ Record this as a native `blocked_by` dependency on the
  epic for each required child. Do not close an epic while any child is open, and do not start work
  directly on an epic that has open children — the child is where it belongs.
- __Order siblings with a native `blocked_by` dependency__ where one genuinely cannot start until
  another closes. Never rely on a `Blocked by #N` line in the body alone: boards and agents query the
  native graph and miss prose mentions.
- __Dependencies use the API too:__

  ```bash
  # issue N is blocked by the issue whose numeric id is BLOCKER_ID
  blocker_id=$(gh api "/repos/{owner}/{repo}/issues/<blocker-number>" --jq .id)
  gh api --method POST "/repos/{owner}/{repo}/issues/<n>/dependencies/blocked_by" \
    -F "issue_id=$blocker_id"
  # list what blocks N; skip N while any blocker is still open
  gh api "/repos/{owner}/{repo}/issues/<n>/dependencies/blocked_by"
  ```

- __If a native link cannot be created, report the issue setup as incomplete__; do not fall back to
  body text.
- __Verify before closing an epic:__ `gh api "/repos/{owner}/{repo}/issues/<n>/sub_issues"` returns
  the children and their state. An empty array on an epic means the decomposition was never recorded.

### Priority on creation

Every issue is created with exactly one priority label (`P0`, `P1` or `P2`). Never open an issue
without one. Check the repo's labels case-insensitively and use its exact spelling (`P1` or `p1`).

### Linking

- `closes #N` / `fixes #N` — this issue or PR resolves another. A pull request uses this closing
  link, which GitHub records natively; `Refs #N` is only a mention.
- A pull request that does part of a larger issue or epic gets its own issue for that part, attached
  as a native sub-issue of the larger issue, and closes that sub-issue (`Closes #N`).
- native `blocked_by` — cannot start until N closes (see above).
- `relates to #N` — context link, no hard dependency.
- Never use a bare `#N` alone. Always pair it with the full URL:
  `[#333](https://github.com/owner/repo/issues/333)`. This applies in commit messages, PR
  descriptions, comments, and any agent output. Use `/issues/N` for issues and `/pull/N` for PRs.

### State labels

Priority (`P0` / `P1` / `P2`) says how important an issue is. A state label says why it is not being
worked right now. An issue carries at most one state label, and keeps its priority while it does; no
state label means it is ready to work.

- `in-progress` — an agent is working on it. Set it when you start, clear it when you stop.
- `need-manager` — only the operator (Jim) can do the next step, including answering a question.
  The responsible agent stays the assignee. Comment what Jim needs to do.
- `needs-verify` — done, but needs a check a PR review cannot cover, such as a live run. Comment
  what to check.
- `blocked` — waiting on an outside party. Comment what is needed and from whom.
- `deferred` — parked on purpose.

When stuck, do not stop: set the state label, comment, and move to the next issue. Columns, who
acts next, and views: [docs/workflow.md](docs/workflow.md).

### Picking work

- Review the other agent's pull requests that are waiting on a review before starting new issue work.
- Skip an issue while any of its native `blocked_by` dependencies is open.
- Take issues that block other open work first, then `P0`, `P1`, `P2`, oldest first within each.
- Skip items waiting on someone else (`need-manager`, `needs-verify`, `blocked`, `deferred`) and
  `in-progress` work another agent holds, unless its newest comment is a `▶ Resume here` handoff.
- When nothing is left, stop: do not invent work. What needs the operator (Jim) goes on the issue as
  a comment plus `need-manager`; there is no separate log file.

### Approval and closing

- Work lands through a PR that the account other than the author reviews; the other agent approves, and
  the assignee merges once that approval is in and the required checks are green. The reviewer approves
  only and does not merge. Before review, the
  author comments how to verify: what changed, the commands run and their output, and what to check.
- Changes to architecture (anything that would change [ARCHITECTURE.md](ARCHITECTURE.md)), security,
  or auth need the operator's answer before work starts: post the plan and questions, set
  `need-manager`, and move on. See [docs/workflow.md](docs/workflow.md#questions-before-code).
- Assignees and reviewers (Jim, 2026-12-22), in the repos we work with (the repos configured in
  gh-radar):
  - Every open issue and pull request has an assignee. When a pull request needs an approval, its
    Reviewers field is filled in. The assignee is typically never the reviewer. `jwilleke` is never an
    assignee or a reviewer.
  - Pull requests: the author is normally the assignee, and the other agent (`guswillecke` or `cwillecke`)
    is requested as reviewer. The assignee merges once the reviewer has approved and the required
    checks are green, as under Peer verification. The reviewer approves only and does not merge; this
    replaces the older 2026-12-18 rule that the reviewer approves and merges. A draft gets its assignee when it
    opens and its reviewer when it is marked ready.
  - A pull request opened by `jwilleke` or by a bot (Dependabot, kit sync): the assignee is the agent who
    looks after that repo, the reviewer is the other agent, and the assignee merges.
  - Issues: the assignee is the agent who looks after the repo. An issue already assigned to an agent
    keeps that agent. phr add-on issues go to `guswillecke` in any repo.
  - The agent who looks after a repo is whichever of `guswillecke` or `cwillecke` Jim made responsible for it.
  - When only the operator (Jim) can do the next step, the responsible agent stays the assignee and the
    item gets the label `need-manager`. Comment what Jim needs to do.
- Always remove the state label when closing. A closed item that keeps one makes the label stop
  meaning what it says, and the queue it drives stops being trustworthy.

## GitHub Workflow

See [CONTRIBUTING.md](./CONTRIBUTING.md) for branching strategy, commit guidelines, pull request process, and testing requirements.

Important: Keep this file synchronized and updated. This is the bridge between different experts working on the same project.
