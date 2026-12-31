#!/usr/bin/env bash
# install-kit.sh — idempotent installer for the mjs agent kit.
#
#   New repo : run in a fresh/empty repo  → drops the kit + seeds starter docs.
#   Upgrade  : run in an existing repo    → updates canonical files, never clobbers your content.
#   Re-run   : safe anytime to pick up a newer kit version.
#
# Usage:
#   install-kit.sh [--dry-run] [--pr] [target-dir]
#   install-kit.sh --retire [--dry-run] [target-dir]
#                                                # target-dir defaults to the current directory
#
# Sync modes:
#   (default)    apply the kit in place, leaving the changes uncommitted for you to review
#   --retire     retire a consumer: it stops receiving the kit, and what the kit owns is
#                removed. Installs nothing. (#66)
#                Removing .github/workflows/kit-sync.yml is what actually stops the
#                behaviour — the workflow lives inside the consumer and fires on push
#                regardless of any list here, so dropping a repo from downstream-repos.json
#                does not stop it. Then the kit-owned files go: every `overwrite` and
#                `overwrite-template` row of kit-files.tsv, the AGENTS.md managed block
#                (everything below KIT:END is preserved), the kit_version stamp in that
#                file's frontmatter, and .agent-kit.json, without
#                which manifest discovery would re-propose the repo on the next sweep.
#                A kit-generated TODO.md goes too (see retire_todo).
#                KEPT: create-if-absent files (CLAUDE.md, private/project_log.md)
#                and seed files (issue templates, markdown-lint.yml, .vscode/extensions.json)
#                are the repo's own once written. For overwrite-or-suffix, a repo that owns
#                the plain name keeps it and only the kit's -kit copy is removed.
#   --pr         apply on a `chore/kit-sync-<version>` branch, then commit, push, and open a PR.
#                Requires an authenticated `gh`, an `origin` remote, and a clean working tree.
#                A kit sync rewrites files in a repo whose owner did not initiate the change, so it
#                gets a review point and a single revertable commit rather than landing unannounced.
#                CI runs either way — on `push` as well as `pull_request` — but a PR runs it as a
#                gate BEFORE the change lands instead of a notification after.
#                The PR is left for a human to merge.
#
# Which files are managed, and how, is declared in kit-files.tsv — NOT in this
# script. bin/kit.mjs reads the same file to check a repo, so the installer and
# the checker cannot disagree about what the kit owns.
#
# Behavior per file (kit-files.tsv column 1):
#   overwrite        canonical tool files (.claude/commands, sync-labels.sh, .markdownlint-cli2.jsonc)
#   overwrite-template  overwrite REL every run from templates/<template>
#   overwrite-or-suffix  like overwrite, but if the repo already owns that filename with its own
#                    content, the kit's copy is installed as <name>-kit.<ext> and the repo's file
#                    is left alone. Once suffixed, it stays suffixed in that repo.
#   seed             copied only when absent; source is the same path in the kit
#   create-if-absent copied only when absent; source is templates/<template>
#   managed-block    AGENTS.md boilerplate between <!-- KIT:START/END --> markers
#
# Behaviors that are not per-file lists, and so live in this script:
#   merge            .gitignore — append missing lines only
#   unignore         .gitignore — narrow a blanket `.claude/` ignore (keeps settings.local.json ignored)
#   migrate          docs/project_log.md → private/project_log.md (once)
#   supersede        remove .markdownlint.json in favor of .markdownlint.jsonc
#   retire           delete files the kit no longer ships (old commands, .markdownlint.jsonc).
#                    Note this is per-FILE and unrelated to the --retire flag, which retires a
#                    whole consumer.
#   retire TODO.md   delete a kit-generated TODO.md; keep and warn when the repo wrote its
#                    own content below KIT:END (#141 — the boards are the backlog view)
#
# Requires: bash, git, awk. (Run utility/sync-labels.sh separately for GitHub labels.)
#           --pr additionally requires the `gh` CLI, authenticated.
#
# Note: macOS ships bash 3.2 — keep this script free of arrays, `mapfile`, and `${var,,}`.

set -euo pipefail

DRY=0
PR=0
RETIRE=0
TARGET=""
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    --pr)      PR=1 ;;
    --retire)  RETIRE=1 ;;
    -*) echo "unknown flag: $a" >&2; exit 2 ;;
    *) TARGET="$a" ;;
  esac
done

if [ "$RETIRE" -eq 1 ] && [ "$PR" -eq 1 ]; then
  echo "--retire does not support --pr yet — it removes one file, in place, for you to commit." >&2
  echo "  (opening the retire as a PR is the rest of #66)" >&2
  exit 2
fi

TAB="$(printf '\t')"

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="$(cd "${TARGET:-$PWD}" && pwd)"

KIT_VERSION="$(git -C "$SRC" describe --tags --long 2>/dev/null || git -C "$SRC" rev-parse --short HEAD)"
START="<!-- KIT:START $KIT_VERSION — managed by mjs-project-template; edit below the KIT:END marker -->"
START_PREFIX='<!-- KIT:START'
END='<!-- KIT:END -->'

act() { if [ "$DRY" -eq 1 ]; then printf '  [dry-run] %s\n' "$*"; else printf '  %s\n'  "$*"; fi; }

# --- PR mode ----------------------------------------------------------------

PR_BASE=""
PR_BRANCH=""
PR_ORIG_BRANCH=""

pr_preflight() {
  if ! command -v gh >/dev/null 2>&1; then
    echo "--pr requires the gh CLI, which is not on PATH." >&2
    echo "  (repos synced over SSH without gh must be synced without --pr)" >&2
    exit 2
  fi
  if ! gh auth status >/dev/null 2>&1; then
    echo "--pr requires gh to be authenticated — run: gh auth login" >&2
    exit 2
  fi
  if ! git -C "$TARGET" rev-parse --git-dir >/dev/null 2>&1; then
    echo "--pr requires the target to be a git repo: $TARGET" >&2
    exit 2
  fi
  if ! git -C "$TARGET" remote get-url origin >/dev/null 2>&1; then
    echo "--pr requires an 'origin' remote in: $TARGET" >&2
    exit 2
  fi
  if [ "$SRC" = "$TARGET" ]; then
    echo "--pr refuses to run against the kit source repo itself: $SRC" >&2
    exit 2
  fi
  # A dirty tree would sweep unrelated work into the sync commit.
  if [ -n "$(git -C "$TARGET" status --porcelain)" ]; then
    echo "--pr requires a clean working tree in: $TARGET" >&2
    echo "  commit or stash first — the kit sync must be the only change in the PR" >&2
    exit 2
  fi
}

detect_default_branch() {  # master vs main, without assuming either
  local b=""
  b="$(cd "$TARGET" && gh repo view --json defaultBranchRef -q .defaultBranchRef.name 2>/dev/null || true)"
  if [ -z "$b" ]; then
    b="$(git -C "$TARGET" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
    b="${b#origin/}"
  fi
  [ -n "$b" ] || b="master"
  printf '%s' "$b"
}

pr_restore() {             # always leave the target on the branch we found it on
  if [ "$PR" -eq 0 ] || [ "$DRY" -eq 1 ] || [ -z "$PR_ORIG_BRANCH" ]; then return 0; fi
  local cur=""
  cur="$(git -C "$TARGET" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"

  # Discard an unfinished sync BEFORE switching back. `git checkout` carries
  # staged changes across branches, so a commit that failed — a repo's own
  # pre-commit hook rejecting it, say — used to deposit the entire sync, staged,
  # on the base branch and then leave. The operator is handed a dirty master and
  # no PR, which is the worst of both.
  #
  # Safe because --pr refuses to start unless the tree is clean: everything here
  # was written by this run.
  if [ "$cur" = "$PR_BRANCH" ] && [ -n "$(git -C "$TARGET" status --porcelain)" ]; then
    echo "  sync did not complete — discarding the working copy and leaving $PR_ORIG_BRANCH untouched" >&2
    git -C "$TARGET" reset --quiet --hard HEAD 2>/dev/null || true
    git -C "$TARGET" clean --quiet -fd 2>/dev/null || true
  fi

  if [ "$cur" != "$PR_ORIG_BRANCH" ]; then
    git -C "$TARGET" checkout --quiet "$PR_ORIG_BRANCH" 2>/dev/null || true
  fi
}

pr_begin() {
  PR_BASE="$(detect_default_branch)"
  PR_BRANCH="chore/kit-sync-$KIT_VERSION"
  echo "PR mode:"
  echo "  base branch : $PR_BASE"
  echo "  sync branch : $PR_BRANCH"
  if [ "$DRY" -eq 1 ]; then
    echo "  [dry-run] would fetch origin, branch from origin/$PR_BASE, commit, push, and open a PR"
    echo
    return 0
  fi
  PR_ORIG_BRANCH="$(git -C "$TARGET" rev-parse --abbrev-ref HEAD)"
  trap pr_restore EXIT
  git -C "$TARGET" fetch --quiet origin "$PR_BASE"
  if git -C "$TARGET" show-ref --verify --quiet "refs/heads/$PR_BRANCH"; then
    git -C "$TARGET" checkout --quiet "$PR_BRANCH"
    echo "  reusing existing sync branch"
  else
    git -C "$TARGET" checkout --quiet -b "$PR_BRANCH" "origin/$PR_BASE"
  fi
  echo
}

pr_finish() {
  echo "PR mode — publishing:"
  if [ "$DRY" -eq 1 ]; then
    echo "  [dry-run] would commit the changes above, push $PR_BRANCH, and open a PR"
    return 0
  fi
  if [ -z "$(git -C "$TARGET" status --porcelain)" ]; then
    echo "  no changes — already at kit $KIT_VERSION"
    git -C "$TARGET" checkout --quiet "$PR_ORIG_BRANCH"
    git -C "$TARGET" branch -D "$PR_BRANCH" >/dev/null 2>&1 || true
    return 0
  fi

  git -C "$TARGET" add -A
  local files
  files="$(git -C "$TARGET" diff --cached --name-status | sed 's/^/  /')"

  git -C "$TARGET" commit --quiet -F - <<EOF
chore(kit): sync to $KIT_VERSION

Applied by install-kit.sh from mjs-project-template.

Files changed:
$files
EOF

  git -C "$TARGET" push --quiet -u origin "$PR_BRANCH"
  echo "  pushed $PR_BRANCH"

  local url=""
  url="$(cd "$TARGET" && gh pr create \
    --base "$PR_BASE" --head "$PR_BRANCH" \
    --title "chore(kit): sync to $KIT_VERSION" \
    --body "Automated kit sync from [mjs-project-template](https://github.com/jwilleke/mjs-project-template), applied by \`install-kit.sh\`.

Kit version: \`$KIT_VERSION\`

## Files changed

\`\`\`text
$files
\`\`\`

Canonical kit files are overwritten wholesale; your own content is untouched. \`AGENTS.md\` changes
are confined to the managed block between the \`KIT:START\` / \`KIT:END\` markers.

Merging when CI is green is the expected path. If a change here is wrong, fix it upstream in the
template rather than in this repo — the next sync would overwrite a local fix." 2>/dev/null || true)"

  if [ -z "$url" ]; then
    # A PR for this branch may already be open from an earlier run.
    url="$(cd "$TARGET" && gh pr view "$PR_BRANCH" --json url -q .url 2>/dev/null || true)"
  fi
  if [ -n "$url" ]; then
    echo "  PR: $url"
  else
    echo "  warning: branch pushed but no PR URL resolved — open one manually" >&2
  fi

  git -C "$TARGET" checkout --quiet "$PR_ORIG_BRANCH"
  echo "  restored branch: $PR_ORIG_BRANCH"
}

# --- behaviors --------------------------------------------------------------

# Dependabot can move a consumer workflow to a newer action before the kit does.
# Print the kit's workflow, keeping any higher major version of the same action
# that the target already uses (#169).
keep_newer_actions() {     # keep_newer_actions SOURCE EXISTING
  KIT_EXISTING="$2" awk '
    BEGIN {
      existing = ENVIRON["KIT_EXISTING"]
      while ((status = (getline line < existing)) > 0) {
        if (parse(line)) {
          if (!(action in highest) || major > highest[action]) {
            highest[action] = major
            kept[action] = ref
          }
        }
      }
      close(existing)
      if (status < 0) failed = 1
    }
    function parse(s,    rest, token, at, parts, n, i) {
      if (!match(s, /^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*/)) return 0
      start = RLENGTH + 1
      rest = substr(s, start)
      if (substr(rest, 1, 1) == "\"" || substr(rest, 1, 1) == sprintf("%c", 39)) {
        rest = substr(rest, 2)
        start++
      }
      token = rest
      if (match(rest, /[^A-Za-z0-9_.\/@-]/)) token = substr(rest, 1, RSTART - 1)
      at = index(token, "@")
      if (!at) return 0
      action = substr(token, 1, at - 1)
      ref = substr(token, at + 1)
      if (action !~ /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.\/-]+$/) return 0
      if (substr(ref, 1, 1) != "v") return 0
      n = split(substr(ref, 2), parts, ".")
      if (n < 1 || n > 3) return 0
      for (i = 1; i <= n; i++) if (parts[i] !~ /^[0-9]+$/) return 0
      major = parts[1] + 0
      return 1
    }
    {
      if (parse($0) && (action in highest) && highest[action] > major) {
        print substr($0, 1, start - 1) action "@" kept[action] substr($0, start + length(action) + 1 + length(ref))
        next
      }
      print
    }
    END { if (failed) exit 1 }
  ' "$1"
}

# Set the caller's local s and tmp to an adjusted workflow when needed.
prepare_action_workflow() {  # prepare_action_workflow REL DEST
  case "$1" in
    .github/workflows/*.yml|.github/workflows/*.yaml)
      if [ -f "$2" ]; then
        tmp="$(mktemp "${TMPDIR:-/tmp}/kitactions.XXXXXX")" || return 1
        if ! keep_newer_actions "$s" "$2" >"$tmp"; then
          rm -f "$tmp"
          tmp=""
          return 1
        fi
        s="$tmp"
      fi
      ;;
  esac
}

overwrite() {              # overwrite DEST (default: REL) from the kit's REL
  local rel="$1" dest="${2:-$1}" s="$SRC/$1" d="$TARGET/${2:-$1}" tmp="" rc=0
  [ -f "$s" ] || { act "skip (missing in kit): $rel"; return; }
  prepare_action_workflow "$dest" "$d" || return 1
  if [ -f "$d" ] && cmp -s "$s" "$d"; then
    act "unchanged: $dest"
  else
    # Only meaningful when source and destination share a path — a suffixed copy
    # has no history at that path to compare against.
    [ "$dest" = "$rel" ] && warn_local_file_edits "$rel" "$s"
    act "overwrite: $dest"
    if [ "$DRY" -eq 0 ]; then
      mkdir -p "$(dirname "$d")" || rc=1
      if [ "$rc" -eq 0 ]; then cp "$s" "$d" || rc=1; fi
      if [ "$rc" -eq 0 ]; then case "$dest" in *.sh) chmod +x "$d" ;; esac; fi
    fi
  fi
  [ -z "$tmp" ] || rm -f "$tmp"
  return "$rc"
}

suffixed_path() {          # .claude/commands/semver.md -> .claude/commands/semver-kit.md
  local rel="$1"
  printf '%s-kit.%s' "${rel%.*}" "${rel##*.}"
}

overwrite_or_suffix() {    # overwrite REL, unless the repo already owns that name
  local rel="$1" s="$SRC/$1" d="$TARGET/$1"
  local alt; alt="$(suffixed_path "$rel")"
  [ -f "$s" ] || { act "skip (missing in kit): $rel"; return; }

  # Once a repo has been given the suffixed copy, that is the kit's file there
  # forever. Reverting to the plain name later would clobber the repo's own
  # command — the exact thing this behaviour exists to prevent.
  if [ -f "$TARGET/$alt" ]; then overwrite "$rel" "$alt"; return; fi

  # A name the repo does not use yet: the kit takes it.
  if [ ! -f "$d" ]; then overwrite "$rel"; return; fi

  # The name is taken. If what is there is an unmodified copy of the kit's file
  # at the version this repo was synced at, it is ours and gets overwritten.
  local stamped ref prev rc=1
  stamped="$(stamped_kit_version)"
  if [ -n "$stamped" ]; then
    ref="$(kit_ref_of "$stamped")"
    prev="$(mktemp "${TMPDIR:-/tmp}/kitprev.XXXXXX")"
    if git -C "$SRC" show "$ref:$rel" >"$prev" 2>/dev/null; then
      cmp -s "$d" "$prev" && rc=0
    fi
    rm -f "$prev"
  fi
  if [ "$rc" -eq 0 ]; then overwrite "$rel"; return; fi

  # Otherwise the repo owns this name. Ship alongside, never over.
  echo "  NOTE: $rel exists here and is not a kit copy — installing the kit's as $alt" >&2
  echo "        Your $rel is untouched. Both commands remain available." >&2
  overwrite "$rel" "$alt"
}

overwrite_template() {     # overwrite REL from templates/TMPL every run
  # `overwrite` reads $SRC/<path>; this reads $SRC/templates/<tmpl>, for files the
  # kit ships from a template rather than from the same path in its own tree.
  #
  # kit-sync.yml is here because create-if-absent made workflow bugs permanent:
  # the copy in twelve consumers could never be replaced by the kit that wrote it,
  # so #61 — a job going red on every push — would have stayed broken downstream
  # forever. A repo that does not want the workflow deletes the file; the kit
  # recreates it, which is the same trade every other overwrite file makes.
  local rel="$1" s="$SRC/templates/$2" d="$TARGET/$1" tmp="" rc=0
  [ -f "$s" ] || { act "skip (missing in kit): $rel"; return; }
  prepare_action_workflow "$rel" "$d" || return 1
  if [ -f "$d" ] && cmp -s "$s" "$d"; then
    act "unchanged: $rel"
  else
    act "overwrite: $rel"
    if [ "$DRY" -eq 0 ]; then
      mkdir -p "$(dirname "$d")" || rc=1
      if [ "$rc" -eq 0 ]; then cp "$s" "$d" || rc=1; fi
    fi
  fi
  [ -z "$tmp" ] || rm -f "$tmp"
  return "$rc"
}

create_if_absent() {       # create REL from templates/TMPL only if absent
  local rel="$1" s="$SRC/templates/$2" d="$TARGET/$1"
  if [ -e "$d" ]; then act "keep existing: $rel"; return; fi
  act "create: $rel"
  if [ "$DRY" -eq 0 ]; then mkdir -p "$(dirname "$d")"; cp "$s" "$d"; fi
}

create_if_absent_stamped() { # like create_if_absent but substitutes YYYY-MM-DD and KIT-VERSION
  local rel="$1" s="$SRC/templates/$2" d="$TARGET/$1"
  if [ -e "$d" ]; then act "keep existing: $rel"; return; fi
  act "create: $rel"
  if [ "$DRY" -eq 0 ]; then
    mkdir -p "$(dirname "$d")"
    sed -e "s/YYYY-MM-DD/$(date +%Y-%m-%d)/" -e "s/KIT-VERSION/$KIT_VERSION/" "$s" >"$d"
  fi
}

seed() {                   # copy REL from kit only if absent (source at the same path)
  local rel="$1" s="$SRC/$1" d="$TARGET/$1"
  [ -f "$s" ] || { act "skip (missing in kit): $rel"; return; }
  if [ -e "$d" ]; then act "keep existing: $rel"; return; fi
  # GitHub accepts either extension for the Dependabot config; do not add a second one.
  if [ "$rel" = ".github/dependabot.yml" ] && [ -e "$TARGET/.github/dependabot.yaml" ]; then
    act "keep existing: .github/dependabot.yaml"
    return
  fi
  act "create: $rel"
  if [ "$DRY" -eq 0 ]; then mkdir -p "$(dirname "$d")"; cp "$s" "$d"; fi
}

ensure_gitignore() {       # append missing lines, never remove
  local gi="$TARGET/.gitignore" line
  # .continue/ and .agents/ hold agent skills installed by tooling, not repo
  # content — tracked in none of the twelve, present wherever someone installed a
  # plugin. Unignored they are linted as prose: a vendored skill README put 22
  # MD033 errors into every local run in jwilleke/ngdpbase.
  for line in "private/" ".claude/settings.local.json" ".claude/worktrees/" \
              ".kit-sync/" ".kit-check/" ".continue/" ".agents/"; do
    if [ -f "$gi" ] && grep -qxF -- "$line" "$gi"; then act "gitignore ok: $line"; continue; fi
    act "gitignore += $line"
    if [ "$DRY" -eq 0 ]; then printf '%s\n' "$line" >>"$gi"; fi
  done
}

unignore_claude() {        # un-ignore shared kit files (commands, CLAUDE.md) so they get tracked
  local gi="$TARGET/.gitignore"
  [ -f "$gi" ] || return 0
  if grep -qxE '\.claude/?' "$gi"; then
    act "gitignore -= .claude/ (blanket ignore removed; .claude/settings.local.json stays ignored)"
    if [ "$DRY" -eq 0 ]; then
      grep -vxE '\.claude/?' "$gi" >"$gi.kit.tmp" && mv "$gi.kit.tmp" "$gi"
    fi
  fi
  if grep -qxE '/?CLAUDE\.md' "$gi"; then
    act "gitignore -= CLAUDE.md (the thin pointer should be tracked, not local-only)"
    if [ "$DRY" -eq 0 ]; then
      grep -vxE '/?CLAUDE\.md' "$gi" >"$gi.kit.tmp" && mv "$gi.kit.tmp" "$gi"
    fi
  fi
}

enable_markdown_dispatch() { # keep the repo's Markdown lint workflow; add only the manual trigger
  local f="$TARGET/.github/workflows/markdown-lint.yml" tmp status
  [ -f "$f" ] && [ ! -L "$f" ] || return 0
  [ "$SRC" != "$TARGET" ] || return 0
  tmp="$(mktemp "${TMPDIR:-/tmp}/kitmarkdown.XXXXXX")"
  status=0
  awk -v out="$tmp" '
    function clean(s) {
      sub(/\r$/, "", s)
      if (s ~ /^[ \t]*#/) return ""
      sub(/[ \t]+#.*/, "", s)
      return s
    }
    { lines[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        c = clean(lines[i])
        key = c
        sub(/:.*/, "", key)
        gsub(/["[:space:]]/, "", key)
        if (c ~ /^[^ \t]/ && index(c, ":") && (key == "on" || key == sprintf("%con%c", 39, 39))) { start = i; break }
      }
      if (!start) exit 3
      finish = NR
      for (i = start + 1; i <= NR; i++) {
        c = clean(lines[i])
        if (c ~ /^[^ \t-]/) { finish = i - 1; break }
      }
      for (i = start; i <= finish; i++) {
        c = clean(lines[i])
        if (c ~ /(^|[^A-Za-z0-9_-])workflow_dispatch([^A-Za-z0-9_-]|$)/) exit 0
      }
      value = clean(lines[start])
      sub(/^[^:]*:[ \t]*/, "", value)
      sub(/[ \t]+$/, "", value)
      cr = (lines[start] ~ /\r$/) ? "\r" : ""
      if (value == "") {
        for (i = start + 1; i <= finish; i++) {
          c = clean(lines[i])
          if (c ~ /[^ \t]/) { child = c; break }
        }
        if (child == "") exit 3
        match(child, /^[ ]*/)
        pad = substr(child, 1, RLENGTH)
        body = substr(child, RLENGTH + 1)
        if (body ~ /^-/) added = pad "- workflow_dispatch" cr
        else added = pad "workflow_dispatch:" cr
      } else if (value ~ /^\[.*\]$/ || value ~ /^[A-Za-z_]+$/) {
        if (value ~ /^\[/) {
          inner = substr(value, 2, length(value) - 2)
          replacement = (inner ~ /[^ \t]/) ? "[" inner ", workflow_dispatch]" : "[workflow_dispatch]"
        } else replacement = "[" value ", workflow_dispatch]"
        p = index(lines[start], ":")
        rest = substr(lines[start], p + 1)
        q = index(rest, value)
        lines[start] = substr(lines[start], 1, p) substr(rest, 1, q - 1) replacement substr(rest, q + length(value))
      } else exit 3

      for (i = 1; i <= NR; i++) {
        print lines[i] > out
        if (i == start && added != "") print added > out
      }
      exit 10
    }' "$f" || status=$?
  case "$status" in
    0) ;;
    10)
      act "update: .github/workflows/markdown-lint.yml (add workflow_dispatch; keep all other content)"
      if [ "$DRY" -eq 0 ]; then cat "$tmp" >"$f"; fi
      ;;
    *)
      echo "  NOTE: could not add the manual trigger to .github/workflows/markdown-lint.yml." >&2
      echo "        Add workflow_dispatch under its on: section so Kit Sync can start it." >&2
      ;;
  esac
  rm -f "$tmp"
}

migrate_log() {            # docs/project_log.md → private/project_log.md (once)
  local old="$TARGET/docs/project_log.md" new="$TARGET/private/project_log.md"
  [ -f "$old" ] || return 0
  if [ -f "$new" ]; then act "log: private/project_log.md already exists (leaving docs/ copy alone)"; return; fi
  act "migrate: docs/project_log.md → private/project_log.md (git mv + rm --cached)"
  if [ "$DRY" -eq 0 ]; then
    mkdir -p "$TARGET/private"
    if git -C "$TARGET" ls-files --error-unmatch docs/project_log.md >/dev/null 2>&1; then
      git -C "$TARGET" mv docs/project_log.md private/project_log.md
      git -C "$TARGET" rm --cached private/project_log.md >/dev/null
    else
      mv "$old" "$new"
    fi
  fi
}

supersede_markdownlint() { # .markdownlint.json → .markdownlint.jsonc
  local old="$TARGET/.markdownlint.json"
  [ -f "$old" ] || return 0
  act "remove superseded: .markdownlint.json (replaced by .markdownlint.jsonc)"
  if [ "$DRY" -eq 0 ]; then
    if git -C "$TARGET" ls-files --error-unmatch .markdownlint.json >/dev/null 2>&1; then
      git -C "$TARGET" rm -q .markdownlint.json
    else
      rm -f "$old"
    fi
  fi
}

uses_markdownlint_v1() {   # can the v1 `markdownlint` binary even run here?
  # Ask whether the PACKAGE is installed, not whether the word appears somewhere.
  # markdownlint-cli is what provides the v1 binary; without it, nothing in the
  # repo can call it and .markdownlint.jsonc is dead weight.
  #
  # Grepping for the word was tried twice and was wrong both times. It matched a
  # workflow step named `markdownlint` and a comment mentioning "the markdownlint
  # step" in jwilleke/yourphr — labels and prose, not invocations — and concluded
  # the repo needed a config that nothing there reads.
  [ -f "$TARGET/package.json" ] || return 1
  grep -qE '"markdownlint-cli" *:' "$TARGET/package.json"
}

retire_deprecated() {      # remove files the kit no longer ships
  # .markdownlint.jsonc is superseded by .markdownlint-cli2.jsonc, which holds
  # the rules AND the globs AND the ignores. Leaving both would put two rulebooks
  # in the repo, and markdownlint-cli2 reads both — the exact split this replaced.
  local rel old
  # kit-check.yml goes only once kit-sync.yml is in place, so a repo is never
  # left with neither — a repo with no workflow is one that reports nothing.
  local retire_list=".claude/commands/check-todos.md .claude/commands/status.md .claude/commands/work-alone.md"
  [ -f "$TARGET/.github/workflows/kit-sync.yml" ] && retire_list="$retire_list .github/workflows/kit-check.yml"

  # .markdownlint.jsonc is superseded by .markdownlint-cli2.jsonc — but only
  # markdownlint-cli2 reads the new name. A repo whose hooks or CI still call the
  # v1 `markdownlint` binary would be left with no config at all and silently
  # fall back to stock defaults (MD013 at 80 columns, MD040 on), which is how a
  # sync into jwilleke/ngdpbase produced 100+ errors and blocked its own commit.
  # The dependency alone is not enough. jwilleke/mjs-network and
  # jwilleke/geohazardwatch both carry a vestigial `markdownlint-cli` in
  # devDependencies, every caller already on markdownlint-cli2, and no
  # .markdownlint.jsonc at all. The NOTE told the operator a file was being kept
  # that does not exist, and sent them looking for v1 callers that do not
  # either. Ask whether there is anything to keep before saying it is kept (#67).
  if [ -f "$TARGET/.markdownlint.jsonc" ] && uses_markdownlint_v1; then
    echo "  NOTE: keeping .markdownlint.jsonc — this repo still calls the v1 \`markdownlint\` binary," >&2
    echo "        which cannot read .markdownlint-cli2.jsonc. Move those callers to" >&2
    echo "        \`markdownlint-cli2\`, then delete .markdownlint.jsonc." >&2
  else
    retire_list="$retire_list .markdownlint.jsonc"
  fi

  for rel in $retire_list; do
    old="$TARGET/$rel"
    [ -f "$old" ] || continue
    case "$rel" in
      .github/workflows/kit-check.yml) act "remove retired: $rel (superseded by kit-sync.yml)" ;;
      .markdownlint.jsonc)             act "remove retired: $rel (superseded by .markdownlint-cli2.jsonc)" ;;
      .claude/commands/work-alone.md) act "remove retired: $rel (replaced by the Picking work rule in AGENTS.md)" ;;
      *)                               act "remove retired: $rel (use /pstatus instead)" ;;
    esac
    if [ "$DRY" -eq 0 ]; then
      if git -C "$TARGET" ls-files --error-unmatch "$rel" >/dev/null 2>&1; then
        git -C "$TARGET" rm -q "$rel"
      else
        rm -f "$old"
      fi
    fi
  done
}

todo_repo_content() {      # print what TODO.md holds below KIT:END, HTML comments stripped
  # The kit's template closed with its own comment below the marker ("Everything
  # below this marker is yours"), so a comment there is not evidence the repo
  # wrote anything. Only visible, non-blank text is.
  awk 'found { print; next } index($0, "<!-- KIT:END -->") { found = 1 }' "$1" | awk '
    {
      line = $0; out = ""
      while (length(line)) {
        if (inc) {
          i = index(line, "-->"); if (!i) { line = ""; break }
          line = substr(line, i + 3); inc = 0
        } else {
          i = index(line, "<!--"); if (!i) { out = out line; line = ""; break }
          out = out substr(line, 1, i - 1); line = substr(line, i + 4); inc = 1
        }
      }
      if (out ~ /[^[:space:]]/) print out
    }'
}

retire_todo() {            # TODO.md is no longer shipped: the boards are the backlog view (#141)
  # Every band in it was generated by /pstatus from the issue labels, and the
  # resume block by /wrap; both now live on the board. Deleting the file loses
  # nothing the board does not show — except what a repo wrote below KIT:END,
  # which was always its own. That is kept, loudly, for the operator to move.
  local rel="TODO.md" f="$TARGET/TODO.md"
  [ -f "$f" ] || return 0
  if ! grep -qF -e 'KIT:START' -e 'RESUME:START' -e '## 🔴 P0' "$f"; then
    echo "  WARNING: keeping TODO.md — it does not look kit-generated (no KIT:START," >&2
    echo "           RESUME:START or P0 band). The kit no longer uses TODO.md: the board" >&2
    echo "           is the backlog view. Move anything still needed, then delete it." >&2
    return 0
  fi
  if [ -n "$(todo_repo_content "$f")" ]; then
    echo "  WARNING: keeping TODO.md — it holds your own content below <!-- KIT:END -->." >&2
    echo "           The kit no longer ships TODO.md: the board is the backlog view." >&2
    echo "           Move that content elsewhere (an issue, a doc), then delete TODO.md." >&2
    return 0
  fi
  if remove_path "$rel"; then act "remove retired: $rel (the board is the backlog view; see /pstatus)"; fi
}

warn_duplicate_headings() { # a heading in the managed block repeated below KIT:END fails MD024
  local d="$TARGET/AGENTS.md" b="$SRC/templates/agents-boilerplate.md"
  [ -f "$d" ] || return 0
  [ -f "$b" ] || return 0
  grep -qF "$END" "$d" || return 0

  # Headings come from the INCOMING boilerplate, not from the block on disk.
  # Reading the target's own block would compare the outgoing headings in
  # --dry-run (where nothing has been spliced yet) and so miss exactly the
  # collision a heading rename introduces — which is the case this exists for.
  local dupes
  dupes="$(awk -v bf="$b" '
    BEGIN { while ((getline l < bf) > 0) if (l ~ /^#+[ \t]/) incoming[l] = 1 }
    /<!-- KIT:END/ { below = 1; next }
    below && /^#+[ \t]/ && ($0 in incoming) { printf "             line %d: %s\n", NR, $0 }
  ' "$d")"
  [ -n "$dupes" ] || return 0

  echo "  WARNING: AGENTS.md has headings that appear BOTH in the kit-managed block and in your" >&2
  echo "           own content below KIT:END. markdownlint MD024 fails on this:" >&2
  printf '%s\n' "$dupes" >&2
  echo "           Rename YOUR heading — the managed block is rewritten on every sync, so a" >&2
  echo "           rename there does not survive." >&2
}

stamp_kit_version() {      # write/update kit_version in AGENTS.md frontmatter
  local d="$TARGET/AGENTS.md"
  [ -f "$d" ] || return 0
  head -1 "$d" | grep -qx -- '---' || return 0   # no frontmatter — skip
  if grep -q '^kit_version:' "$d"; then
    act "frontmatter: kit_version = $KIT_VERSION (update)"
    if [ "$DRY" -eq 0 ]; then
      awk -v v="$KIT_VERSION" '/^kit_version:/{print "kit_version: \"" v "\""} !/^kit_version:/{print}' "$d" >"$d.kit.tmp" && mv "$d.kit.tmp" "$d"
    fi
  else
    act "frontmatter: kit_version = $KIT_VERSION (insert)"
    if [ "$DRY" -eq 0 ]; then
      awk -v v="$KIT_VERSION" 'BEGIN{c=0} /^---$/{c++; if(c==2){print "kit_version: \"" v "\""}} {print}' "$d" >"$d.kit.tmp" && mv "$d.kit.tmp" "$d"
    fi
  fi
}

warn_markdownlintignore() {  # entries cli2 does not read, and never will
  # markdownlint-cli v1 reads .markdownlintignore. markdownlint-cli2 — which the
  # kit moved to in v1.4.0 — does not; it reads `ignores` in its own config. Any
  # repo carrying that file therefore had its exemptions silently dropped by a
  # kit sync, and found out when generated output started failing prose rules.
  # jwilleke/ngdpbase lost nine entries that way, including its TypeDoc tree.
  local f="$TARGET/.markdownlintignore" n
  [ -f "$f" ] || return 0
  n="$(grep -cvE '^\s*(#|$)' "$f" 2>/dev/null || echo 0)"
  [ "${n:-0}" -gt 0 ] 2>/dev/null || return 0

  echo "  NOTE: .markdownlintignore has $n entr(ies), which markdownlint-cli2 does not read:" >&2
  grep -vE '^\s*(#|$)' "$f" | sed 's/^/             /' >&2
  if uses_markdownlint_v1; then
    # The file is still doing real work here, just not for cli2 — so the two
    # linters in this repo disagree about what is exempt. Deleting it breaks the
    # v1 caller, which is a worse outcome than the disagreement.
    echo "        This repo declares markdownlint-cli — the v1 binary, which DOES read them — so" >&2
    echo "        if anything still invokes it your two linters disagree about what is exempt." >&2
    echo "        Check for callers before deleting this file; a declared-but-unused dependency" >&2
    echo "        is common, and then these entries are simply dead (#67)." >&2
  else
    echo "        Nothing here reads them, so they are not in effect." >&2
  fi
  echo "        Anything gitignored is already exempt to cli2. For the rest, put a" >&2
  echo "        .markdownlint-cli2.jsonc beside the directory — the kit never writes into" >&2
  echo "        subdirectories, so it survives every sync." >&2
}

fix_markdown() {           # bring the repo's markdown to the rules the sync just installed
  # The rule and the conformance have to arrive together. Pinning MD049/MD050 in
  # v1.4.0 without this left any repo with existing `**bold**` unable to commit
  # the sync at all — its own pre-commit hook rejected prose the sync never
  # touched. jwilleke/fairways-gen2-website hit exactly that.
  #
  # This edits files the kit does not own. That is deliberate and operator-
  # approved: it is confined to what markdownlint can fix automatically, and it
  # lands in the sync PR where it can be read before it is merged.
  local bin=""
  for candidate in \
    "$TARGET/node_modules/.bin/markdownlint-cli2" \
    "$SRC/node_modules/.bin/markdownlint-cli2"; do
    [ -x "$candidate" ] && { bin="$candidate"; break; }
  done
  if [ -z "$bin" ] && command -v npx >/dev/null 2>&1; then bin="npx --yes markdownlint-cli2"; fi
  if [ -z "$bin" ]; then
    act "markdown: no markdownlint-cli2 available — skipping the auto-fix"
    return 0
  fi

  act "markdown: applying markdownlint --fix under the newly installed rules"
  [ "$DRY" -eq 1 ] && return 0

  # cli2 discovers the config from the target, which is the one just installed.
  ( cd "$TARGET" && $bin --fix >/dev/null 2>&1 ) || true

  # Whatever survives --fix is structural: multiple H1s, missing image alt text,
  # duplicate headings. Those cannot be rewritten automatically, and in a repo
  # whose pages are markdown they are usually not documentation at all — they are
  # content, and linting content as prose is the mistake.
  #
  # Say so here rather than letting the operator meet it as a wall of errors from
  # their own pre-commit hook, which is how fairways-gen2-website failed: 108
  # violations across converted CMS pages, none of them about the sync.
  local residue dirs
  residue="$( cd "$TARGET" && $bin 2>&1 | grep -cE ' error ' || true )"
  [ "${residue:-0}" -gt 0 ] 2>/dev/null || return 0

  # `|| true` is load-bearing: pipefail makes the whole substitution fail because
  # markdownlint-cli2 exits non-zero when it finds violations — which is exactly
  # the case this branch handles.
  dirs="$( cd "$TARGET" && $bin 2>&1 | grep -oE '^[^:]+\.md' |
    sed 's#/[^/]*$##' | sort | uniq -c | sort -rn | head -3 |
    awk '{ printf "             %s (%s)\n", $2, $1 }' || true )"

  echo "  NOTE: $residue markdown violation(s) remain that --fix cannot repair." >&2
  echo "        Mostly in:" >&2
  printf '%s\n' "$dirs" >&2
  echo "        If those files are page content rather than documentation, exempt the" >&2
  echo "        directory instead of rewriting it — drop a .markdownlint-cli2.jsonc beside" >&2
  echo "        the content with the offending rules set to false. The kit never writes" >&2
  echo "        into subdirectories, so that survives every future sync." >&2
}

write_manifest() {         # .agent-kit.json — the machine-readable record of this install
  # One fact, one home. Before this, "which kit version is this repo on?" lived in
  # the KIT:START marker, in AGENTS.md frontmatter, and frozen at birth in TODO.md,
  # CLAUDE.md and private/project_log.md — five places, and in most consumers no
  # two agreed. Only the marker was ever refreshed, and it is a version string
  # embedded in prose that a regex has to pick out.
  #
  # The tag, not `git describe`. `git describe` moves on every commit to the kit,
  # so every consumer is "behind" within minutes of any push, including a README
  # typo. Comparing tags makes drift mean a release actually happened.
  local out="$TARGET/.agent-kit.json" tag files installed_at prev_at tmp new
  installed_at="$(date +%Y-%m-%d)"
  tag="${KIT_VERSION%%-*}"

  act "manifest: .agent-kit.json (installed $tag, ref $KIT_VERSION)"
  [ "$DRY" -eq 1 ] && return 0

  # Recorded per file: what the kit wrote, and the hash of what is on disk now.
  # A stamp says what a file claims to be; a hash says what it is, which is what
  # catches a partial sync, a bad merge, or a file restored from an old branch.
  files=""
  while IFS="$TAB" read -r beh path tmpl group; do
    case "$beh" in ''|'#'*) continue ;; esac
    case "$beh" in overwrite|overwrite-or-suffix) ;; *) continue ;; esac
    local real="$path"
    [ "$beh" = "overwrite-or-suffix" ] && [ -f "$TARGET/$(suffixed_path "$path")" ] && real="$(suffixed_path "$path")"
    [ -f "$TARGET/$real" ] || continue
    local sha
    sha="$(shasum -a 256 "$TARGET/$real" 2>/dev/null | cut -d' ' -f1)"
    [ -n "$files" ] && files="$files,"
    files="$files
    \"$real\": { \"behavior\": \"$beh\", \"sha256\": \"$sha\" }"
  done <"$SRC/kit-files.tsv"

  # Both scratch files live outside the target, so an interrupted run can never
  # leave a stray file for git add -A to sweep into a sync commit.
  new="$(mktemp "${TMPDIR:-/tmp}/kitmanifest.XXXXXX")"
  cat >"$new" <<JSON
{
  "schema": 1,
  "source": "https://github.com/jwilleke/mjs-project-template",
  "installed": "$tag",
  "installed_ref": "$KIT_VERSION",
  "installed_at": "$installed_at",
  "files": {$files
  }
}
JSON

  # installed_at records when the kit last actually changed this repo, not when
  # the sync last ran. Stamping today's date on every run made a re-run on a
  # later day differ from the committed manifest by that one line, and kit-sync
  # opened a no-op "chore(kit): sync" PR for it (mjs-ha #160, mj-infra-flux #329).
  # When the new manifest matches the existing one apart from installed_at, keep
  # the existing file byte for byte, date included.
  if [ -f "$out" ]; then
    prev_at="$(sed -n 's/^  "installed_at": "\([^"]*\)",\{0,1\}$/\1/p' "$out" | head -1)"
    if [ -n "$prev_at" ]; then
      tmp="$(mktemp "${TMPDIR:-/tmp}/kitmanifest.XXXXXX")"
      sed "s/^  \"installed_at\": \"[^\"]*\",\{0,1\}$/  \"installed_at\": \"$prev_at\",/" "$new" >"$tmp"
      if cmp -s "$tmp" "$out"; then
        rm -f "$tmp" "$new"
        return 0
      fi
      rm -f "$tmp"
    fi
  fi
  # mktemp creates the scratch file 0600; the manifest is an ordinary tracked
  # file and must land with the usual 0644 that writing it directly gave it.
  chmod 644 "$new"
  mv "$new" "$out"
}

apply_group() {            # apply every kit-files.tsv row in group $1, in file order
  local want="$1" manifest="$SRC/kit-files.tsv" beh path tmpl group
  if [ ! -f "$manifest" ]; then
    echo "kit-files.tsv missing from the kit: $manifest" >&2
    exit 2
  fi
  # Tab is IFS whitespace, so consecutive tabs would collapse — every row carries
  # all four columns, with `-` standing in for an absent template.
  while IFS="$TAB" read -r beh path tmpl group; do
    case "$beh" in ''|'#'*) continue ;; esac
    [ "$group" = "$want" ] || continue
    case "$beh" in
      overwrite)                overwrite "$path" ;;
      overwrite-or-suffix)      overwrite_or_suffix "$path" ;;
      overwrite-template)       overwrite_template "$path" "$tmpl" ;;
      seed)                     seed "$path" ;;
      create-if-absent)         create_if_absent "$path" "$tmpl" ;;
      create-if-absent-stamped) create_if_absent_stamped "$path" "$tmpl" ;;
      managed-block)            : ;;   # ensure_agents_block handles this one
      *) echo "unknown behavior in kit-files.tsv: $beh ($path)" >&2; exit 2 ;;
    esac
  done <"$manifest"
}

stamped_kit_version() {    # the kit version recorded in the target's AGENTS.md marker
  local d="$TARGET/AGENTS.md"
  [ -f "$d" ] || return 0
  sed -n "s/.*$START_PREFIX \([^ ]*\).*/\1/p" "$d" | head -1
}

kit_ref_of() {             # a git ref for a stamped version: v1.0.0-57-gc4b69c8 or a bare sha
  case "$1" in
    *-g*) printf '%s' "${1##*-g}" ;;
    *)    printf '%s' "$1" ;;
  esac
}

warn_local_file_edits() {  # say what overwriting an `overwrite` file is about to destroy
  local rel="$1" s="${2:-$SRC/$1}" d="$TARGET/$1"
  local stamped ref prev lost
  [ -f "$d" ] || return 0

  stamped="$(stamped_kit_version)"
  [ -n "$stamped" ] || return 0
  ref="$(kit_ref_of "$stamped")"

  prev="$(mktemp "${TMPDIR:-/tmp}/kitfile.XXXXXX")"
  lost="$(mktemp "${TMPDIR:-/tmp}/kitlost.XXXXXX")"

  # Same test as the managed block: differing from the version this repo was
  # synced at is a local edit; differing from the incoming file is an upgrade.
  if git -C "$SRC" show "$ref:$rel" >"$prev" 2>/dev/null; then
    if cmp -s "$d" "$prev"; then rm -f "$prev" "$lost"; return 0; fi
  else
    rm -f "$prev" "$lost"; return 0      # cannot tell an edit from an upgrade — stay quiet
  fi

  grep -Fxv -f "$s" "$d" | grep -v '^[[:space:]]*$' >"$lost" || true
  if [ -s "$lost" ]; then
    echo "  WARNING: $rel was edited locally since kit $stamped, and is overwritten wholesale." >&2
    echo "           These lines are NOT in the incoming version and will be lost:" >&2
    sed 's/^/             /' "$lost" >&2
    echo "           Generic rules belong upstream in the kit. Repo-specific notes belong in" >&2
    echo "           ${rel%.md}.local.md, which the kit never touches." >&2
  fi

  rm -f "$prev" "$lost"
}

managed_block_of() {       # print the KIT-managed block of $1, markers excluded
  awk '/<!-- KIT:START/{f=1;next} /<!-- KIT:END/{f=0} f' "$1"
}

warn_local_block_edits() { # say what a managed-block rewrite is about to destroy
  local d="$TARGET/AGENTS.md" b="$SRC/templates/agents-boilerplate.md"
  local stamped sha cur prev lost status
  [ -f "$d" ] || return 0
  grep -qF "$START_PREFIX" "$d" || return 0

  cur="$(mktemp "${TMPDIR:-/tmp}/kitblock.XXXXXX")"
  prev="$(mktemp "${TMPDIR:-/tmp}/kitprev.XXXXXX")"
  lost="$(mktemp "${TMPDIR:-/tmp}/kitlost.XXXXXX")"
  managed_block_of "$d" >"$cur"

  # Identical to what is about to be written: nothing can be lost.
  if cmp -s "$cur" "$b"; then rm -f "$cur" "$prev" "$lost"; return 0; fi

  # Compare against the boilerplate of the kit version this repo was stamped
  # with. Differing from THAT is a local edit; differing from the incoming
  # boilerplate is just an upgrade.
  stamped="$(stamped_kit_version)"
  sha="$(kit_ref_of "$stamped")"
  status="unknown"
  if [ -n "$sha" ] &&
     git -C "$SRC" show "$sha:templates/agents-boilerplate.md" >"$prev" 2>/dev/null; then
    if cmp -s "$cur" "$prev"; then status="clean"; else status="edited"; fi
  fi

  case "$status" in
    clean) rm -f "$cur" "$prev" "$lost"; return 0 ;;
    edited)
      echo "  WARNING: AGENTS.md managed block was edited locally since kit $stamped." >&2 ;;
    unknown)
      echo "  WARNING: AGENTS.md managed block differs from the incoming boilerplate," >&2
      echo "           and kit $stamped could not be resolved to compare against." >&2 ;;
  esac

  # Lines present locally but absent from the incoming boilerplate are exactly
  # what the rewrite drops.
  grep -Fxv -f "$b" "$cur" | grep -v '^[[:space:]]*$' >"$lost" || true
  if [ -s "$lost" ]; then
    echo "           These lines are NOT in the new boilerplate and will be lost:" >&2
    sed 's/^/             /' "$lost" >&2
  else
    echo "           No lines are lost — the local copy only reorders or trims." >&2
  fi
  echo "           Re-add anything you need BELOW the KIT:END marker, or raise it upstream." >&2

  rm -f "$cur" "$prev" "$lost"
}

ensure_agents_block() {    # managed boilerplate block in AGENTS.md
  local d="$TARGET/AGENTS.md" b="$SRC/templates/agents-boilerplate.md"
  if [ ! -f "$d" ]; then
    act "create: AGENTS.md (frontmatter + managed block + repo stub)"
    if [ "$DRY" -eq 0 ]; then
      local fm="$SRC/templates/agents-frontmatter.md.tmpl"
      { sed -e "s/YYYY-MM-DD/$(date +%Y-%m-%d)/" -e "s/KIT-VERSION/$KIT_VERSION/" "$fm"; printf '\n%s\n' "$START"; cat "$b"; printf '%s\n\n' "$END"; cat "$SRC/templates/agents-stub.md"; } >"$d"
    fi
    return
  fi
  if grep -qF "$START_PREFIX" "$d"; then
    # Warn BEFORE the rewrite, and in dry-run too — the point is to see it coming.
    warn_local_block_edits
    act "update AGENTS.md managed block (your content below KIT:END preserved)"
    if [ "$DRY" -eq 0 ]; then
      awk -v prefix="$START_PREFIX" -v start="$START" -v end="$END" -v bf="$b" '
        BEGIN { while ((getline l < bf) > 0) blk = blk l "\n" }
        substr($0, 1, length(prefix)) == prefix { print start; printf "%s", blk; skip = 1; next }
        $0 == end   { print; skip = 0; next }
        !skip       { print }
      ' "$d" >"$d.kit.tmp" && mv "$d.kit.tmp" "$d"
    fi
    return
  fi
  # no markers yet — insert the block, AFTER YAML frontmatter if the file has one
  if head -1 "$d" | grep -qx -- '---'; then
    act "insert AGENTS.md managed block (after frontmatter; existing content preserved)"
    if [ "$DRY" -eq 0 ]; then
      { printf '%s\n' "$START"; cat "$b"; printf '%s\n' "$END"; } >"$d.block.tmp"
      awk -v bf="$d.block.tmp" '
        BEGIN { while ((getline l < bf) > 0) blk = blk l "\n" }
        { print }
        /^---$/ { c++; if (c == 2 && !done) { printf "\n%s", blk; done = 1 } }
      ' "$d" >"$d.kit.tmp" && mv "$d.kit.tmp" "$d"
      rm -f "$d.block.tmp"
    fi
  else
    act "prepend AGENTS.md managed block (existing content preserved below)"
    if [ "$DRY" -eq 0 ]; then
      { printf '%s\n' "$START"; cat "$b"; printf '%s\n\n' "$END"; cat "$d"; } >"$d.kit.tmp" && mv "$d.kit.tmp" "$d"
    fi
  fi
}

RETIRE_REMOVED=0

remove_path() {            # delete REL from TARGET, staging it when tracked
  local rel="$1" old="$TARGET/$1"
  [ -f "$old" ] || return 1
  if [ "$DRY" -eq 0 ]; then
    # -f because a file that is staged but not yet committed differs from HEAD,
    # and plain `git rm` refuses that rather than deleting it. Falling back to a
    # plain rm keeps the deletion happening even where git will not stage it.
    if git -C "$TARGET" ls-files --error-unmatch "$rel" >/dev/null 2>&1; then
      git -C "$TARGET" rm -q -f "$rel" 2>/dev/null || rm -f "$old"
    else
      rm -f "$old"
    fi
    # Report what happened, not what was attempted: a caller that prints
    # "removed" over a file still on disk is worse than no message at all.
    [ -f "$old" ] && return 1
  fi
  RETIRE_REMOVED=$((RETIRE_REMOVED + 1))
  return 0
}

retire_managed_files() {   # --retire: remove what the kit owns, and only that
  # Driven from kit-files.tsv so this cannot disagree with what the installer
  # writes. Only the behaviors where the kit owns the CONTENT are removed:
  #   overwrite / overwrite-template  the kit rewrites these every sync
  #   overwrite-or-suffix             see below — the repo may own the plain name
  # create-if-absent* and seed files are the repo's own once written, and #66 is
  # explicit that they stay: CLAUDE.md, private/project_log.md, the issue
  # templates, markdown-lint.yml, .vscode/extensions.json. (TODO.md is handled by
  # retire_todo: the kit no longer ships it.)
  local manifest="$SRC/kit-files.tsv" beh path tmpl group alt
  while IFS="$TAB" read -r beh path tmpl group; do
    case "$beh" in ''|'#'*) continue ;; esac
    case "$beh" in
      overwrite|overwrite-template)
        if remove_path "$path"; then act "remove kit-owned: $path"; fi
        ;;
      overwrite-or-suffix)
        # If the suffixed copy exists, THAT is the kit's file here and the plain
        # name is the repo's own command — removing it would clobber the very
        # file overwrite-or-suffix exists to protect.
        alt="$(suffixed_path "$path")"
        if [ -f "$TARGET/$alt" ]; then
          if remove_path "$alt"; then act "remove kit-owned: $alt (your $path is untouched)"; fi
        else
          if remove_path "$path"; then act "remove kit-owned: $path"; fi
        fi
        ;;
    esac
  done <"$manifest"
}

retire_agents_block() {    # --retire: drop the managed block, keep the repo's own AGENTS.md
  local d="$TARGET/AGENTS.md"
  [ -f "$d" ] || return 0
  grep -qF "$START_PREFIX" "$d" || return 0

  act "remove AGENTS.md managed block (everything below KIT:END preserved)"
  RETIRE_REMOVED=$((RETIRE_REMOVED + 1))
  [ "$DRY" -eq 1 ] && return 0

  # Drop START..END inclusive. If the block sat between two blank lines, one of
  # them would be left doubled at the seam — MD012 in the repo's own lint run.
  awk -v prefix="$START_PREFIX" -v end="$END" '
    substr($0, 1, length(prefix)) == prefix { skip = 1; next }
    skip && $0 == end { skip = 0; seam = 1; next }
    skip { next }
    seam && $0 == "" && lastblank { seam = 0; next }
    { seam = 0; lastblank = ($0 == ""); print }
  ' "$d" >"$d.kit.tmp" && mv "$d.kit.tmp" "$d"
}

retire_kit_stamp() {       # --retire: drop kit_version from AGENTS.md frontmatter
  # stamp_kit_version rewrites this line on every sync, so it is kit-maintained
  # state, not repo content — left behind it says a retired repo is still being
  # managed at a version it will never receive again. Only the leading
  # frontmatter is touched; a kit_version mentioned in the repo's own prose below
  # is theirs.
  local d="$TARGET/AGENTS.md"
  [ -f "$d" ] || return 0
  head -1 "$d" | grep -qx -- '---' || return 0
  grep -q '^kit_version:' "$d" || return 0

  act "remove AGENTS.md frontmatter: kit_version (this repo is no longer at a kit version)"
  RETIRE_REMOVED=$((RETIRE_REMOVED + 1))
  [ "$DRY" -eq 1 ] && return 0

  awk '
    /^---$/ { c++ }
    c == 1 && /^kit_version:/ { next }
    { print }
  ' "$d" >"$d.kit.tmp" && mv "$d.kit.tmp" "$d"
}

retire_manifest() {        # --retire: remove .agent-kit.json
  # Left in place, manifest-based discovery (#53) finds the repo again and
  # re-proposes it on every sweep — the exact loop #66 exists to break.
  if remove_path ".agent-kit.json"; then
    act "remove kit-owned: .agent-kit.json (discovery will not re-propose this repo)"
  fi
}

retire_consumer() {        # --retire: stop this repo receiving the kit (#66)
  # Removing the workflow is the whole of the behaviour change. kit-sync.yml lives
  # INSIDE the consumer and fires on push, so it is the only thing that decides
  # whether a repo still receives the kit; downstream-repos.json only steers
  # operator-driven sweeps and has no authority over it. Everything else the kit
  # owns is inert once the workflow is gone.
  local rel=".github/workflows/kit-sync.yml"
  local old="$TARGET/$rel"

  if [ ! -f "$old" ]; then
    echo "  $rel is not present — this repo already receives nothing."
  else
    if remove_path "$rel"; then act "remove: $rel (this repo will no longer receive the kit)"; fi
  fi
}

# --- run --------------------------------------------------------------------

warn_target_behind_remote() {  # never assume the target checkout is current
  # --pr branches from origin/<default> and is unaffected. Plain mode writes
  # into whatever is on disk, so a stale clone gets a sync applied on top of an
  # old tree and committed as though it were current. A local mjs-ha 122 commits
  # behind origin is what prompted this.
  [ "$PR" -eq 1 ] && return 0
  git -C "$TARGET" rev-parse --git-dir >/dev/null 2>&1 || return 0

  local upstream behind
  upstream="$(git -C "$TARGET" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
  [ -n "$upstream" ] || return 0
  behind="$(git -C "$TARGET" rev-list --count "HEAD..$upstream" 2>/dev/null || echo 0)"
  [ "$behind" -gt 0 ] 2>/dev/null || return 0

  echo "  WARNING: this checkout is $behind commit(s) behind $upstream." >&2
  echo "           The kit would be applied on top of a stale tree and committed as if current." >&2
  echo "           Pull first, or use --pr, which branches from the remote instead." >&2
  echo >&2
}

actions_may_open_prs() {  # prints true / false / unknown — never fails the run
  # #79: "Allow GitHub Actions to create and approve pull requests". With it off,
  # kit-sync.yml pushes a branch and files an issue on every sync instead of
  # opening its PR, and nothing else reports it — mjs-network had it off,
  # silently, after opening sync PRs fine in the past. Only here can we read it:
  # the endpoint needs repo-admin scope, which the operator's gh token has and
  # the workflow's GITHUB_TOKEN never does. So a non-200 (no gh, no remote, a
  # 403) is "unknown", not "off": say what we could not read, never guess.
  local v=""
  if command -v gh >/dev/null 2>&1; then
    v="$(cd "$TARGET" && gh api "repos/{owner}/{repo}/actions/permissions/workflow" \
           --jq '.can_approve_pull_request_reviews' 2>/dev/null || true)"
  fi
  case "$v" in true|false) echo "$v" ;; *) echo unknown ;; esac
}

if [ "$RETIRE" -eq 1 ]; then
  # The kit source repo owns kit-sync.yml as a product, not as a consumer of it.
  if [ "$SRC" = "$TARGET" ]; then
    echo "--retire refuses to run against the kit source repo itself: $SRC" >&2
    exit 2
  fi

  echo "Retiring consumer"
  echo "  repo: $TARGET"
  [ "$DRY" -eq 1 ] && echo "  MODE: dry-run — no changes will be written"
  echo

  warn_target_behind_remote

  echo "Stop receiving the kit:"
  retire_consumer
  echo

  echo "Remove what the kit owns (your own files are left alone):"
  RETIRE_REMOVED=0
  retire_managed_files
  retire_agents_block
  retire_kit_stamp
  retire_manifest
  retire_todo
  if [ "$RETIRE_REMOVED" -eq 0 ]; then echo "  nothing left to remove — the kit owns no files here"; fi
  echo

  echo "Done."
  echo "Next:"
  echo "  - review the deletions, then commit and push them — the workflow keeps"
  echo "    running until its removal lands"
  echo "  - remove the repo from downstream-repos.json in mjs-project-template"
  echo "  - kept on purpose: CLAUDE.md, private/project_log.md, the issue templates,"
  echo "    markdown-lint.yml and .vscode/extensions.json are yours once written, and"
  echo "    AGENTS.md keeps everything that was below KIT:END"
  if [ "$DRY" -eq 1 ]; then echo "  (re-run without --dry-run to apply the changes above)"; fi
  exit 0
fi

echo "Installing agent kit"
echo "  from: $SRC"
echo "  into: $TARGET"
[ "$DRY" -eq 1 ] && echo "  MODE: dry-run — no changes will be written"
echo

warn_target_behind_remote

if [ "$PR" -eq 1 ]; then
  pr_preflight
  pr_begin
fi

echo "Canonical tool files (overwrite):"
apply_group canonical
echo

echo "Merges & migrations (run before create-if-absent so existing logs migrate):"
ensure_gitignore
unignore_claude
migrate_log
supersede_markdownlint
retire_deprecated
retire_todo
echo

echo "Project docs (create-if-absent / managed):"
ensure_agents_block
stamp_kit_version
warn_duplicate_headings
apply_group docs
echo

echo "VS Code (create-if-absent — keeps your customizations):"
apply_group vscode
echo

echo "GitHub workflows (create-if-absent — keeps your customizations):"
apply_group workflows
enable_markdown_dispatch
retire_deprecated
echo

echo "GitHub templates (create-if-absent — keeps your customizations):"
apply_group templates
echo

echo "Markdown (conform the repo to the rules this sync installs):"
warn_markdownlintignore
fix_markdown
echo

echo "Manifest (written last, so it records what actually landed):"
write_manifest
echo

if [ "$PR" -eq 1 ]; then
  pr_finish
  echo
fi

echo "Done."
echo "Next:"
echo "  - utility/sync-labels.sh            # apply the standard GitHub labels to this repo"
case "$(actions_may_open_prs)" in
  true)
    echo "  - (checked) Actions may create pull requests here, so kit-sync.yml can open its PR" ;;
  false)
    echo "  WARNING: this repo does NOT allow GitHub Actions to create pull requests." >&2
    echo "           Every kit sync will push its branch and file an issue instead of a PR." >&2
    echo "  - Settings > Actions > General > Workflow permissions:"
    echo "      tick 'Allow GitHub Actions to create and approve pull requests'."
    echo "      No 'permissions:' block in the workflow can grant it." ;;
  *)
    echo "  - Settings > Actions > General > Workflow permissions (could not read it from here):"
    echo "      tick 'Allow GitHub Actions to create and approve pull requests'."
    echo "      kit-sync.yml cannot open its PR without it, and no 'permissions:' block"
    echo "      in the workflow can grant it. Without it the sync still pushes its"
    echo "      branch and files an issue with the compare link, rather than failing." ;;
esac
echo "  - /pstatus                          # rank open work and recommend the next step"
if [ "$PR" -eq 0 ]; then
  echo "  - review the changes above, then commit them on a feature branch"
  echo "    (or re-run with --pr to branch, push, and open the PR for you)"
fi
if [ "$DRY" -eq 1 ]; then echo "  (re-run without --dry-run to apply the changes above)"; fi
exit 0
