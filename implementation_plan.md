# Tiny Crew: implementation plan

A notch-anchored "dynamic island" for macOS that shows every active AI agent session on this Mac, with its repo, worktree and branch, and jumps to it on click. It also shows live CPU and GPU load, with a runner animation whose speed follows CPU load.

Status: all seven phases built (57 tests pass, weight budget met). Acceptance is partly open: the items in section 2g marked "needs a person" have not been checked.

v1.1 (section 10) is built: 78 tests pass and the budget holds. Section 10.10 lists what was checked and what still needs a person.

## 1. Decisions so far

| Topic | Decision | Source |
| :--- | :--- | :--- |
| Sessions shown | All active AI sessions across platforms (not only Orca) | user |
| Interaction | Glance + jump: collapsed pill, hover to expand, click row to focus | user |
| Stack | Native Swift: SwiftUI inside an AppKit `NSPanel` | user |
| Displays | Built-in notched display only, hidden when it is absent | user |
| Data layer | Approach A below (polling local state, no agent config changes) | recommended, user approved |
| Project shape | SwiftPM package, no `.xcodeproj` | recommended, user approved |
| GUI-only sessions (tier 3) | Out of v1 | recommended, user approved |
| System metrics | CPU and GPU load, presented the way menu bar system monitors do: an animated runner that speeds up with CPU load when collapsed, numbers and history when expanded | user |
| Weight | Lightweight is a hard requirement. Budgets in section 4a | user |
| Visual and interaction design | Spec from the Lead Product Designer bot, folded into section 4b. Two engineering deviations are listed there | user asked for the consult |
| Runner art | An original sprite drawn in code. No third-party character or artwork | mine |

## 2. What was verified on this machine

- Built-in display has a notch (3024 x 1964 Liquid Retina XDR), macOS 27.4, Xcode 27.1, Swift 6.4.
- Orca is running. `orca worktree list --json` returns `path`, `branch`, `displayName`, `isMainWorktree`, `linkedItems` (PRs). `orca agent list`, `orca terminal switch` and `orca worktree activate` exist. `orca agent list --json` returns `orcaSessionId`, `kind`, `agent`, `state`, `worktreeId`, `title` per agent, so Orca already reports state, including for Antigravity chats it hosts.
- Orca states are `working`, `blocked`, `waiting`, `done`. `blocked` and `waiting` both mean the agent needs a person, so "needs input" is available in v1 for Orca-hosted sessions. At the time of the check Orca listed 23 agents, 19 of them `done`.
- Notch geometry measured by the designer on this Mac: screen 1512 x 982 pt, `safeAreaInsets.top` 32 pt, each auxiliary area 663.5 pt wide, notch 185 x 32 pt.
- One `orca` CLI call costs about 0.2 s of CPU and 77 MB of transient memory. Two calls every 5 s would burn about 8% of a core, so Orca cannot be polled on a short timer.
- Claude Code writes one file per live session: `~/.claude/sessions/<pid>.json` with `pid`, `sessionId`, `cwd`, `startedAt`, `kind`, `entrypoint`. Whether it carries a working/idle field is not yet checked (output was truncated).
- Codex writes `~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl`; line 1 is `session_meta` with `session_id` and `cwd`.
- GPU load is readable without privileges: the `IOAccelerator` registry entry (`AGXAcceleratorG13X` on this M1 Pro) exposes `PerformanceStatistics` with `Device Utilization %` (read 40 during the check). This key is undocumented.
- Also present: `~/.gemini/tmp`, `~/.local/share/opencode/opencode.db`, `~/.aider-desk`, Antigravity.app, Claude.app. Formats not inspected.

## 2a. Phase 1 spike findings

**Claude Code**

- The session file carries the state directly: `status` is `busy` or `idle`, with `statusUpdatedAt`. No inference and no quiet window needed. Checked against Orca on four live sessions: the three `busy` ones were the three Orca reported as `working`, the `idle` one was not.
- Other `status` values may exist (none seen, none found in the binary). Unknown values map to Live.
- There is more than one sessions directory. Claude started by Orca writes to `~/Library/Application Support/orca/claude-profiles/<id>/home/sessions/`, not `~/.claude/sessions/`. The provider takes a list of roots: `~/.claude/sessions` plus every `claude-profiles/*/home/sessions`.
- Claude.app's own Code sessions also appear in `~/.claude/sessions` (`entrypoint: "claude-desktop"`), so they are covered after all. Their `cwd` is often a scratch folder with no repo; the file's `name` field (the chat title) is the fallback for row line 1.
- Next to each `<pid>.json` sits a `<pid>.<hash>.key` file. Ignore anything that is not `<digits>.json`.
- `procStart` is in UTC without a zone marker.

**Orca**

- Agents join to worktrees by `agent.worktreeId == worktree.id`. The id has the form `<repoId>::<absolute path>`, or `folder:<id>` for chats not tied to a repo.
- Agents carry `agent`, `state`, `repo`, `workspace`, `title`, `updatedAt` (epoch ms as a number), but no pid and no Claude session id. So an Orca row and a Claude session file can only be matched on (agent, worktree path == cwd). Two Claude chats in the same worktree are matched in order of most recent update; this is a best effort.

**Codex**

- No pid in the rollout file. State comes from the last `event_msg`: `task_started` means working, `task_complete` means idle.
- Liveness is unverified: no Codex session was running during the spike. Planned rule: a rollout counts as live only if a `codex` process has the same cwd (from `ProcessProvider`). To be checked against a real session before task 10 is called done.

**Effect on the plan**

- The 12 to 15 s Working-to-Idle quiet window is not needed for Claude Code or Orca, and Codex has explicit events. It is dropped from task 14.
- Task 9 takes several roots and reads `status` and `name`.
- Task 10 reads the last task event and depends on task 12 for liveness, so task 12 moves ahead of it.

## 2b. Phase 2 outcome

- Built: `AgentSession`, `ProcessScanner` + `ProcessProvider`, `ClaudeCodeProvider`, `CodexProvider`, `GitResolver`, `OrcaProvider`, `SessionMerge` + `SessionStore`. Tests in `Tests/TinyCrewCoreTests`.
- `swift run TinyCrew --dump` prints the merged session list once. Kept as a debugging aid.
- Cut: the pull request number on a row. It was the only thing that needed `orca worktree list`; branch comes from git and the worktree name from `orca agent list`. Dropping the call halves the cost of every Orca refresh (one CLI call, not two).
- A stale Claude session file is told apart from a reused pid by comparing the process start time with the file's `startedAt`.
- Interpreted agents (a `node` or `python` process running a script named `gemini`, `aider`, ...) are matched on the script name from the process arguments.
- Still unverified: Codex liveness against a real running Codex session, and the tier 2 name table against real gemini, opencode, aider and cursor-agent processes (none were running).

## 2c. Phase 3 outcome

- Built: `NotchGeometry` (pure, tested), `IslandPanel`, `IslandController`, app entry in `main.swift`.
- Measured at launch: notch 185 x 32 at x 663.5, island 265 x 32 at x 627.5. Window layer 26, above the menu bar (24). No Dock icon. The front app kept focus.
- Quit is a right-click menu on the island ("Quit Tiny Crew"), not Cmd+Q: an app with no menu bar and no key window never receives Cmd+Q.
- Not checked yet, all need a person at the screen: the 8 pt clearance beside the physical notch, the right-click Quit, presence on every Space, behaviour over a fullscreen app, and plugging or unplugging an external display.

## 2d. Phase 4 outcome

- Built: `ExpandTrigger`, `IslandLayout`, `SessionPresentation` (pure, tested); `Tokens`, `StateGlyph`, `SessionRow`, `IslandView`, and the controller in `IslandPanel.swift`.
- `swift run TinyCrew --expanded` starts with the card pinned open, for looking at it without a pointer.
- Seen in screenshots: collapsed pill 265 x 32 with glyph and count in the right ear; open card 368 wide with two-line rows at the specified offsets, summary in the right wing, sixth row peeking.
- Measured on the release build, collapsed, over 60 s: 0.33% CPU, 15 MB memory footprint. Both inside the section 4a budget.
- The first measurement was 2.4% CPU. Cause: naming all of the Mac's roughly 1,900 processes twice every 5 s. Fix: the scanner remembers what each pid is and looks up only new pids, with a full rebuild every 30 s to catch a process that replaced its program. An agent started through a wrapper script can therefore take up to 30 s to appear.
- State glyphs are Core Animation layers, so the pulse of a working session costs this process nothing.
- Deviations from section 4b: no blur in the content fade (it needs an offscreen pass); corners are circular arcs, not continuous curves; the runner will stay at the same spot beside the notch when the card opens, not move to the outer edge of the wing.
- The mouse-button guard stands in for the menu-tracking guard: hover does not open the island while a button is held. A menu opened by click and left open in another app is not detected.
- Not checked, all need a pointer on the real screen: hover dwell and exit grace, click to pin, row click, click outside, Escape, row highlight under the pointer, click-through on the transparent margin around the open card, VoiceOver, Reduce Motion, Increase Contrast.

## 2e. Phase 5 outcome

- Built: `JumpTarget` on `AgentSession`, `ProcessScanner.lineage(of:)` (tested), and `Jump.swift`.
- A session Orca hosts jumps with `orca worktree activate --worktree id:<worktree id>` (or the `folder:<id>` selector as is) and brings Orca forward. Orca has no command to focus one chat, so the jump lands on the worktree, not on the specific chat inside it.
- Any other session jumps to the nearest ancestor process that is an app with a Dock icon: the terminal or editor it was started from, or the agent's own app.
- Apps are brought forward with `NSWorkspace.openApplication`, which works from an app that is not itself active.
- Checked: `TinyCrew --dump` shows the target for every live session (five Orca worktrees, three resolved to the Claude app). `orca worktree activate` with the repo selector returned `activated: true`; the folder selector resolves in `orca worktree show`.
- Not checked: the click itself bringing the target app forward, and activation through a folder selector.

## 2f. Phase 6 outcome

- Built: `SystemLoad.swift` (`CPUSampler`, `GPUSampler`, `MetricsHistory`, `RunnerCadence`, `MetricsStore`) and `StriderPoses.swift` in the core, all tested; `RunnerView` and `MetricsView` in the app.
- CPU comes from `host_statistics` (whole-machine total), not `host_processor_info`: per-core figures were cut, so the simpler call is enough.
- GPU is sampled all the time, not only while the card is open: one read costs 0.07 ms, and it keeps the sparkline continuous.
- The runner is six poses drawn in code (a head and three strokes), played by a Core Animation keyframe animation. Speed, lean and the amber tint follow `RunnerCadence`.
- With Reduce Motion on, the CPU load as a number replaces the runner inside the same 36 pt ear, not a wider 42 pt one.
- Measured on the release build, collapsed, 60 s: 0.32% CPU, 15 MB.
- WindowServer cost. With the first version running, WindowServer used about 19% more of a core (three rounds: 15 s against 9 s of CPU per 30 s). The cause was the smooth opacity pulse of the working glyph, which forced a recomposite on every display frame; the runner cost nothing measurable. The pulse is now twelve discrete steps per cycle, and WindowServer is back within noise of the baseline (19.8 s against 17.5 s per 60 s, on a Mac that was playing video).
- Seen in screenshots: the runner animating and leaning in the left ear; the footer with CPU and GPU values and sparklines under the session list.
- Not checked: readouts against Activity Monitor under a steady load, the runner speeding up under load, and the amber state at 85% for 5 s.

## 2g. Phase 7 outcome and acceptance pass

Built: pause of all polling and sampling while the island is hidden (no notched display, or the display asleep); a guard against a second running copy; `scripts/bundle.sh` and `scripts/Info.plist`; `README.md`.

Cut: the directory watch on `~/.claude/sessions`. Reading that folder costs 0.75 ms every 5 s, so a watch would save nothing measurable and only shorten the delay before a new session appears.

The bundle script overwrites `build/Tiny Crew.app` in place and does not delete the old one first.

| # | Definition of Done | Result |
| :--- | :--- | :--- |
| 1 | `swift test` passes | Pass: 57 tests |
| 2 | Pill on the notch, 221 wide with no sessions, 265 with sessions, nothing on external displays | Pass for position and both widths (window list and screenshots). External display: needs a person |
| 3 | Claude Code and Codex sessions appear and disappear within 5 s with repo and branch | Pass for Claude Code (live sessions listed correctly, an ended one dropped). Codex: needs a running Codex session |
| 4 | An Orca session appears once, with its worktree name | Pass: five Orca-hosted sessions, each listed once |
| 5 | Clicking a row brings the app or worktree forward | Targets resolve and the Orca command works. The click itself: needs a person |
| 6 | Readouts within 5 points of the system's; runner speeds up under load | CPU pass: within 2 points of `top`, idle and under a 4-core load (66% against 69%, 69% against 71%). GPU: instantaneous readings a few points apart from `ioreg`. Runner speed: needs a person |
| 7 | Budgets: CPU under 1%, memory under 40 MB, at most 2 child processes per 30 s | Pass: 0.47% CPU and 15 MB over a minute, 2 child processes in 62 s. WindowServer within noise of its baseline |

Needs a person, collected from sections 2c to 2f:

- hover to open, leaving to close, sweeping past without opening
- click to pin, Escape, click outside
- row highlight, row click and the jump
- click-through beside the open card
- the 8 pt clearance beside the physical notch
- switching Spaces, a fullscreen app, plugging in an external display
- VoiceOver, Reduce Motion, Increase Contrast
- the runner speeding up and turning amber under load
- a Codex session, and any of gemini, opencode, aider or cursor-agent
- adding `build/Tiny Crew.app` as a Login Item

## 3. Data layer: three approaches

| | A. Poll local state | B. Hooks push events | C. Orca only |
| :--- | :--- | :--- | :--- |
| How | Read session files, process table and `orca` CLI every few seconds | Install a hook in each agent that posts to a local socket | Ask the Orca runtime for everything |
| Coverage | Any agent that leaves a file or a process | Only agents with a hook system, and only after install | Only sessions started inside Orca |
| State accuracy | Running vs. idle is inferred (file mtime, CPU) | Exact, including "waiting for permission" | Whatever Orca reports |
| Touches user config | No | Yes, edits `~/.claude/settings.json`, `~/.codex/config.toml`, etc. | No |
| Latency | 2 to 5 s | Instant | CLI round trip |
| Effort | Medium, one small adapter per agent | High, per-agent installer plus a listener | Low |

Recommendation: A for v1. It is the only one that meets "all platforms" without editing agent configs. B can be added later for Claude Code alone if exact "needs input" state proves worth it. C fails the coverage requirement.

Limit worth knowing: "all platforms" cannot be uniform. Fidelity comes in tiers:

| Tier | Agents | What the island can show |
| :--- | :--- | :--- |
| 1, structured | Claude Code, Codex, Orca-managed agents | session id, cwd, branch, start time, inferred working/idle |
| 2, process only | gemini CLI, opencode, aider, cursor-agent | presence, cwd, branch, elapsed time. No working/idle |
| 3, GUI apps | Antigravity, Claude.app chats, Cursor IDE | out of v1. Their sessions live inside the app and are not readable from outside without per-app reverse engineering |

## 4. Architecture

```
Package.swift
Sources/
  TinyCrewCore/            pure logic, no AppKit, unit tested
    AgentSession.swift   model: id, agent, cwd, repo, branch, worktreeName, state, startedAt, pid, orcaRef
    SessionProvider.swift  protocol: func snapshot() async -> [AgentSession]
    ClaudeCodeProvider.swift
    CodexProvider.swift
    ProcessProvider.swift  tier 2, table of known binary names
    OrcaProvider.swift     shells out to the orca CLI
    GitInfo.swift          cwd -> repo root + branch, cached
    SessionStore.swift     polls providers, merges, dedupes, publishes
    CPUSampler.swift       host_processor_info tick deltas -> total load
    GPUSampler.swift       IOAccelerator PerformanceStatistics -> utilization
    MetricsStore.swift     samples every 1 s, keeps a 60-sample history
  TinyCrew/                the app
    main.swift           NSApplication, .accessory activation policy
    NotchGeometry.swift  notch rect from NSScreen
    IslandPanel.swift    NSPanel subclass
    IslandView.swift     SwiftUI: collapsed and expanded
    RunnerView.swift     frame animation, speed from CPU load
    MetricsView.swift    CPU and GPU readouts with sparklines
    Jump.swift           focus a session
Tests/TinyCrewCoreTests/   Swift Testing, fixture directories
```

Key points:

- **Window**: borderless non-activating `NSPanel`, level above the menu bar, `collectionBehavior` = `canJoinAllSpaces`, `stationary`, `fullScreenAuxiliary`, `ignoresCycle`. No Dock icon (`.accessory`).
- **Notch geometry**: pick the `NSScreen` whose `safeAreaInsets.top > 0`. Notch width = screen width minus `auxiliaryTopLeftArea.width` minus `auxiliaryTopRightArea.width`. Re-evaluate on `NSApplication.didChangeScreenParametersNotification`; hide the panel when no such screen exists.
- **Layout, motion, states, type and colour**: section 4b.
- **CPU**: `host_processor_info(PROCESSOR_CPU_LOAD_INFO)`, load = delta of (user + system + nice) over delta of all ticks between two samples, total and per core.
- **GPU**: `IOServiceGetMatchingServices` for `IOAccelerator`, read `PerformanceStatistics["Device Utilization %"]`. Missing key or service yields nil and the GPU readout shows a dash.
- **Merge and dedupe**: an Orca-launched Claude session appears in both Orca and `~/.claude/sessions`. Key on `sessionId` when both sides have it, else on (agent, cwd). Orca data enriches the row (worktree display name, PR link, jump target).
- **Which Orca agents count as active**: `working`, `blocked`, `waiting` always. `done` shows as Idle only if `updatedAt` is within the last 15 minutes, otherwise hidden (19 stale `done` chats would bury the live ones).
- **Jump**: Orca-known session calls `orca terminal switch` or `orca worktree activate`. Otherwise walk the parent pid chain to the owning GUI app and `NSRunningApplication.activate()` it.
- **Refresh**: see section 4a. Nothing runs on a tight timer while collapsed.
- **Dependencies**: none beyond the SDK.

## 4a. Lightweight budget

Targets, measured on the release build with the island collapsed and the machine idle:

| Measure | Budget |
| :--- | :--- |
| Tiny Crew CPU | under 1% (1 minute average in Activity Monitor) |
| Tiny Crew memory | under 40 MB |
| Child processes spawned | at most 2 per 30 s (the `orca` calls), 0 when Orca is not running |
| Third-party dependencies | 0 |

How the design meets them:

| Work | Collapsed | Expanded |
| :--- | :--- | :--- |
| Claude Code sessions | Directory watch on `~/.claude/sessions` (`DispatchSource`), no timer. Liveness sweep of known pids every 5 s (`kill(pid, 0)`, no I/O) | same |
| Codex and tier 2 processes | Every 5 s, through `libproc` calls in-process. No `ps` subprocess | every 2 s |
| Orca | Every 30 s | once on expand, then every 5 s |
| Git branch per cwd | Resolved once when a cwd is first seen, cached | refreshed once on expand |
| CPU sample | Every 2 s (drives the runner) | every 1 s |
| GPU sample, sparklines | Not sampled, not drawn | every 1 s |
| Runner animation | Played by the window server | same |

All timers carry a tolerance of 10% or more so the system can coalesce wakeups.

## 4b. Design spec

Source: Lead Product Designer consult, 2026-12-24. Sizes in pt.

**Principle.** Sessions are the primary job and own status. Load is the ambient job and owns motion.

**Collapsed**

| Zone | Width | Content |
| :--- | :--- | :--- |
| Left ear | 36 (42 under Reduce Motion) | 10 pad, 18 x 14 runner, 8 notch clearance. Reduce Motion: "42%" in 11 pt SF Pro Medium, tabular |
| Notch | 185 | pure black |
| Right ear, 1+ sessions | 44 | 8 clearance, 8 x 8 state glyph of the highest-priority state, 5 gap, count in 12 pt SF Pro Semibold tabular (cap "9+"), 10 pad |
| Right ear, 0 sessions | 0 | retracted behind the notch |

- Total 265 x 32 with sessions, 221 x 32 with none. The left ear and runner stay at zero sessions so the load monitor never disappears.
- Shape: square top corners flush with the screen edge, bottom corners radius 10, continuous. No shadow when collapsed.
- No repo name and no GPU % when collapsed.

**Expanded** (368 wide, centred on the notch, bottom radius 16, shadow black 55%, radius 16, y 8)

1. Notch band, 32 tall: runner in the left wing (14 pad), summary text in the right wing ("3 active", "1 working", "No sessions", 11 pt Medium, tertiary).
2. Session list directly below the notch. Inset 4 top, 6 bottom, 8 sides, 2 between rows. Five rows visible (218); with six or more, the viewport is 5.5 rows (239) so the sixth peeks.
3. Telemetry footer, 36 tall, above a 1 pt divider: two halves, each label ("CPU" / "GPU", 10.5 pt Semibold uppercase), value (12 pt Semibold tabular, 32 fixed width, a dash when GPU is nil) and a 60 x 16 sparkline of the last 60 samples. No per-core bars.
4. Zero sessions: notch band + 2 spacer + footer = 70 tall.

**Row** (352 x 42, radius 8, two lines)

- Leading: 22 x 22 monogram badge (radius 6), 2 letters in 10 pt SF Mono Bold. CC Claude Code `#F2C9A0`, CX Codex `#A8E6CF`, OR Orca agent `#9CDCFE`, GM Gemini CLI `#B4C5FF`, OC opencode `#E5E5EA`, AD aider `#C5E1A5`, CU cursor-agent `#D1D1D6`. Accessibility label is the full agent name. No third-party logos.
- Centre: line 1 repo name (13 pt Semibold, tail truncated) plus optional "· Orca" (11 pt tertiary). Line 2 Orca worktree title (11.5 pt SF Pro) or git branch (11.5 pt SF Mono), secondary, middle truncated.
- Trailing (58 wide): line 1 state glyph plus elapsed time in coarse buckets ("<1m", "14m", "2h 05m", never seconds). Line 2 the state word in the state colour.
- Sort on expand: needs input, working, live, idle, then newest first. Order is frozen while expanded; only badges update in place.

**States** (shape, colour and word together, so colour is never the only cue)

| Priority | State | Glyph in 8 x 8 | Motion | Colour | Word |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | Needs input (Orca `blocked` / `waiting` in v1) | filled diamond | opacity 1.0 to 0.55, 1.8 s | `#FFB340` | Input |
| 2 | Working | filled disc 7 x 7 | opacity 1.0 to 0.65, 1.4 s | `#32D74B` | Working |
| 3 | Live (tier 2, state unknown) | capsule 7 x 3 | none | `#D1D1D6` | Live |
| 4 | Idle | ring 7 x 7, 1.5 stroke | none | `#98989D` | Idle |

No quiet window is needed: every tier 1 source reports state explicitly (section 2a). Glyph motion is off under Reduce Motion.

**Trigger**

- Hover: 180 ms dwell inside the collapsed pill expands. Leaving starts a 160 ms grace timer with a 12 pt margin around the card; re-entry cancels it.
- Click on the pill: expands at once and pins it open until a row click, an outside click or Escape.
- Immediate dismissal: row click (jump, then collapse), mouse-down outside, Escape, Space change.
- No hover expansion while a menu is being tracked or while the fullscreen menu bar is sliding down.

**Motion**

- Expand: spring response 0.28, damping 0.86, anchored top. Content fades in over 160 ms after a 30 ms lead, from opacity 0, scale 0.96, blur 3.
- Collapse: spring response 0.20, damping 1.0. Content fades out in 110 ms.
- Right ear slide: spring response 0.32, damping 0.92.
- Row press: scale 0.985 plus pressed surface, 100 ms.
- Reduce Motion: 150 ms opacity fade in place of all of the above.

**Runner ("the Strider")**

- Original geometric walking figure in an 18 x 14 box: head circle 2.8 across, three 1.5 pt round-capped strokes. White at 92%. Six key poses per stride (contact, pass, flight for each leg) with a 1 pt bob.
- Leans forward from 0 degrees at 0% CPU to 14 degrees at 100%.
- Turns `#FFB340` when CPU stays at or above 85% for 5 s.
- Cadence: smooth CPU with an EMA (alpha 0.35 per sample), then `fps = 4 + load^0.75 * 20`, so 4 fps idle, about 11 at 25%, about 16 at 50%, 24 at 100%.

**Tokens**

| Token | Value |
| :--- | :--- |
| `surface.island` | `#000000`, opaque in light and dark mode, no vibrancy |
| `surface.rowHover` / `rowPressed` | white 8% / 14% |
| `surface.badge` | white 9%, 0.5 pt inner stroke white 15% |
| `border.rim` | white 12% (26% with Increase Contrast), on left, bottom and right edges only; open card only, unless Increase Contrast is on |
| `border.divider` | white 8% |
| `text.primary` / `secondary` / `tertiary` | white 100% / 64% / 46% |
| `metric.sparkline` | 1.25 pt stroke white 78%, area fill white 14% fading to 0; `#FFB340` at 85% or more |

**Engineering deviations from the designer's reply**

1. Runner renderer. The reply draws the runner in a SwiftUI `Canvas` driven by an async loop, which costs 4 to 24 app redraws per second all day. To hold the 1% CPU budget, the six poses are rendered once into images and played by a Core Animation keyframe animation; cadence is the layer's `speed`, lean is a rotation about the feet, and the amber tint is the colour of a layer masked by the poses. The look and the cadence curve are unchanged. The lean tilts the whole figure, not only the torso.
2. Collapsed sampling stays at 2 s (section 4a), so the EMA runs per 2 s sample while collapsed and per 1 s sample while expanded.

## 5. Risks and failure modes

| Risk | Mitigation |
| :--- | :--- |
| Session file formats are undocumented and can change between agent versions | Decode leniently (all fields optional except pid/cwd), one adapter per agent, fixtures in tests, a provider that fails returns `[]` instead of breaking the island |
| Stale `~/.claude/sessions/<pid>.json` after a crash | Check liveness with `kill(pid, 0)` and compare process start time against `procStart` |
| Working vs. idle is a guess | Spike first (task 6). If no reliable signal, v1 shows only "live" and elapsed time |
| A transparent panel sized for the expanded state could swallow clicks meant for apps below | Resize the panel once at expand start and once at collapse end, never per frame (per-frame resizes load the window server). Outside those moments the frame equals the visible pill. During the animation, rely on macOS passing clicks through fully transparent pixels of a non-opaque borderless window; verify in task 20, fall back to toggling `ignoresMouseEvents` from a mouse-position check |
| Hover expansion fires by accident near the menu bar | 180 ms dwell, suppressed during menu tracking |
| Fullscreen menu bar slides down over the notch band; behaviour of the panel there is unverified | Test in task 17; collapse and suppress hover while the menu bar is down |
| VoiceOver reachability on a non-activating panel is unverified | Test in task 21 |
| The 8 pt clearance next to the notch may be hidden by the physical bezel | Check on the physical display in task 16, not in a screenshot |
| Reading another process's cwd needs `proc_pidinfo`; fails for processes of other users or under sandbox | App is unsandboxed, same user. On failure the row shows without cwd |
| Fullscreen apps hide the menu bar | Keep the island visible with `fullScreenAuxiliary`; it sits on the black notch band. Revisit if it distracts |
| GPU key is undocumented and could vanish in a macOS update or differ on other Macs | Sampler returns nil, UI shows a dash, covered by a test with an empty dictionary |
| A constantly animating runner raises Tiny Crew's own CPU use | Core Animation plays the loop out of process; Tiny Crew only sets a speed value per sample. Measured in the DoD |
| `orca` CLI is expensive (0.2 s CPU per call) or Orca is not running | 30 s cadence while collapsed, 2 s timeout, skipped entirely when no Orca process exists, provider returns `[]` |

Rollback: the app is standalone and writes nothing outside its own folder. Quit it and delete the folder.

## 6. Definition of Done (v1)

1. `swift test` passes.
2. `swift run TinyCrew` shows a pill aligned to the notch on the built-in display and nothing on external displays. With no sessions it is 221 pt wide (runner only); with sessions it is 265 pt wide.
3. With one Claude Code session and one Codex session running, both appear within 5 s with correct repo and branch, and disappear within 5 s of exit.
4. A session started in Orca appears once (not duplicated) within 30 s, or at once on expand, and shows its Orca worktree name.
5. Clicking a row brings the owning app or Orca worktree to the front.
6. CPU and GPU readouts stay within 5 points of Activity Monitor (CPU Load, GPU History) under a steady load, and the runner visibly speeds up when `yes > /dev/null` runs on 4 cores.
7. The section 4a budgets hold: CPU under 1%, memory under 40 MB, no more than 2 child processes per 30 s (count with `sudo fs_usage -f exec` or `log stream` for 60 s).

Verification command: `swift build && swift test` from `/Users/sendotjiamis/Documents/tiny-crew`, plus the manual checks 2 to 7.

## 7. Tasks

Each task is small, ordered by dependency, and has its own check. All paths are relative to `/Users/sendotjiamis/Documents/tiny-crew`.

### Phase 0: scaffold

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 1 | `git init`, add `.gitignore` (`.build/`, `.swiftpm/`, `.DS_Store`) | `.gitignore` | `git status` shows a clean repo on `main` |
| 2 | Create the package: library `TinyCrewCore`, executable `TinyCrew`, test target, platform macOS 14+ | `Package.swift`, stub file per target | `swift build` exits 0 |
| 3 | One trivial Swift Testing test to prove the test target runs | `Tests/TinyCrewCoreTests/SmokeTests.swift` | `swift test` reports 1 passed |

### Phase 1: spikes (read only, findings go into fixtures)

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 4 | Capture the full shape of `~/.claude/sessions/<pid>.json`; save a redacted copy | `Tests/TinyCrewCoreTests/Fixtures/claude/sessions/1001.json` | Fixture parses with `python3 -m json.tool` |
| 5 | Capture `orca agent list --json` and `orca worktree list --json`; save redacted copies | `Tests/TinyCrewCoreTests/Fixtures/orca/agent-list.json`, `worktree-list.json` | Both parse with `python3 -m json.tool` |
| 6 | Decide the working/idle signal for Claude Code and Codex: status field in the session file, else transcript mtime under `~/.claude/projects/` and rollout file mtime. Record the rule in a short comment at the top of each provider | none yet | Rule holds on 3 manual observations (agent mid-turn vs. waiting) |
| 7 | Save a redacted first line of a Codex rollout file | `Tests/TinyCrewCoreTests/Fixtures/codex/sessions/2026/12/23/rollout-x.jsonl` | Line 1 parses as JSON |

### Phase 2: core (test first for each)

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 8 | `AgentSession` model and `SessionProvider` protocol | `Sources/TinyCrewCore/AgentSession.swift`, `SessionProvider.swift` | `swift build` |
| 9 | `ClaudeCodeProvider(roots:isAlive:)`: decode `<digits>.json` in each root, map `busy`/`idle`/unknown to Working/Idle/Live, keep `name`, drop dead pids | `ClaudeCodeProvider.swift`, `ClaudeCodeProviderTests.swift` | Tests on the fixture dir: 1001 Working, 1002 Idle, 1003 Live, truncated 1004 and the `.key` file skipped, dead pid dropped |
| 10 | (after task 12) `CodexProvider(root:liveCwds:)`: newest rollout per cwd, kept only if a `codex` process has that cwd; state from the last `task_started` / `task_complete` event | `CodexProvider.swift`, `CodexProviderTests.swift` | Tests on the fixtures: rollout 1 Idle, rollout 2 Working, a cwd with no live process dropped. Manual: one real Codex session appears and disappears |
| 11 | `GitInfo`: cwd to repo root and branch via `git -C <cwd> rev-parse --show-toplevel --abbrev-ref HEAD`, cached per cwd | `GitInfo.swift`, `GitInfoTests.swift` | Test builds a temp repo plus a linked worktree, both resolve correctly; non-repo dir returns nil |
| 12 | `ProcessProvider`: list processes in-process with `proc_listallpids` and `proc_pidpath`, match a name table (`codex`, `gemini`, `opencode`, `aider`, `cursor-agent`), cwd via `proc_pidinfo`. No subprocess | `ProcessProvider.swift`, `ProcessProviderTests.swift` | Test spawns `sleep` under a temp cwd with `sleep` added to the table, provider returns it with that cwd |
| 13 | `OrcaProvider(run:)`: parse the two fixtures; map `blocked` and `waiting` to needs input; hide `done` agents older than 15 minutes; injected command runner; timeout returns `[]` | `OrcaProvider.swift`, `OrcaProviderTests.swift` | Tests: fixture yields expected rows, failing runner yields `[]` |
| 14 | `SessionStore`: refresh providers on the section 4a schedule, merge, dedupe (sessionId, else agent + cwd), Orca enrichment, four states, sort (needs input, working, live, idle, newest first), `freezeOrder` flag for the expanded state | `SessionStore.swift`, `SessionStoreTests.swift` | Tests: duplicate across two fake providers collapses to one row carrying the Orca worktree name; with `freezeOrder` on, a state change keeps row order |

### Phase 3: island shell

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 15 | App entry: `NSApplication`, `.accessory` policy, quit via a status-less Cmd+Q handler on the panel | `Sources/TinyCrew/main.swift` | `swift run TinyCrew` runs with no Dock icon |
| 16 | `NotchGeometry`: notch rect from the built-in screen, nil when none | `NotchGeometry.swift` | Launch logs 185 x 32 at x 663.5 on this Mac; a test pill with 8 pt clearance each side is fully visible on the physical display |
| 17 | `IslandPanel`: borderless, non-activating, above menu bar, all Spaces; a plain black pill over the notch | `IslandPanel.swift` | Pill visible and aligned on the built-in display, present on every Space, does not steal focus |
| 18 | React to screen changes: reposition, or hide when the notched screen is gone | `IslandPanel.swift` | Unplug or plug an external display, or toggle mirroring: pill follows or hides |

### Phase 4: UI

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 19 | Tokens file (colours, type, sizes from section 4b) and the collapsed view: right ear with state glyph and count, sliding out from behind the notch; 36 pt left ear reserved for the runner | `Tokens.swift`, `StateGlyph.swift`, `IslandView.swift` | Start and stop a `claude` session: the right ear slides in and out and the count changes within 5 s; previews show all four glyphs |
| 20 | Expanded card: notch band, two-line rows, 5.5-row scroll cap, expand and collapse springs; panel resized once at expand start and once at collapse end | `IslandView.swift`, `SessionRow.swift`, `IslandPanel.swift` | Card is 368 wide with rows matching section 4b; while collapsed, and during the animation, a click just below the pill reaches the app underneath |
| 20a | Trigger logic as a pure state machine: 180 ms dwell, click pin, 160 ms exit grace, immediate dismissals, menu-tracking guard | `Sources/TinyCrewCore/ExpandTrigger.swift`, `ExpandTriggerTests.swift`, wiring in `IslandPanel.swift` | Tests with an injected clock: a 30 ms pass does not expand, 180 ms does, re-entry within 160 ms cancels collapse, pinned ignores hover exit. Manual: sweeping to the menu bar does not open it; Escape and outside click close it |
| 21 | Reduce Motion (150 ms fade, static glyphs), Increase Contrast rim, accessibility labels on rows and badges | `IslandView.swift`, `SessionRow.swift` | Toggle each setting in System Settings; VoiceOver reads "Claude Code, repo, branch, Working" without the panel taking focus from the front app |
| 22 | Zero sessions: right ear retracts, left ear stays; expanded card is the 70 pt band-plus-footer | `IslandView.swift` | Quit all agents: pill is 221 wide, hover shows "No sessions" and the telemetry footer |

### Phase 5: jump

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 23 | Orca jump: row click runs `orca terminal switch` or `orca worktree activate` for Orca-known sessions | `Jump.swift` | Click an Orca session row, Orca comes forward on that worktree |
| 24 | Generic jump: walk parent pids to the owning app, activate it | `Jump.swift` | Click a Claude session running in a plain terminal, that terminal app comes forward |

### Phase 6: system metrics

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 25 | `CPUSampler`: pure function from two tick snapshots to total load, plus the `host_processor_info` reader | `Sources/TinyCrewCore/CPUSampler.swift`, `CPUSamplerTests.swift` | Tests: known tick deltas give expected percentages, zero delta gives 0 not NaN; live read returns a value from 0 to 1 |
| 26 | `GPUSampler`: pure parser from a `PerformanceStatistics` dictionary, plus the IOKit reader | `GPUSampler.swift`, `GPUSamplerTests.swift` | Tests: dictionary with the key gives its value, empty dictionary gives nil; live read on this Mac returns 0 to 100 |
| 27 | `MetricsStore`: CPU every 2 s collapsed; CPU and GPU every 1 s expanded; keep the last 60 samples | `MetricsStore.swift`, `MetricsStoreTests.swift` | Test with fake samplers: history caps at 60 and drops the oldest |
| 28 | Cadence maths: EMA and `fps = 4 + load^0.75 * 20`, lean angle, 85%-for-5 s amber rule | `Sources/TinyCrewCore/RunnerCadence.swift`, `RunnerCadenceTests.swift` | Tests: 0% gives 4 fps, 100% gives 24, 50% gives about 15.9, input clamped; amber only after 5 s at 85% or more |
| 28a | `RunnerView`: six Strider poses drawn in code, rendered once to images, played as a `CALayer` keyframe animation; speed, lean and tint from `RunnerCadence` | `Sources/TinyCrew/RunnerView.swift`, `StriderPoses.swift` | Preview at 0, 50 and 100% load shows walk, run, sprint; legs read as cycling, not oscillating |
| 29 | `MetricsView`: the 36 pt telemetry footer, CPU and GPU halves with 60 x 16 sparklines | `MetricsView.swift` | Preview with canned data matches section 4b; nil GPU shows a dash and a flat line; sparkline turns amber at 85% |
| 30 | Wire in: runner into the left ear and the expanded left wing, telemetry footer below the session list; Reduce Motion swaps the collapsed runner for CPU % text | `IslandView.swift` | Run `yes > /dev/null` in 4 shells: runner speeds up and CPU % rises within 2 s; stop them and it slows |

### Phase 7: finish

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 31 | Add a directory watch for `~/.claude/sessions`, timer tolerances, and a full pause while the panel is hidden; measure against section 4a | `SessionStore.swift`, `MetricsStore.swift`, `ClaudeCodeProvider.swift` | Release build, 1 minute idle: CPU under 1%, memory under 40 MB, at most 4 child processes in 60 s |
| 32 | `scripts/bundle.sh`: wrap the release binary into `Tiny Crew.app` with `LSUIElement` so it can be a Login Item | `scripts/bundle.sh`, `Info.plist` | `open build/Tiny Crew.app` launches it; it can be added under System Settings, Login Items |
| 33 | README: what it reads, the fidelity tiers, how to run | `README.md` | Commands in the README run as written |
| 34 | Full DoD pass (section 6) | none | All seven checks recorded as pass |

## 8. Out of scope for v1

- Tier 3 GUI app sessions (Antigravity, Claude.app, Cursor IDE).
- Pop-open alerts when an agent finishes or needs input (needs approach B). Designed for v1.1 as peeks, on approach A's data: section 10.
- Per-core CPU bars, seconds in elapsed times, live re-sorting while expanded (cut in the design review).
- Needs-input state for sessions outside Orca (needs hooks).
- Memory, storage, battery, network and temperature readouts. Only CPU and GPU were asked for. Charger and low-battery peeks are designed for v1.1: section 10.
- External displays, settings UI, theming, notarized distribution.

## 9. Open questions

1. `done` Orca agents: shown as Idle for 15 minutes after their last update, then hidden. Change the window if you want them to linger longer or not appear at all.
2. Runner lean tilts the whole figure, not only the torso (deviation 1 in section 4b).

## 10. v1.1: work left behind, and peeks

Status: design agreed and built 2026-12-25; outcome in 10.10. Source: brainstorm with the user, a survey of other notch apps, and a second Lead Product Designer consult. Sizes in pt.

**Principle.** Tiny Crew is an instrument, not a shelf. An addition belongs only if it answers "what changed on this Mac while I was looking at another window?" for someone working with agents.

### 10.1 Scope

| In this design | Later, each as its own design | Cut |
| :--- | :--- | :--- |
| A. Changed and ahead counts on session rows | Keep-awake while agents work | Plan usage limits (see note) |
| B. Peeks: needs input, done, charger, low battery | Dev server ports in the open card | Bluetooth and Focus alerts |
| | Thermal and memory pressure warning | Music, file shelf, calendar, HUD replacement |
| | One countdown timer | Stopwatch |

- Plan usage limits: cut on the designer's claim that neither CLI keeps a local quota file, so it would need tokens and network calls. Not verified by anyone. coucou and CodeIsland both ship it as an opt-in, so revisit if users ask.
- Bluetooth needs a permission prompt. Focus has no public API that we know of.
- The other apps surveyed (boring.notch, Atoll, DynamicNotch: GPL-3.0; SuperIsland: no licence) are references for ideas only. No code is copied from them.

### 10.2 A. Work left behind on session rows

Agents leave uncommitted edits and unpushed commits. The row says so before you jump.

**Approaches**

| | 1. `git status` on expand (chosen) | 2. Watch each repository with FSEvents | 3. Link libgit2 |
| :--- | :--- | :--- | :--- |
| Freshness | On expand, then every 10 s while open | Live | On expand |
| Collapsed cost | None beyond today | One watcher per repository, wakeups on every agent edit | None |
| Dependencies | 0 | 0 | 1 |
| Verdict | Fits the budget and the existing `GitResolver` | Pays all day for a number only seen when open | Breaks the zero-dependency rule |

**Data**

- `GitResolver` keeps its `rev-parse` call and replaces `branch --show-current` with one `git --no-optional-locks -C <dir> status --porcelain=v2 --branch`. Still two child processes per directory, as today.
- From that output: `branch.head` gives the branch (`(detached)` maps to nil), `branch.ab +N -M` gives ahead, and every other non-comment line is one changed path (untracked files count, ignored files do not).
- `--no-optional-locks` matters: a plain `git status` refreshes the index and takes its lock, which can collide with an agent running git in the same worktree. Tiny Crew must stay read-only.
- `GitInfo` and `AgentSession` gain `changed: Int` and `ahead: Int?` (nil when the branch has no upstream).
- Freshness: the cache is already cleared on expand. While the card stays open, an answer older than 10 s is looked up again (`SessionStore` passes a maximum age with each lookup). Nothing changes while collapsed.
- Lookups for one directory that overlap share one `git` run.
- A `status` that fails or passes the 2 s timeout (very large repository) leaves the counts off; the branch then comes from `branch --show-current`, as before.

**Row**

- Line 2 becomes an `HStack(spacing: 6)`: the branch or worktree title, then the counts as plain words, "3 changed" and "2 ahead", 11 pt Regular, `textTertiary`.
- The counts keep their width; the branch middle-truncates first. Counts cap at "99+".
- Nothing is drawn for 0 changed, 0 ahead, no upstream, or a directory that is not a repository. No "clean" label.
- Monochrome only. No dots, no pills, no arrows, no middle-dot chain.
- The accessibility label gains the same words.

### 10.3 B. Peeks

A peek is the collapsed pill's right ear widening for a few seconds to say one thing, then going back.

**Approaches**

| | 1. Widen the right ear (chosen) | 2. Drop a banner below the notch | 3. System notification |
| :--- | :--- | :--- | :--- |
| Room | About 14 characters | Two lines | Plenty |
| Intrudes on | The menu bar band, right of the notch | The front window's title bar or tabs | Notification Centre |
| Permission | None | None | Notification prompt |
| Verdict | Stays in the bezel band, reuses the ear slide | Flashes over the user's work uninvited | Leaves the island, adds a prompt |

**Events**

| Peek | Fires when | Shows | Hold |
| :--- | :--- | :--- | :--- |
| Needs input | A session's state becomes Input | amber diamond + repository | 3.2 s |
| Done | A session goes from Working to Idle after 2 minutes or more of Working | check + repository | 2.4 s |
| Charger connected | Power source changes to AC | bolt + "78%" | 2.4 s |
| Charger removed | Power source changes to battery | battery outline + "78%" | 2.4 s |
| Low battery | Charge crosses 20%, then 10%, while on battery | amber battery outline + "Low 20%" | 2.4 s, 3.2 s at 10% |

- Session events come from comparing each published session list with the previous one. No new polling. A session that disappears does not fire Done: an exit is not known to be a finish.
- Power events come from `IOPSNotificationCreateRunLoopSource` and `IOPSCopyPowerSourcesInfo` (public IOKit, no permission, no polling). To be confirmed in the spike, task 41.
- The first session list after launch or after the display wakes sets the baseline and fires nothing.
- No peek while the card is open: the card already shows it.
- No sound.

**Who owns the right ear**

1. A session that needs input. The diamond is never hidden, not for one frame.
2. A peek.
3. The usual state mark and count.

- While any session needs input, Done, charger and 20% peeks are dropped. A 10% peek is appended to the right of the diamond and count.
- A new peek replaces the current one (140 ms cross-fade, ear retargets). There is no queue.
- The left ear and the runner never change.

**Layout and marks**

- Ear = 8 clearance + 8 x 8 mark + 5 gap + text + 10 pad, sized to its content, from 64 to a hard cap of 132. Text is 11.5 pt Medium, tabular digits, `textPrimary`, tail-truncated.
- Height stays 32 and the bottom radius stays 10. The pill never drops below the menu bar band.
- Marks are drawn in code in the stroke language of the Idle ring and the runner (1.5 pt, round caps): bolt, battery outline, check. Needs input reuses `StateGlyph`. No emoji, no SF Symbols mix.

**Motion**

- Enter: the ear widens with the existing ear spring (response 0.32, damping 0.92). Content follows after 45 ms: opacity 0 to 1 and x -6 to 0 over 160 ms ease-out, clipped by the island shape so it appears from behind the notch.
- Hold: static.
- Leave: content fades in 110 ms (x 0 to -4) while the ear retracts on a critically damped spring (response 0.24, damping 1.0), so it never bounces into the notch.
- Reduce Motion: the ear snaps and the content fades over 150 ms.

**Controls and accessibility**

- Right-click menu gains "Show Alerts", checked by default, remembered in `UserDefaults`. A peek puts a repository name on screen, which matters when sharing the screen.
- Hovering or clicking a peek behaves as on the plain pill: it opens the card.
- Each peek posts a VoiceOver announcement with the same words.

**Structure**

- `TinyCrewCore/Peek.swift`: the peek value, the session-transition rule, the power rule and the arbiter (priority, replace, drop while input), as pure functions with an injected clock, like `ExpandTrigger`.
- `TinyCrew/PowerSource.swift`: the IOKit reader.
- `TinyCrew/PeekMarks.swift`: the three marks.
- `IslandLayout.collapsed` takes the ear width instead of a flag.

### 10.4 Engineering deviations from the designer's reply

1. **Panel width.** The reply sizes the panel once to a fixed 357 for any peek. Click-through on transparent panel pixels is still unchecked (section 2g), and that area sits over menu bar icons. The panel is instead sized to the peek's own ear width in one step before the animation and back in one step after, as the ear slide already does.
2. **Hover dwell.** The reply shortens the dwell to 60 ms during a peek. It stays 180 ms, so the trigger keeps one rule.
3. **Colour.** The reply draws the bolt and the check in `#32D74B`. In Tiny Crew green means an agent is executing, and a finished agent is the opposite. Bolt and check are `textPrimary`; amber stays for input and low battery.
4. **Wording.** "3 changed", not "3 dirty".
5. **Git cache.** The reply assumes git runs only on expand. It also runs once when a directory is first seen while collapsed. That stays, and now includes the `status` call.
6. **Open-card battery text.** The reply adds inline "Low 15%" text to the open card. Left out of this design.

### 10.5 Budget

| Work | Collapsed | Expanded |
| :--- | :--- | :--- |
| Git | Unchanged: 2 child processes once per new directory | 2 per directory on expand, then 2 per directory every 10 s |
| Session transitions | A comparison on each publish | none (no peeks while open) |
| Power | Notification driven, no timer | same |
| Peek animation | A few seconds per event | none |

The section 4a budgets must still hold.

### 10.6 Risks and failure modes

| Risk | Mitigation |
| :--- | :--- |
| `git status` is slow on a very large repository | 2 s timeout, counts left off, branch kept. Measured in task 37 |
| `git status` interferes with an agent's own git commands | `--no-optional-locks`; test that `.git/index` is not rewritten |
| A widened ear covers menu bar icons beside the notch on a crowded menu bar | 132 cap, at most 3.2 s, "Show Alerts" off switch. Check on the real display in task 46 |
| Needs input is known only for Orca-hosted sessions and Orca is polled every 30 s while collapsed | The peek can be up to 30 s late and never fires for other agents. Stated in the README |
| Working and Idle flap between turns | Done needs 2 minutes of Working first |
| A session whose state is wrong produces a wrong peek | Peeks only repeat what the row would show; no new inference |
| A peek shows a repository name during screen sharing | "Show Alerts" switch. No public Focus API to detect it automatically |
| IOKit power notifications behave differently than assumed | Spike first (task 41); fall back to reading the power source on the existing 5 s session tick |

Rollback: each part is additive. Turning "Show Alerts" off removes B at run time; reverting the `GitResolver` change removes A.

### 10.7 Definition of Done

1. `swift test` passes, including the new tests.
2. In a session's repository, `touch x` then expand: the row shows "1 changed" within 2 s. With the card pinned open, a second new file shows as "2 changed" within 12 s. A local commit on a branch with an upstream shows "1 ahead".
3. `.git/index` has the same modification time before and after an expand.
4. Unplugging and plugging the charger each produce one peek with the right percentage, which leaves by itself.
5. An Orca session that starts waiting produces an Input peek within 30 s. A session that works for over 2 minutes and stops produces a Done peek within 5 s.
6. While a session needs input, unplugging the charger produces no peek and the diamond stays put.
7. With "Show Alerts" off, none of 4 to 6 produce a peek.
8. Reduce Motion: the ear snaps and the content fades.
9. The section 4a budgets hold on the release build, collapsed and idle.

Verification command: `swift build && swift test` from `/Users/sendotjiamis/Documents/tiny-crew`, plus the manual checks 2 to 9.

### 10.8 Tasks

Test first for every task with a test file.

| # | Task | Files | Verify |
| :--- | :--- | :--- | :--- |
| 35 | Parse `status --porcelain=v2 --branch` output into branch, changed and ahead: a pure function | `GitInfo.swift`, `GitInfoTests.swift` | Tests on canned output: clean, 3 changed, untracked, ahead 2, no upstream, detached |
| 36 | `GitResolver` uses the `status` call with `--no-optional-locks`; answers carry an age and are looked up again after 10 s when asked with a maximum age | `GitInfo.swift`, `GitInfoTests.swift` | Temp repository test: counts are right, and the index modification time is unchanged |
| 37 | Carry `changed` and `ahead` through `AgentSession` and `SessionStore`; refresh while expanded | `AgentSession.swift`, `SessionStore.swift`, `SessionStoreTests.swift` | Test with a fake resolver; time `git status` on the largest local repository and record it here |
| 38 | Row line 2 with the counts, truncation order and accessibility label | `SessionRow.swift`, `SessionPresentation.swift` | DoD 2; a long branch name truncates before the counts |
| 39 | Session-transition rule: Input and Done peeks from two session lists and a record of when each session started working | `Peek.swift`, `PeekTests.swift` | Tests: to Input fires; Working for 1 minute then Idle does not; 2 minutes does; a vanished session does not; the first list fires nothing |
| 40 | Power rule: charger and threshold peeks from two power readings | `Peek.swift`, `PeekTests.swift` | Tests: AC to battery, battery to AC, 21 to 20, 11 to 10, 20 to 19 fires nothing, charging never fires Low |
| 41 | Spike, then `PowerSource`: IOKit notification and reading | `PowerSource.swift` | Unplug and plug: one log line each with the same percentage as `pmset -g batt` |
| 42 | Arbiter: hold times, replace, drop while input, append at 10%, off switch | `Peek.swift`, `PeekTests.swift` | Tests with an injected clock for each rule in "Who owns the right ear" |
| 43 | `IslandLayout.collapsed` takes an ear width; ear width from peek content, 64 to 132 | `IslandLayout.swift`, `IslandLayoutTests.swift` | Existing layout tests pass; new tests for the clamp |
| 44 | Marks: bolt, battery outline, check | `PeekMarks.swift` | Preview beside the four state glyphs at 8 x 8 |
| 45 | Peek view and motion in the right ear; one-step panel resize before and after | `IslandView.swift`, `IslandPanel.swift` | DoD 4, 5, 6 and 8 |
| 46 | "Show Alerts" menu item, VoiceOver announcement, README (what it reads, limits) | `IslandPanel.swift`, `README.md` | DoD 7; the peek does not hide a menu bar icon that matters on the real display |
| 47 | Full DoD pass and budget measurement | none | All nine checks recorded as pass |

### 10.9 Open questions

1. A branch with no upstream shows no ahead count. Agent worktrees often sit on such branches, so "not pushed" there may be worth a label.
2. A click on an Input or Done peek opens the card. It could jump straight to that session instead.
3. Bolt and check are white, not green (deviation 3). The designer asked for green.

### 10.10 Outcome

Built as designed, with these additions: `TinyCrew --peeks` shows every kind of peek once, and `TinyCrew --dump` prints the counts and the power reading.

| Check | Result |
| :--- | :--- |
| `swift test` | 78 tests pass (57 before) |
| Counts on real sessions | `--dump` showed "18 changed" for this repository and matching counts for two others |
| Index untouched (DoD 3) | Covered by a test that compares `.git/index` modification times |
| `git status` cost | 20 ms per call in this repository. Not measured on a very large one |
| Row layout | Rendered offscreen: counts sit after the branch, a long branch truncates in the middle first, "99+" cap works |
| Peeks on the real menu bar | All five kinds seen in screenshots of `--peeks`: sized to content, a long name truncated at the 132 cap, ear back to 44 afterwards |
| Input owns the ear (DoD 6) | With `--demo --peeks`: charger, 20% and Done peeks did not show; the 10% peek sat after the diamond and count |
| Power reading | Matches `pmset -g batt` (23% and 20%, on battery). The notification fires about once a minute on battery |
| Budget | Release build, collapsed, 60 s: 0.40 s of CPU (0.67%), 15 MB footprint |

Needs a person:

- Plugging and unplugging the charger (DoD 4). The rule is tested and the reader is checked, but no real charger event was seen.
- A real Input and a real Done peek from live sessions (DoD 5). Only sample peeks were seen.
- The "Show Alerts" switch in the right-click menu (DoD 7), Reduce Motion (DoD 8) and VoiceOver.
- The 10 s refresh of counts while the card stays pinned open (DoD 2). The open card itself was later seen on the real screen with "tiny-crew 19 changed"; two earlier screenshots had shown it closed, most likely dismissed by a click elsewhere.
- In a full-screen Space, 3 of about 60 screenshots showed the notch band with nothing of the island drawn, while the window server listed its window as on screen. The next screenshot showed it again. Cause unknown; not known whether it predates v1.1.
- Whether a click passes through to a menu bar icon beside a widened ear.

## 11. Menu bar overflow: spike, not built

Asked 2026-12-25: list the menu bar icons that do not fit and open them from Tiny Crew.

- Hiding or rearranging other apps' icons is out: no public API, Ice has open "stopped working" reports on macOS 27, and Hidden Bar's README says macOS 27.4 blocks it (a private entitlement, consolelabs/hidden issue 646).
- Read-only spike on macOS 27.4 (Accessibility API, scripts kept outside the repository):
  - All icons live under one process, `MenuBarAgent`. Each is a group with a position, a pressable action and the owning app's name. Apps no longer expose `AXExtrasMenuBar` themselves.
  - With 12 extra 70 pt items added, macOS showed its own "Show Hidden Menu Bar Items" button (18 pt, at x 966.5) and listed the hidden items stacked at one position.
  - So macOS 27 already has the overflow menu this feature would add. Not building it for macOS 27.
- macOS 14 to 26 has no such button. The Accessibility tree differs there and was not tested.
- Useful for section 10: on a full menu bar the first icon starts 49 pt right of the notch. The usual 44 pt ear fits in that gap; a peek up to 132 pt does not, and covers up to 83 pt of icons while it shows.

## 12. Keep awake while agents work

Status: built 2026-12-25. The user said "continue" after the design was presented in chat; the design is recorded here.

**Why.** A long agent run in a plain terminal can be cut off by idle sleep. Checked on this Mac first: Orca runs `caffeinate -i -s` and Claude.app holds its own assertion, so this only helps agents run outside such apps.

**Approaches**

| | 1. Automatic, while a session is Working (chosen) | 2. Manual "keep awake for 1 hour" | 3. Both |
| :--- | :--- | :--- | :--- |
| Attention needed | None | Each time | Some |
| Depends on | Working state being right | Nothing | Both |
| Verdict | Uses what only Tiny Crew knows | Duplicates existing tools | More settings for little gain |

**Rule** (`TinyCrewCore/KeepAwake.swift`, pure, tested)

- Switch: "Keep Awake While Agents Work" in the right-click menu, off by default, in `UserDefaults`.
- Hold while any session is Working. Live does not count (an idle `aider` would block sleep all day) and Input does not count (the agent is stopped until the user returns).
- Release 2 minutes after the last session stops working.
- On battery below 20%, release at once and do not hold: a session stuck on Working must not flatten the battery.

**Mechanism**

- `ProcessInfo.beginActivity(.idleSystemSleepDisabled)`. It shows in `pmset -g assertions` as `PreventUserIdleSystemSleep`. Only idle system sleep is blocked: the display still sleeps and closing the lid still sleeps the Mac. macOS drops it when Tiny Crew exits.
- While the switch is on, session polling continues with the display asleep or absent (metrics and the runner still stop). Without that, Tiny Crew would never see the agent finish and would hold the Mac awake for ever. This is the one exception to "no work while out of sight".

**Surface**

- Collapsed: nothing.
- Open card header: an 8 x 8 ring with a centre dot (1.25 stroke), 6 left of the summary text, `textSecondary`, `textTertiary` while the summary says a session needs input. Hidden when not holding. No cup, no colour.
- The header's accessibility label gains "keeping the Mac awake".

**Checked**

| Check | Result |
| :--- | :--- |
| `swift test` | 82 tests pass; 4 cover the rule (linger, resume, off, battery floor) |
| Battery floor, live | With the switch on, 4 sessions working and the battery at 16%, Tiny Crew held no assertion |
| The API | A separate script making the same call showed `PreventUserIdleSystemSleep` and released it |

| The hold, live | On the charger with the switch on and 3 sessions working: `pmset -g assertions` listed Tiny Crew with `PreventUserIdleSystemSleep`, the header showed the mark, and the assertion was gone after quitting |
| Budget | Release build, collapsed, switch off, 30 s: 0.23 s of CPU (0.77%), 16 MB |

Needs a person: the release 2 minutes after the agent stops, the behaviour with the display asleep, and the menu switch itself (the tests above set the switch from the command line with `-keepAwake YES`).

## 13. Local server ports in the open card

Status: built 2026-12-25.

**Why.** Agents and people leave `npm run dev` running. The open card answers "what is still listening?".

**Approaches**

| | 1. Scan listening sockets on expand, filter by port and folder (chosen) | 2. Only processes descended from a session | 3. Run `lsof` |
| :--- | :--- | :--- | :--- |
| Finds servers whose session has ended | Yes | No, and those are the forgotten ones | Yes |
| Noise | Needs a filter | Little | Needs the same filter |
| Cost | 19 ms in-process, only while the card is open | Similar | A child process per scan |

**Filter.** Measured on this Mac: 24 listening sockets, none of them a development server. Agents, Orca, Antigravity and Claude.app listen on ephemeral ports; AirPlay, Orca and an MCP server sit on registered ports but were started by launchd in "/". So a port is listed when it is in 1024 to 49151 and its process's working directory is known and is not "/". The lsof approach from the designer's reply (only pids `ProcessScanner` already tracks) would have missed servers, which run as children or in other terminals.

**Surface**

- Collapsed: nothing. Nothing is scanned while collapsed.
- Open card: one 28 pt strip between the session list and the load footer, under a 1 pt divider: "Ports" (10.5 pt Semibold, tertiary, sentence case), then up to three chips (":3000", 11 pt SF Mono Medium, 20 high, radius 5, badge fill and stroke), then "+2" when there are more. No strip at all when nothing is listening. Monochrome, no status dots.
- Click a chip: the card closes and `http://localhost:<port>` opens in the browser.
- Scanned when the card opens and every 5 s while it stays open.

**Cut from the designer's reply:** right-click to copy the URL or terminate the process. Killing a process from a glance surface is a destructive action that deserves its own design.

**Checked**

| Check | Result |
| :--- | :--- |
| `swift test` | 85 tests pass; 3 new (filter, chip overflow, scan finds a socket the test itself listens on) |
| Scan against `lsof` | Same 24 sockets; 19 ms |
| Real server | `python3 -m http.server 8123` in a folder appeared as ":8123" in the open card on the real screen, beside a ":4392" already running on this Mac |
| Demo | `--demo --expanded` shows ":3000" and ":5173" |

Needs a person: clicking a chip, and the strip appearing or going while the card stays open.

## 14. Heat and memory warning

Status: built 2026-12-25.

**Why.** With several agents and a build running, a Mac can feel slow at 45% CPU because it is throttling for heat or short of memory. The CPU readout does not explain that.

**Approaches**

| | 1. Exception only: silent when fine, a word and a peek when not (chosen) | 2. Permanent memory and temperature gauges | 3. A warning row in the card |
| :--- | :--- | :--- | :--- |
| Card height | Unchanged | Unchanged, footer gets crowded | +28 when shown |
| Cost | Two system notifications, no polling | A timer | Same as 1 |
| Verdict | Says something only when there is something to say | Section 8 already cut these readouts | A second kind of row competes with sessions |

**Rule** (`TinyCrewCore/Strain.swift`, pure, tested)

- Hot: `ProcessInfo.thermalState` is serious or critical, the levels at which macOS reduces performance.
- Memory low: the kernel's `kern.memorystatus_vm_pressure_level` is warning or critical. Changes arrive through a Dispatch memory pressure source.
- A peek fires when strain starts or gets worse: "Running hot" (critical at the critical thermal level, so it shows even beside a session that needs input) and "Memory low". Easing off fires nothing.

**Surface**

- Collapsed: only the peek. Mark: an 8 x 8 amber triangle outline, 1.25 stroke.
- Open card: one amber word in the header's left wing, 14 from the edge, 10.5 pt Semibold: "Hot", or "Memory" when it is not hot. Nothing when neither holds. The header's accessibility label gains the sentence.
- Only about 45 pt is free beside the runner, which is why it is one word.

**Checked**

| Check | Result |
| :--- | :--- |
| `swift test` | 89 tests pass; 4 new for the rule |
| Live reading | This Mac was at memory pressure level 2 (warning) with thermal nominal; `--dump` printed "memory low" |
| Header word | "Memory" seen in amber in the open card on the real screen |
| Peeks | "Running hot" and "Memory low" seen with `--peeks` |

Needs a person: a real change of state (the peek firing when pressure starts, the word going when it ends), and any hot state, which could not be produced.

Open question: memory pressure at the warning level may be common on a Mac running many agents. If the word is there most of the time it stops meaning anything; showing it only at the critical level is the alternative.

## 15. Countdown timer

Status: built 2026-12-25. The last item of the v1.1 roadmap.

**Why.** In full-screen work the menu bar clock is hidden, and the island is the one thing always on screen. It also gives the island something to show when no agent is running.

**Approaches**

| | 1. One countdown with three presets (chosen) | 2. Several timers, custom lengths, pause | 3. Stopwatch as well |
| :--- | :--- | :--- | :--- |
| UI | Three menu items and Cancel | A settings surface | A ticking readout |
| Verdict | Enough for a focus block or a break | Becomes a timer app | Section 8 bans ticking seconds while collapsed |

**Behaviour**

- Right-click, Timer: 15, 25 or 45 Minutes, and Cancel Timer. Starting one replaces a running one. No pause, no custom length, not kept across a relaunch.
- A timer is an end time on the wall clock (`TinyCrewCore/Countdown.swift`), so it keeps time through sleep and needs no ticking of its own. One that runs out during sleep ends on wake.
- When it runs out: the "Glass" system sound and a "Timer done" peek that always shows, even beside a session that needs input, because the user asked for it. This is the only sound Tiny Crew makes.

**Surface**

- Collapsed, no sessions: the right ear is 52 wide with a 7 x 7 ring that empties (1.5 stroke, `textSecondary`) and whole minutes rounded up ("24m", 12 pt Semibold). Redrawn once a minute. In the last minute it counts seconds and the ring turns amber.
- Collapsed, with sessions: nothing. Sessions own the ear; only the finish peek appears.
- Open card: "18:40" in the header's left wing, 11 pt SF Mono Medium, `textSecondary`.

**Deviations from the designer's reply**

1. The clock sits in the left wing, not beside the summary. The right wing has 77 pt and "1 needs input" alone takes about 75.
2. That wing is also where "Hot" or "Memory" goes (section 14). With a timer running the timer has it; strain still has its peek and its accessibility sentence.
3. No click on the clock to pause or cancel. Cancel is in the menu.
4. A sound on finish, which the reply did not mention. A silent 3 s peek is too easy to miss for something the user set deliberately.

**Checked**

| Check | Result |
| :--- | :--- |
| `swift test` | 93 tests pass; 4 new (remaining time, both labels, the finish peek) |
| Collapsed, on screen | `--empty --timer 1.15`: "2m", then "55s" and "25s" with an amber ring, then the ear retracted |
| Finish | `--empty --timer 0.08`: "Timer done" peek seen, ear retracted afterwards |
| Open card | `--timer 25 --expanded`: "24:59" in the left wing beside the runner |

Needs a person: the Timer menu itself, hearing the sound, and a timer that ends while the Mac is asleep.

