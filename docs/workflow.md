# Workflow: issues, labels, the board, and verification

How work is tracked and landed in the repos on two boards, set up the same way:

| Board | Repos |
|---|---|
| [project 5](https://github.com/users/jwilleke/projects/5) | ngdpbase, ngdpbase-addons, ngdp-accounting-addons, yourphr, mjs-project-template |
| [project 6, HomeLab](https://github.com/users/jwilleke/projects/6) | homelab, mj-infra-flux, mjs-ha |

This is the one full copy; each repo's `AGENTS.md` carries the short version for agents and links
here.

Decided in [#120](https://github.com/jwilleke/mjs-project-template/issues/120).

## Labels are the interface, the board is the view

Agents read and write __labels__. The board shows them. A GitHub Action copies labels into the
board's Priority and Status fields:

- [`project-sync.yml`](https://github.com/jwilleke/ngdpbase/blob/master/.github/workflows/project-sync.yml)
  in ngdpbase holds the logic; the other repos call it from their own `project-sync.yml`.
- It runs on every issue event (opened, closed, reopened, labelled, unlabelled, transferred) and
  nightly over the whole board (from ngdpbase for project 5, from homelab for project 6). It also
  adds any open issue that is missing.
- The sync is one way. A card moved by hand on the board is moved back on the next run. To move a
  card, change the issue's labels; the board's side panel can do that.

Adding a repo to a board: copy the caller `.github/workflows/project-sync.yml` from a repo on that
board (its `project_number` names the board) and set the repo secret `PROJECT_SYNC_TOKEN` (a
classic personal access token with the `project` scope).

The board holds issues only. A pull request shows on its issue's card, in the __Linked pull
requests__ field.

## Priority: how important

| Label | Means |
|---|---|
| `P0` | Broken. Stop and fix it now. |
| `P1` | Delivers value. Next. |
| `P2` | Nice to have. When idle. |
| (none) | Missing. Every issue is created with a priority; an issue without one is a defect to fix. |

## State: why it is not being worked right now

At most one state label per issue. An issue keeps its priority while it carries one.

| Label | Board column | Who acts next |
|---|---|---|
| (none) | Todo | any agent |
| `in-progress` | In Progress | the agent working it |
| `need-manager` | Needs Help | the operator (Jim): do the next step, including answering a question |
| `needs-verify` | Verify | a peer agent: run the check a PR review cannot cover |
| `blocked` | Blocked | an outside party |
| `deferred` | Deferred | nobody: parked on purpose |
| (closed) | Done | nobody |

- `need-manager` and `blocked` always come with a comment saying what is needed and from whom.
- `needs-answer` is retired; `need-manager` replaces it.
- `needs-verify` is only for what a pull request review cannot check, such as a live run.

## Resuming work

There is no `TODO.md`; the board is the backlog view
([#141](https://github.com/jwilleke/mjs-project-template/issues/141)). Where a session stopped is
kept on the board too, so it reaches any machine without a commit:

- At session end, `/wrap` makes sure every issue left unfinished carries `in-progress`, and comments
  on each a pointer starting `▶ Resume here`: where it stopped, what is half-done or running, and
  the next step.
- At session start, `/context` reads the In Progress column
  (`gh issue list -l in-progress`) and the latest `▶ Resume here` comment on each card.
- `/pstatus` ranks the open work in chat and links the board; it writes no file.

## Closing

- A closed issue goes to Done.
- Remove the state label when closing.
- Won't do: close as __not planned__. The `wontfix` label is a record only.

## Views

| View | Shows | For |
|---|---|---|
| Board | Columns by Status, sorted by Priority | everyone |
| My Turn | Needs Help | the operator, daily |
| Triage | Priority empty | whoever finds it: give the issue its priority |
| Blocked / Deferred | Blocked and Deferred | periodic review |

## Agents never stall

When an agent cannot go on, it does not stop and wait. It sets the state label, comments what it
needs, and moves to the next issue.

## Questions before code

These need the operator's answer before any code is written. The agent posts a short plan and its
questions on the issue, sets `need-manager`, and moves on; it resumes after the answer.

- __Architecture:__ any change that would require updating the repo's `ARCHITECTURE.md`. A repo
  without one uses this list instead:
  - a new dependency
  - a new module, package or public API
  - a change to a data format, schema or config shape
  - a cross-repo or template-wide change
  - a change to `AGENTS.md` or to this workflow
- __Security and auth:__ any change to either.

Everything else, agents decide and a peer checks.

## Assignees and reviewers

Decided by Jim on 2026-12-22. These rules apply in the repos we work with: the repos configured in
gh-radar.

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

## Picking work

- Review the other agent's pull requests that are waiting on a review before starting new issue work.
- Skip an issue while any of its native `blocked_by` dependencies is open.
- Take issues that block other open work first, then `P0`, `P1`, `P2`, oldest first within each.
- Skip items waiting on someone else (`need-manager`, `needs-verify`, `blocked`, `deferred`) and
  `in-progress` work another agent holds, unless its newest comment is a `▶ Resume here` handoff.
- When nothing is left, stop: do not invent work. What needs the operator (Jim) goes on the issue as
  a comment plus `need-manager`; there is no separate log file.

## Verification

In the repos on either board, a second agent account checks every change before it lands.
guswillecke and cwillecke review each other; the operator decides which model each runs.

1. The author opens a pull request and comments __How to verify__: what changed, the commands run
   and their output, and what to check.
2. The other account reviews. Duplicating code or docs that already exist is a reason to reject.
3. The other account approves, and the assignee merges once that approval is in and the required
   checks are green. The reviewer approves only and does not merge. An agent never approves its own
   pull request.
4. If something can only be checked live, the issue gets `needs-verify` with what to check.

Dependabot pull requests need the same one approval. A peer agent approves a patch or minor update
when every required check passes, and auto-merge then merges it; a major update gets a full review.
GitHub Actions is not allowed to approve pull requests.

Branch protection enforces one approval and passing checks
([#127](https://github.com/jwilleke/mjs-project-template/issues/127)).

A repo with only one agent commits directly to its default branch; a pull request nobody else
reads reviews nothing.
