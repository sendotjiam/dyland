<div align="center">

# Dyland

**A dynamic island for the MacBook notch.**<br>
Every AI coding agent running on your Mac, one glance away, with CPU and GPU load beside it.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Dependencies: 0](https://img.shields.io/badge/dependencies-0-32D74B)
![CPU under 1%](https://img.shields.io/badge/CPU-under%201%25-32D74B)
![Memory 15 MB](https://img.shields.io/badge/memory-15%20MB-32D74B)

<br>

<img src="docs/demo.gif" width="480" alt="Dyland opening on hover: six agent sessions with repository, branch, state and running time, above CPU and GPU readouts, then closing when the pointer leaves">

</div>

## What it does

<img src="docs/collapsed.png" width="265" alt="Dyland collapsed: a runner left of the notch, a state mark and session count right of it">

- **Collapsed**, it wraps the notch. Left of it, a runner that speeds up with CPU load. Right
  of it, the most urgent session state and the session count.
- **Open** (hover, or click to pin), it lists one row per session: repository, worktree or
  branch, state and running time, above CPU and GPU readouts with a minute of history.
- **Click a row** to open that worktree in Orca, or to bring forward the app the agent runs in.
- **Light.** Under 1% CPU and about 15 MB of memory while collapsed, no dependencies, and no
  work at all while the notched display is asleep or absent.

Works with Claude Code, Codex, Orca, gemini, opencode, aider and cursor-agent. It appears only
on a display with a notch.

## Install

Download `Dyland.app.zip` from the [latest release](https://github.com/sendotjiam/dyland/releases/latest),
unzip it and move `Dyland.app` to Applications. It needs a Mac with a notch (Apple silicon) and macOS 14 or later.

The app is not notarised, so macOS blocks the first launch. Clear the download flag once, then open it:

```sh
xattr -dr com.apple.quarantine /Applications/Dyland.app
open /Applications/Dyland.app
```

## Build from source

Requires macOS 14 or later and the Swift toolchain (Xcode).

```sh
swift run Dyland              # start the island
swift run Dyland --expanded   # start with the card pinned open
swift run Dyland --demo       # show made-up sessions (used for the recording above)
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
