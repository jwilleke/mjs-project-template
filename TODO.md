---
title: TODO
description: Priority bands for mjs-project-template.
last_updated: "2026-10-23"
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

*None.*

## 🟠 P1

*None.*

## 🟡 P2

*None.*

## 🔵 In review

*None.*

## ⏸ Deferred

- [#100](https://github.com/jwilleke/mjs-project-template/issues/100) — [SECURITY] braces — stack-exhaustion DoS through deeply nested patterns

## ❓ Needs triage

*None.*

<!-- KIT:END -->
