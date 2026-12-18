---
title: TODO
description: Priority bands for mjs-project-template.
last_updated: "2026-12-18"
---

# TODO

<!-- RESUME:START -->
## ▶ Resume here — 2026-10-23

- Last worked on: v1.15.0 (GitGuardian seed #106, CLAUDE.md pointer #105, markdown-it/vitest fixes), synced to all 16 downstream repos; *.localhost loopback allowlist fix (b6389e1)
- Branch / state: master, clean, pushed
- Running / in-flight: none — no open PRs here or kit-sync PRs downstream; CI green
- Parked / half-done: none
- Next steps:
  - Operator: rotate the ESPHome API key + OTA/AP passwords on the grow-tent and grow-nutrient-tank devices (new values in local secrets.yaml, re-flash); old values are in git history, grow-tent is public
  - Operator: delete ~/.npmrc.bak-2026-10-23 (holds the dead npm token)
  - Kit-wide delivery stays manual (#70 option A): after each release, install-kit.sh --pr over downstream-repos.json, then merge green PRs one at a time
- Blockers / significant notes: #100 (braces) deferred until upstream patches. Auto-mode classifier blocks cross-repo pushes/merges unless Jim directly says to run them; batch merges/closes are refused, single ones pass. Standing: no issue template changes beyond #94; never commit private/.
<!-- RESUME:END -->

<!-- KIT:START — managed by mjs-project-template; add your own sections below KIT:END -->

## 🔴 P0 — Security & Critical

*None.*

## 🟣 Epics

- [#120](https://github.com/jwilleke/mjs-project-template/issues/120) — [EPIC] Move to GitHub Projects workflow

## 🟠 P1

- [#127](https://github.com/jwilleke/mjs-project-template/issues/127) — [FEATURE] Branch protection and PR template for peer verification
- [#125](https://github.com/jwilleke/mjs-project-template/issues/125) — [FEATURE] /work-alone: skip every state label, label and move on when stuck
- [#124](https://github.com/jwilleke/mjs-project-template/issues/124) — [FEATURE] Write docs/workflow.md and the AGENTS.md workflow section
- [#123](https://github.com/jwilleke/mjs-project-template/issues/123) — [FEATURE] Create the Project: fields, built-in workflows, views
- [#122](https://github.com/jwilleke/mjs-project-template/issues/122) — [FEATURE] GitHub Action: sync labels to Project Priority and Status fields
- [#121](https://github.com/jwilleke/mjs-project-template/issues/121) — [FEATURE] Labels: rename to match Status columns, add in-progress, drop needs-triage

## 🟡 P2

- [#126](https://github.com/jwilleke/mjs-project-template/issues/126) — [FEATURE] Retire /pstatus

## 🔵 Needs verify

*None.*

## ⏸ Deferred

- [#100](https://github.com/jwilleke/mjs-project-template/issues/100) — [SECURITY] braces — stack-exhaustion DoS through deeply nested patterns

## ❓ Needs triage

- [#114](https://github.com/jwilleke/mjs-project-template/issues/114) — kit-sync.yml template still pins actions/checkout@v4

<!-- KIT:END -->
