<div align="center">

<img src="docs/icon.png" width="112" alt="">

# Tiny Crew

**A dynamic island for the MacBook notch.**<br>
Every AI coding agent running on your Mac, one glance away, with CPU and GPU load beside it.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Dependencies: 0](https://img.shields.io/badge/dependencies-0-32D74B)
![CPU under 1%](https://img.shields.io/badge/CPU-under%201%25-32D74B)
![Memory 15 MB](https://img.shields.io/badge/memory-15%20MB-32D74B)

<br>

<img src="docs/demo.gif" width="480" alt="Tiny Crew opening from the notch: five agent sessions, each with its own creature, repository, branch, state and running time, above local ports and CPU and GPU readouts, then closing">

</div>

## What it does

<img src="docs/collapsed.png" width="265" alt="Tiny Crew collapsed: a runner left of the notch, a state mark and session count right of it">

- **Collapsed**, it wraps the notch. Left of it, a runner that speeds up with CPU load. Right
  of it, the most urgent session state and the session count.
- **Open** (hover, or click to pin), it lists one row per session: repository, worktree or
  branch, state and running time, above CPU and GPU readouts with a minute of history.
- **The crew.** Each row has a small creature. The agent decides its colour and what it wears;
  the state decides what it does: types on a laptop while working, waves when it needs you,
  stands when live, naps when idle. With Reduce Motion on they hold still.

  <img src="docs/crew.png" width="640" alt="The crew: one creature per agent, shown working, needing input, live and idle">

- **Work left behind.** Each row says how many files are changed and how many commits are not
  pushed in that session's working tree: "3 changed", "2 ahead".
- **Alerts.** The right ear widens for about three seconds when an agent starts waiting on you,
  when one finishes after two minutes or more of work, when the charger goes in or out, and when
  the battery falls to 20% and 10%. A session waiting on you always keeps its mark.
- **Keep awake** (off by default). While an agent is working, and for two minutes after, the Mac
  does not go to sleep from being idle. The screen still turns off and closing the lid still
  sleeps it. On battery below 20% it lets the Mac sleep. A ring with a dot in the open card's
  header shows when it is holding.
- **Heat and memory.** Nothing is shown while the Mac is fine. When it starts throttling for heat
  or runs short of memory, an alert says so, and the open card's header shows "Hot" or "Memory"
  in amber for as long as it lasts.
- **Timer.** One countdown of 15, 25 or 45 minutes, started from the right-click menu. The open
  card shows the time left. The collapsed island shows it only when no session is running, as a
  ring and whole minutes. When it runs out it chimes and says "Timer done".
- **Local servers.** When a development server is listening on a port, the open card lists it
  (":3000") above the load readouts. Click one to open it in the browser.
- **Click a row** to open that worktree in Orca, or to bring forward the app the agent runs in.
- **Light.** Under 1% CPU and about 15 MB of memory while collapsed, no dependencies, and no
  work at all while the notched display is asleep or absent (with Keep Awake on, it still
  watches the sessions then, to know when to let the Mac sleep).

Works with Claude Code, Codex, Orca, gemini, opencode, aider and cursor-agent. It appears only
on a display with a notch.

**Not supported yet: the touch-screen MacBook Pro.** Apple's own Dynamic Island sits where Tiny Crew
draws, and Tiny Crew has not been tested there. It may cover Apple's island or not appear.

## Install

Download `TinyCrew.app.zip` from the [latest release](https://github.com/sendotjiam/tiny-crew/releases/latest),
unzip it and move `Tiny Crew.app` to Applications. It needs a Mac with a notch (Apple silicon) and macOS 14 or later.

The app is not notarised, so macOS blocks the first launch. Clear the download flag once, then open it:

```sh
xattr -dr com.apple.quarantine "/Applications/Tiny Crew.app"
open "/Applications/Tiny Crew.app"
```

## Build from source

Requires macOS 14 or later and the Swift toolchain (Xcode).

```sh
swift run TinyCrew              # start the island
swift run TinyCrew --expanded   # start with the card pinned open
swift run TinyCrew --demo       # show made-up sessions (used for the recording above)
swift run TinyCrew --peeks      # show every kind of alert once, four seconds apart
swift run TinyCrew --empty      # show no sessions, to see the island with nothing running
swift run TinyCrew --timer 25   # start with a 25 minute timer running
swift run TinyCrew --dump       # print the sessions and load once, then exit
swift test
```

Right-click the island for its menu: Show Alerts turns the alerts off and on, Keep Awake While Agents Work turns that on and off, Timer starts or cancels a countdown, and Quit Tiny Crew stops it.

To use it as an app that can start at login:

```sh
./scripts/bundle.sh           # builds "build/Tiny Crew.app"
open "build/Tiny Crew.app"
```

Then add `build/Tiny Crew.app` under System Settings > General > Login Items.

## What it reads

Everything is read locally. Nothing is sent anywhere, and no agent's configuration is changed.

| Source | Read from | Gives |
| :--- | :--- | :--- |
| Claude Code, including Claude.app's Code sessions | `~/.claude/sessions/<pid>.json`, and `~/Library/Application Support/orca/claude-profiles/*/home/sessions/` for Claude started by Orca | working or idle, directory, chat title |
| Codex | a running `codex` process, paired with its file under `~/.codex/sessions/` | working or idle, directory |
| Orca | `orca agent list --json`, every 30 s while collapsed | working, needs input or done, worktree, for any agent Orca hosts |
| gemini, opencode, aider, cursor-agent | the process table | that it is running, and its directory |
| Repository, branch, changed files and unpushed commits | `git rev-parse` and `git status` in the session's directory: once per directory, again when the card opens, and every 10 s while it stays open. `status` runs with `--no-optional-locks`, so it never takes the index lock from an agent | |
| Local server ports | each of your processes' listening TCP sockets (`libproc`), when the card opens and every 5 s while it stays open | ports 1024 to 49151 held by a process that was started in a folder |
| Heat and memory pressure | the system's thermal state and memory pressure notifications, no polling | the "Hot" and "Memory" warnings |
| Charger and battery level | the power system's notification (IOKit), no polling | the charger and low-battery alerts |
| CPU | `host_statistics` | whole-machine load |
| GPU | the graphics driver's `PerformanceStatistics` in the I/O Registry | utilisation; an undocumented key, shown as a dash if absent |

Limits:

- "Needs input" is known only for sessions Orca hosts.
- The last four agents report no state, so they show as Live.
- A session idle for over an hour is hidden, even if its process is still running (15 minutes
  for an Orca chat with no process). It comes back when you prompt it.
- Sessions inside GUI apps that Orca does not host (Antigravity, the Cursor IDE) are not shown.
- A click on an Orca session opens its worktree, not the specific chat inside it.
- An agent started through a wrapper script can take up to 30 s to appear.
- The "waiting on you" alert exists only for sessions Orca hosts, and can be up to 30 s late.
- "ahead" needs a branch with an upstream. A branch that was never pushed shows no count.
- The port list is a guess from the port number and the process's folder. A server on a port
  above 49151, or one started by launchd, is not listed.
- An alert can cover the menu bar icon nearest the notch for the three seconds it shows.

## States

| Mark | State | Meaning |
| :--- | :--- | :--- |
| amber diamond | Input | the agent is waiting on you |
| green disc | Working | mid-turn |
| grey bar | Live | running, state unknown |
| grey ring | Idle | waiting for a prompt |

## Layout

- `Sources/TinyCrewCore`: session discovery, merging, load sampling, layout and trigger logic. No AppKit; covered by `swift test`.
- `Sources/TinyCrew`: the panel, the SwiftUI views and the jump.
- `implementation_plan.md`: the design, the measurements and what is still unverified.
