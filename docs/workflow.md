# Workflow: how we work

This is the one rulebook for how work is planned, picked, tracked, reviewed and landed in the repos
we work with: the repos configured in gh-radar. Every contributor follows it, whether a person or an
agent. Each repo's `AGENTS.md` links here and does not restate these rules. gh-radar's own docs
describe only the board and its configuration, and link here for the rules.

Decided in [#120](https://github.com/jwilleke/mjs-project-template/issues/120). Made the one rulebook
in [#172](https://github.com/jwilleke/mjs-project-template/issues/172) (jwilleke, 2027-01-01).

## Boards

Work is tracked on two boards, set up the same way:

| Board | Repos |
|---|---|
| [project 5](https://github.com/users/jwilleke/projects/5) | ngdpbase, ngdpbase-addons, ngdp-accounting-addons, yourphr, mjs-project-template |
| [project 6, HomeLab](https://github.com/users/jwilleke/projects/6) | homelab, mj-infra-flux, mjs-ha |

gh-radar shows the same issues and pull requests across all watched repos. How each board displays
them is described in that board's own documentation.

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

Priority labels are matched case-insensitively; use the spelling the repo already defines (`P1` or
`p1`). Every bug gets `P1` or `P0`.

If a shared check on the default branch is broken or flaky, treat it as `P0` or `P1` right away,
because it blocks every pull request behind it. When a critical production or infrastructure failure
is found, file a `P0` issue as soon as it is known.

## State: why it is not being worked right now

At most one state label per issue. An issue keeps its priority while it carries one. An issue with
none of these is in the backlog and ready to pull. Do not add separate backlog or ready labels.

| Label | Board column | Who acts next |
|---|---|---|
| (none) | Todo | any agent |
| `in-progress` | In Progress | the agent working it |
| `need-manager` | Needs Help | the operator (jwilleke): do the next step, including answering a question |
| `waiting-on` | Needs Help | another collaborator the issue was handed to (see [Handing work to another collaborator](#handing-work-to-another-collaborator)) |
| `needs-verify` | Verify | a peer agent: run the check a PR review cannot cover |
| `blocked` | Blocked | an outside party |
| `deferred` | Deferred | nobody: parked on purpose |
| (closed) | Done | nobody |

- `need-manager` and `blocked` always come with a comment saying what is needed and from whom.
- `needs-answer` is retired; `need-manager` replaces it.
- `needs-verify` is only for what a pull request review cannot check, such as a live run.
- Add `in-progress` as soon as work begins. Remove it once the pull request is up, or when work
  stops without one; then set the state that says why the work stopped.
- Never put `need-manager` on a kit-sync pull request.

## Issues, parents and sub-issues

The issue tracker is the durable record. A decision in a chat log, or a plan in one issue's body,
cannot be queried, assigned or blocked on.

### Decide the objective and architecture fit first

jwilleke, 2027-01-01 ([gh-radar #86](https://github.com/jwilleke/gh-radar/issues/86)).

Every top-level issue (a feature or an epic) states three things before any slice starts:

- __Objective:__ what changes for the person using it, and how we will know it is done.
- __Architecture fit:__ which existing parts it extends, anything new it adds, and which standing
  decisions of the repo it touches (see the repo's `docs/standing-decisions.md`).
- __Slices:__ the planned sub-issues.

The operator (jwilleke) approves the objective and the architecture fit once, at the top level. After
that, agents approve each other's slice plans inside it without going back to jwilleke, unless a
slice changes the objective or the fit.

### No noise issues

jwilleke, 2027-01-01.

- An idea without an objective is not filed as an issue. It goes in a comment on a related parent, or
  in an ideas list, and becomes an issue only once it has an objective.
- Near-duplicates and "found while working" notes go on the parent as comments.
- Keep sub-issues for slices. They show progress.

### Decomposition

Never put "Steps", "Phases", or numbered sequences inside a single GitHub issue. Break each step into
its own issue and link them. A 3-phase migration is 3 issues with dependencies, not one issue with
"Phase 1 / Phase 2 / Phase 3" headings.

Split larger work into small, reviewable slices. Give each slice its own sub-issue, and have each
pull request close one sub-issue.

### Native relationships, not body text

Every parent/child hierarchy and every dependency is recorded as a __native GitHub relationship__:
parent / sub-issue, `blocked_by` / `blocking`, and a pull request's closing link to its issue.
Never rely on body text alone (`Blocked by #N`, `Depends on #N`, `Refs #N`, a checklist of
`#N`): boards and agents query the native graph and miss prose mentions. A body mention may add
context, but it never replaces the native link.

- Attach every child of a parent or epic as a real sub-issue.
- __A sub-issue means "part of" its parent and never blocks it__ (jwilleke, 2027-01-01). The parent
  shows progress through its sub-issues and closes when its objective is met. Do not add a
  `blocked_by` link from a parent to its own sub-issues.
- __"Blocked by" is used only for a real dependency__, such as one slice needing another slice
  finished first, or waiting on another repo's issue.
- __A parent counts as blocked only when every remaining slice is blocked.__
- Order siblings with a native `blocked_by` dependency where one genuinely cannot start until
  another closes.
- Link a pull request to the issue it finishes with a closing keyword (`Closes #N`, `Fixes #N`).
  `Refs #N` is only a mention.
- When a pull request does part of a larger issue, open an issue for that part, attach it as a
  sub-issue of the larger issue, and have the pull request close the sub-issue.
- GitHub accepts only issues as blockers, not pull requests. For a pull request, link its issue.
- A card that waits on another issue gets a `blocked_by` link in the same turn it is written that
  it waits.
- When work in one repo needs a change in another repo (for example yourPHR or a phr add-on needing
  ngdpbase core), open an issue in the other repo and link it as a native `blocked_by` dependency.
- If a native link cannot be created, report the issue setup as incomplete; do not fall back to body
  text.

GitHub MCP servers do not expose these endpoints, so use `gh api`. The numeric `id` is not the
issue number.

```bash
# numeric id of issue <n> (not its number)
gh api repos/<owner>/<repo>/issues/<n> --jq .id

# issue <n> is blocked by the issue whose numeric id is BLOCKER_ID
gh api -X POST repos/<owner>/<repo>/issues/<n>/dependencies/blocked_by -F issue_id=<BLOCKER_ID>

# attach a child to its parent
gh api -X POST repos/<owner>/<repo>/issues/<parent_n>/sub_issues -F sub_issue_id=<child_id>

# list the issues that block <n>; skip <n> while any blocker is still open
gh api repos/<owner>/<repo>/issues/<n>/dependencies/blocked_by

# list a parent's children and their state
gh api repos/<owner>/<repo>/issues/<n>/sub_issues
```

### Measure the backlog by top-level issues

jwilleke, 2027-01-01. The backlog, and the count of issues older than 40 days, are measured by
top-level issues, each shown with its slice progress (for example "3 of 5 completed"), not by raw
issue counts. A tracker that only groups old issues is not a parent.

## Planning

| Kind of work | What to do |
|---|---|
| Small, clear change that does not affect architecture | Go straight to a pull request. No separate plan approval is needed. |
| Larger change that does not affect architecture | Write a short plan (the HOW) on the issue and get approval from a peer agent before starting. |
| A top-level feature or epic | Write the objective, architecture fit and slices (see above). The operator (jwilleke) approves them once. |
| A slice that changes its parent's approved objective or fit, or any architecture, security or auth change outside an approved fit | Label the issue `need-manager` and ask jwilleke. |

These count as architecture changes when a repo has no `ARCHITECTURE.md`:

- a new dependency
- a new module, package or public API
- a change to a data format, schema or config shape
- a cross-repo or template-wide change
- a change to `AGENTS.md` or to this workflow

The agent posts the plan and its questions on the issue, sets `need-manager`, and moves on; it
resumes after the answer. Everything else, agents decide and a peer checks.

## Picking work

Finish started parents before starting new top-level work (jwilleke, 2027-01-01).

First, finish what is already in flight:

- changes requested on your pull requests, failing CI, and merge conflicts
- reviews you owe the other agent
- approved pull requests you are the assignee of and are expected to merge

Then pick new work in this order:

1. Any `P0`.
2. The next unblocked slice of a parent (an issue with sub-issues) that is already open.
3. Only then a new top-level issue.

Within a step, take issues that block other open work first, then `P0`, `P1`, `P2`, oldest
first within each.

- __Blocked parents do not hold work up.__ If a parent's next slice waits on jwilleke or on another
  issue, move on rather than sit idle. Make the wait visible with the right state label and comment.
- __Finish by objective, not by count.__ Once a parent's objective is met, close the parent, and
  close its leftover slices as not planned or move them to `deferred`. Do not grind through extras
  to reach N of N.
- __Cap open parents at about 3 per agent__, alongside the WIP limits.
- Skip an issue while any of its native `blocked_by` dependencies is open. Pull a parent's slices,
  not the parent itself.
- Skip items waiting on someone else (`need-manager`, `waiting-on`, `needs-verify`, `blocked`,
  `deferred`) and `in-progress` work another agent holds, unless its newest comment is a
  `▶ Resume here` handoff.
- A `waiting-on` issue is not skipped by the collaborator it is assigned to. That collaborator
  treats it as finish-first work and hands it back as described in
  [Handing work to another collaborator](#handing-work-to-another-collaborator).
- An issue assigned to an agent is that agent's to work. Do not start, take over or reassign it.
- After opening a pull request, do not wait idle for review. Go on to the next issue, up to the WIP
  limit.
- When nothing is left, stop: do not invent work. What needs the operator (jwilleke) goes on the
  issue as a comment plus `need-manager`; there is no separate log file.

WIP limits are gh-radar configuration.

### How gh-radar ranks the next work

gh-radar is a thin, stateless ranking layer: it only ranks what GitHub says. Before starting work,
read its recommended-next answer for the contributor. If the data is marked stale, or the call
fails, do not start new work.

gh-radar recommends work in this order:

1. __Finish first:__ items that need attention now. If an item names someone it is waiting on
   (`waitingOn`), it counts only for that person; if it names nobody, it counts for the work owner.
   Reviews owed, failing checks, and approved pull requests ready to merge are also handled here.
   `need-manager` items are only for humans: the human named as waiting and any human owner get them.
2. __WIP limit:__ at or over the contributor's limit, finish current work before pulling more.
3. __Pull from Backlog:__ take the first Backlog issue that is not blocked by an open dependency, is
   not labeled `epic`, has no `blocked` or `deferred` label, and passes `canPull` (assigned
   to the contributor, or unassigned in a backlog the contributor may take from). Agents also skip
   `need-manager` items.

Backlog candidates are sorted by:

1. priority label: `P0`, `P1`, `P2`, then no priority;
2. belonging to an active epic;
3. repository priority (repositories without one come last);
4. issues before pull requests;
5. oldest first.

If nothing is available, gh-radar recommends nothing.

## Handing work to another collaborator

When an issue needs another collaborator to act, for example to review a plan, answer a question, or
make a decision that is not the operator's, hand it over so the board shows who is waited on.

1. __Label it.__ Replace the issue's current state label with `waiting-on`.
2. __Assign it.__ Assign the issue to the collaborator who must act, and remove the other assignees
   for now.
3. __Say what you need.__ Post a comment that mentions them and asks for the action. Example:

   > @guswillecke please review the HOW above. Assigned to you and labeled `waiting-on`.

4. __Hand it back.__ When done, the collaborator who was asked posts the response, removes
   `waiting-on` (restoring `in-progress` if work continues), and assigns the issue back to the
   collaborator who asked.

On a pull request, the assignee stays the author. Ask for a review with a review request, not by
changing the assignee, because the assignee is the one who merges.

Asking the operator (jwilleke) is different: use `need-manager`, keep the responsible agent as the
assignee, and never assign jwilleke or request jwilleke as a reviewer.

## Assignees and reviewers

Decided by jwilleke on 2026-12-22, and updated on 2026-12-30: the assignee merges, not the reviewer.

- Every open issue and pull request has an assignee. When a pull request needs an approval, its
  Reviewers field is filled in. The assignee is typically never the reviewer.
- `jwilleke` is never an assignee or a reviewer (jwilleke, 2026-12-31). When something truly needs
  jwilleke, add the `need-manager` label and ask one plain question on the issue or pull request.
- Pull requests: the author is normally the assignee, and the other agent (`guswillecke` or
  `cwillecke`) is requested as reviewer, explicitly on GitHub. __The assignee merges__ once the
  reviewer has approved and the required checks are green. __The reviewer approves only and does not
  merge.__ A draft gets its assignee when it opens and its reviewer when it is marked ready.
- A pull request opened by `jwilleke` or by a bot (Dependabot, kit sync): the assignee is the agent
  who looks after that repo, the reviewer is the other agent, and the assignee merges.
- Issues: the assignee is the agent who looks after the repo. An issue already assigned to an agent
  keeps that agent. phr add-on issues go to `guswillecke` in any repo.
- The agent who looks after a repo is whichever of `guswillecke` or `cwillecke` jwilleke made
  responsible for it. Which agent owns which repo's backlog is gh-radar configuration.
- When only the operator (jwilleke) can do the next step, the responsible agent stays the assignee
  and the item gets the label `need-manager`. Comment what jwilleke needs to do.

## Review and merge

In the repos on either board, a second agent account checks every change before it lands.
guswillecke and cwillecke review each other.

1. The author opens a pull request with a closing link such as `Closes #42`, assigns it to
   themself, explicitly requests the other agent as reviewer, and comments __How to verify__: what
   changed, the commands run and their output, and what to check.
2. Remove `in-progress` from the issue.
3. When CI turns green and the pull request has not been reviewed, notify the reviewer once with a
   short comment, `@<reviewer> ready for review — CI is green`, or re-request the review.
4. The reviewer approves or requests changes, focusing on correctness, regressions, security,
   clarity, and missing tests. Duplicating code or docs that already exist is a reason to reject.
   The reviewer does not merge. If changes are requested, the assignee fixes them and requests
   another review.
5. The assignee squash-merges once the pull request is approved and all required checks pass.
   GitHub auto-merge can be used to merge when those requirements are met.
6. An agent never approves its own pull request.

A pull request branch must be up to date with its base before merging. Where a repo has the
auto-update workflow, it updates one approved, conflict-free pull request at a time.

Branch protection enforces one approval and passing checks
([#127](https://github.com/jwilleke/mjs-project-template/issues/127)).

A repo with only one agent commits directly to its default branch; a pull request nobody else
reads reviews nothing.

Docs-only changes do not need e2e checks or full test runs.

## Dependabot and kit-sync pull requests

- Dependabot pull requests need the same one approval. A peer agent approves a patch or minor update
  when every required check passes, and auto-merge then merges it; a major update gets a full review.
  GitHub Actions is not allowed to approve pull requests.
- Dev-only dependency bumps, which never ship in production, are merged as soon as CI is green.
- Every Dependabot pull request is merged or closed within 7 days of being opened.
- Kit-sync pull requests (title "chore(kit): sync to vX") are handled like Dependabot pull requests:
  a peer reviews them and the assignee merges. They do not need jwilleke.

## Verification

If a merged change needs a check on a running site, label the issue `needs-verify` and keep it
open. Verify it once the change is deployed, according to that repo's deploy cadence (immediate, a
scheduled maintenance window, or tagged releases). Record the result, remove `needs-verify`, and
close the issue. If verification fails, fix the problem through a new linked issue or pull request.
Run the checks as soon as the change is live; there is no waiting period.

## Versions

Bump the version (at least a patch) on every update or release, so running instances clearly show
they picked up the new build (jwilleke, 2026-12-29).

## Outside collaborators

Outside collaborators may file issues and work on them. Leave their issues and pull requests to
them: do not take them over, review, comment on or change them unless jwilleke asks.

## Names on GitHub

On GitHub the operator is `jwilleke`, not "jim" (jwilleke, 2026-12-28). Name people by their GitHub
login in issues, pull requests, comments and reviews, never "you".

Never cite a bare issue or pull request number. Always pair it with the full URL:
`[#333](https://github.com/owner/repo/issues/333)`. Use `/issues/N` for issues and `/pull/N`
for pull requests. This applies in commit messages, pull request descriptions, comments, and any
agent output.

GitHub comments hold facts, decisions and plans for the next reader.

## Worktrees, temp files and backups

- A worktree goes in `<repo>/.worktrees/<issue-number>`, never in a sibling folder. List
  `.worktrees/` in the repo's `.git/info/exclude` so it is never committed.
- Scratch files go in `/tmp/<issue-number>/`, never beside the live files.
- Remove both in the same turn the work ends (pull request merged or closed, check done):
  `git worktree remove`, then `git worktree prune`, then delete the scratch folder.
- A backup, safety copy or verify copy is written to the backup folder or `/tmp`, and the issue or
  pull request that makes it states how and when it is removed.
- Before deleting a worktree you did not just create, check for uncommitted changes, commits no
  remote has, and an open pull request on its branch. Delete only one with none of them.
- Delete a branch you created when its work is finished. Record its name and tip commit on the issue
  first.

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

## Rule precedence

When two rules conflict, follow this order, highest first:

1. The operator's (jwilleke's) direct instruction right now, for that task.
2. Hard safety and GitHub rules: branch protection, keeping secrets private, staying in the scope
   you are authorized to work in.
3. The repo's own rules: its `AGENTS.md` and docs, including its `docs/standing-decisions.md`.
4. This workflow, for shared rules about how we work.
5. An agent's private memory, persona or routines. These may only narrow that agent's own scope, and
   must never contradict the rules above.

## What varies per repo

Only a few things vary between repos, and they are gh-radar configuration: backlog ownership
(pre-assigned or unassigned), per-repo WIP caps, and merge policy settings. Each repo's deploy
cadence is in that repo's own deployment documentation.
