# Dyland

A dynamic island for the MacBook notch. It shows every AI coding agent session running on
this Mac, takes you to one on click, and shows CPU and GPU load.

- **Collapsed:** a runner left of the notch that speeds up with CPU load; right of it, the
  most urgent session state and the session count.
- **Open** (hover, or click to pin): one row per session with its repository, worktree or
  branch, state and running time, above CPU and GPU readouts with a minute of history.
- **Click a row** to open that worktree in Orca, or to bring forward the app the agent runs in.

It appears only on a display with a notch, and does no work while that display is asleep or absent.

## Run

Requires macOS 14 or later and the Swift toolchain (Xcode).

```sh
swift run Dyland              # start the island
swift run Dyland --expanded   # start with the card pinned open
swift run Dyland --dump       # print the sessions and load once, then exit
swift test
```

Right-click the island and choose Quit Dyland to stop it.

To use it as an app that can start at login:

```sh
./scripts/bundle.sh           # builds build/Dyland.app
open build/Dyland.app
```

Then add `build/Dyland.app` under System Settings > General > Login Items.

## What it reads

Everything is read locally. Nothing is sent anywhere, and no agent's configuration is changed.

| Source | Read from | Gives |
| :--- | :--- | :--- |
| Claude Code, including Claude.app's Code sessions | `~/.claude/sessions/<pid>.json`, and `~/Library/Application Support/orca/claude-profiles/*/home/sessions/` for Claude started by Orca | working or idle, directory, chat title |
| Codex | a running `codex` process, paired with its file under `~/.codex/sessions/` | working or idle, directory |
| Orca | `orca agent list --json`, every 30 s while collapsed | working, needs input or done, worktree, for any agent Orca hosts |
| gemini, opencode, aider, cursor-agent | the process table | that it is running, and its directory |
| Repository and branch | `git` in the session's directory, once per directory | |
| CPU | `host_statistics` | whole-machine load |
| GPU | the graphics driver's `PerformanceStatistics` in the I/O Registry | utilisation; an undocumented key, shown as a dash if absent |

Limits:

- "Needs input" is known only for sessions Orca hosts.
- The last four agents report no state, so they show as Live.
- Sessions inside GUI apps that Orca does not host (Antigravity, the Cursor IDE) are not shown.
- A click on an Orca session opens its worktree, not the specific chat inside it.
- An agent started through a wrapper script can take up to 30 s to appear.

## States

| Mark | State | Meaning |
| :--- | :--- | :--- |
| amber diamond | Input | the agent is waiting on you |
| green disc | Working | mid-turn |
| grey bar | Live | running, state unknown |
| grey ring | Idle | waiting for a prompt |

## Layout

- `Sources/DylandCore`: session discovery, merging, load sampling, layout and trigger logic. No AppKit; covered by `swift test`.
- `Sources/Dyland`: the panel, the SwiftUI views and the jump.
- `implementation_plan.md`: the design, the measurements and what is still unverified.
