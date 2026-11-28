# Tachi

<p align="center">
  <img src="eacc-panel/Resources/AppIcon-1024.png" alt="Tachi app icon" width="200">
</p>

<p align="center">
  <strong>Stay in Vibe Coding flow. Delegate everything else to Tachi.</strong>
</p>

<p align="center">
  <a href="https://github.com/seasonsolt/tachi/releases/latest">Download</a>
  ·
  <a href="#what-tachi-does">Features</a>
  ·
  <a href="#delegation-skills--safety-tiers">Delegation</a>
  ·
  <a href="#private-by-design">Privacy</a>
  ·
  <a href="#install">Install</a>
</p>

Tachi is a native macOS coding companion and local-first delegation co-pilot for developers running multiple AI coding agents at once — **Antigravity (`agy`)**, **Claude Code**, **Codex**, **OpenCode**, and more.

It watches your active sessions without getting in the way, alerts you only when an agent is blocked or looping on errors, and lets you fire off side quests from anywhere via **`⌥Space`** (or by clicking / dropping files onto the floating pet) using the local CLIs you already have logged in — no extra account, no API keys required.

<p align="center">
  <img src="docs/assets/tachi-panel.png" width="360" alt="Tachi menu bar control center">
</p>

## Supported tools

Tachi discovers active sessions directly from the local files these tools already write — zero configuration:

| Tool | Local source |
| --- | --- |
| Antigravity (`agy` CLI & app) | `~/.gemini/antigravity-cli/conversation_summaries.db` (+ `history.jsonl` fallback) |
| Claude Code | `~/.claude` session transcripts & PID registry |
| Codex & ChatGPT app | `~/.codex` sessions + `app-server` quota |
| OpenCode | local session database |
| Claude Design | Claude desktop app |
| Pencil | running app |

## What Tachi Does

- **Active Sentinel & Smart Jump.** Detects when an agent is waiting for tool approval, asking a clarifying question, or stuck in a repeated error loop — not just whether a process is alive. Clicking any session jumps straight to its app, and focuses the exact **iTerm2** or **Terminal.app** tab by TTY / project name.
- **Global Quick Delegate (`⌥Space`).** A Spotlight-style floating command bar (hotkey customizable in Preferences) plus click-to-delegate and drag-and-drop on the floating pet. Auto-anchors to your active project, supports optional on-device voice dictation, and returns keyboard focus to your editor the instant you press Return or Esc.
- **Persistent Completed Inbox & Local Memory.** Finished sessions and background delegations stay in `~/.eacc/inbox.json` with diff stats, inline expandable details, and 1-click actions (`Wrap`, `Retry`, `Merge Branch`, `Confirm Commit`, `Copy PR`), while automatically logging to `~/.eacc/memory/daily/YYYY-MM-DD.md`.
- **Native Flow Shield.** Built-in 25 / 50 / 90-minute focus timer (also controllable via `/focus 50` or `/focus stop`), procedural `AVAudioEngine` ambient soundscapes (**Warm Rain** & **A-Minor Drone**, zero bundled audio assets), calm batching of routine notifications during focus blocks, and optional Apple Shortcuts sync (`Tachi Focus On` / `Tachi Focus Off`).
- **Usage, Quota & Budget Autopilot.** Local incremental Claude Code spend & per-model breakdown (cached by `(path, mtime, size)`), Codex 5h/7d quota & reset credits, proactive guardrails for daily budget caps / 5-minute runaway spend spikes / low Codex quota, and a 1-click **Daily Vibe Digest** Markdown report.
- **Four themes, floating pet & optional second-monitor altar.** Choose from **Laughing Man** (`cyber`), **Digital Rain** (`matrix`), **Folded Signal** (`amber`), and **Monolith** (`void`). Hover the pet for a crisp obsidian/alabaster live list; drag it anywhere (position persists across restarts); optionally mirror sessions, tokens/sec, and focus state onto [`eacc-screen`](eacc-screen) over `ws://127.0.0.1:3666`.

<p align="center">
  <img src="docs/assets/tachi-companion.png" width="320" alt="The Tachi desktop companion floating over the workspace">
</p>

## Delegation Skills & Safety Tiers

Delegations run through your local logged-in CLI (**default: `agy`**, with automatic discovery and per-task switching for `claude` and `codex`):

| Skill | Shortcuts / Examples | Safety tier |
| --- | --- | --- |
| **Capture Idea** | `/todo`, `/idea`, *"记一下…"* | **Tier 0 · Instant local** — writes straight to Inbox & daily Markdown log. |
| **Sidekick Research** | `/research`, `/ask`, drop error logs/URLs | **Tier 0 · Read-only** — runs in `plan` / `read-only` mode; never edits files or pollutes your main session. |
| **Background Dispatch** | `/dispatch`, `/fix`, *"后台修…"* | **Tier 1 · Isolated worktree** — creates `~/.eacc/worktrees/` on branch `tachi/<slug>-<id>`; never touches `HEAD` or commits. Merge or discard in 1 click from Inbox. |
| **Housekeeping** | `/wrap`, `/pr`, `/commit`, or **Wrap** button | **Tier 2 · Draft-only** — inspects `git status`/`diff` read-only and drafts Commit + PR copy; only commits after explicit **Confirm Commit**. |
| **Build & CI Watcher** | `/watch swift build`, `/ci`, *"盯一下 CI"* | **Tier 0 · Watcher** — monitors local commands or GitHub Actions via `gh`; silent on green, auto-diagnoses failures with a 1-click link. |

## Private by Design

<p align="center">
  <img src="docs/assets/tachi-local-flow.svg" width="620" alt="Local session traces flow into Tachi and stay on your Mac">
</p>

- **Local-first by default.** Session tracking, Claude usage, Completed Inbox (`~/.eacc/inbox.json`), delegation logs (`~/.eacc/delegations/`), and daily memory (`~/.eacc/memory/daily/`) stay 100% on your Mac. No account and no telemetry.
- **Zero extra API keys.** Background tasks reuse the local `agy`, `claude`, or `codex` CLI you are already authenticated with.
- **Explicit network & permission boundaries.** The optional Codex Reset Credits check can be toggled off in Preferences (`Fetch Codex Reset Credits`). Speech/Microphone permissions are never requested unless you click the microphone button in Quick Delegate.
- **Loopback-only bridge.** The WebSocket server for `eacc-screen` binds to localhost (`3666`).
- **Native SwiftUI app.** Free, open source, requires macOS 14 (Sonoma) or later.

## Install

### Build from source (recommended for v2.0)

```bash
cd eacc-panel
./build.sh
open /Applications/Tachi.app
```

> Pass `--no-install` to build `eacc-panel/Tachi.app` without copying to `/Applications`. Set `CODESIGN_IDENTITY` (and optionally `NOTARY_PROFILE`) for Developer ID Hardened Runtime signing & notarization.

### Prebuilt release

**[⬇ Download the latest release](https://github.com/seasonsolt/tachi/releases/latest)**

1. Open `Tachi-<version>.dmg` and drag **Tachi.app** onto **Applications**.
2. Because community builds are ad-hoc signed, clear the download quarantine once before first launch:

```bash
xattr -dr com.apple.quarantine /Applications/Tachi.app
```

Then launch Tachi — press `⌥Space` anywhere or click the menu bar icon to start.

## For Builders

This repository is a monorepo:

- [`eacc-panel`](eacc-panel) — Native macOS SwiftUI / SwiftPM app (**Tachi**, primary product).
- [`eacc-screen`](eacc-screen) — Optional second-monitor ambient web altar & CLI (`pnpm` TypeScript monorepo).
- [`docs/PRD-v2.md`](docs/PRD-v2.md) — Tachi v2.0 product requirements, safety tiers, and roadmap.
- [`AGENTS.md`](AGENTS.md) & [`CONTEXT.md`](CONTEXT.md) — Architecture conventions, build/test commands, and visual design glossary.
