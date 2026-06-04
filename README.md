# CoolDown 🐾

A playful but firm **break reminder for macOS**. After you've worked continuously
for a while (default 3 hours), a big animated companion — a cat or a dog — appears
across **all** your displays, dims the screen, and nudges you to take a real break.
When the break timer ends, it disappears and you carry on.

This is **v1**: a free, soft-enforcement reminder (you can skip a break). A stricter
screen-lock mode and an AI companion are planned for later.

## Features

- **Menu-bar app** (no Dock icon). Shows your current session time.
- **Smart session tracking** — counts only *active* time; if you step away long
  enough it auto-resets (you already took a break).
- **All-monitor overlay** with a procedurally-animated companion that walks, sits,
  stretches, and roams. Handles monitors being plugged/unplugged mid-break.
- **Pick your animal** (cat or dog) and tune session length, break length, and the
  idle threshold in Settings.
- **Soft / Strict** enforcement: soft shows a Skip button; strict hides it and waits
  out the timer.
- **Launch at login** toggle.

## Build & run

### Option A — no Xcode required (Command Line Tools only)

```sh
./build.sh
open build/CoolDown.app
```

Look for the **paw icon** in your menu bar. Use **Take a break now** to preview the
overlay immediately.

### Option B — with full Xcode

```sh
brew install xcodegen
xcodegen generate
open CoolDown.xcodeproj   # then press ⌘R
```

Requires macOS 14+.

## Try it quickly

In **Settings…**, set *Work session* to 5 min and *Idle counts as a break after*
to 1 min, then either wait or use **Take a break now**. The companion appears on
every screen with a countdown; "Skip break" (soft mode) or the timer dismisses it
and resets your session.

## Project layout

```
Sources/
  CoolDownApp.swift        App entry, MenuBarExtra, menu items
  AppModel.swift           Wires tracker -> break -> overlay
  SettingsStore.swift      Preferences (UserDefaults) + launch-at-login
  SettingsView.swift       Settings window
  UsageTracker.swift       Active-time tracking via system idle detection
  BreakController.swift     Break lifecycle + countdown
  OverlayWindowManager.swift  One full-screen window per display
  BreakOverlayView.swift   Dim + companion + countdown + Skip
  AnimalScene.swift        SpriteKit behavior loop (walk/sit/stretch/idle)
  AnimalArt.swift          Procedural Core Graphics frames (placeholder art)
Resources/Info.plist       LSUIElement (menu-bar agent), bundle metadata
build.sh                   swiftc build -> build/CoolDown.app
project.yml                XcodeGen spec (optional, for full Xcode)
```

### Realistic animals (frame pipeline)

The cat is a **real photo, animated from video**. `tools/frames.swift` takes
green-screen clips, cuts out the cat per frame with Apple's Vision framework, and
normalizes every frame onto a shared canvas (feet bottom-centered) so they play as
an in-place cycle. `AnimalScene` then walks/sits/roams the cat using those frames.

Regenerate frames from new clips:

```sh
swiftc -O tools/frames.swift -o /tmp/frames
/tmp/frames Resources/Animals/cat \
  "/path/to/walk.mp4::walk::24::64::2" \
  "/path/to/sit.mp4::sit::6::114::6"        # "video::label::startFrame::endFrame::step"
./build.sh
```

Fallbacks if no frames exist: a single cutout photo (`Animals/<animal>.png`, with
runtime background removal for plain photos), then a procedural drawing. The **dog**
currently has no clips, so it uses the procedural drawing until you add `dog` videos.

## Roadmap (not in v1)

- Strict **kiosk lock** (block Cmd-Tab / force-quit during breaks).
- **AI companion**: a mini animal that follows the cursor, talks, and answers
  questions about what's on screen.
- **iOS** version.
