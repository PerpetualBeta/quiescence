# Quiescence

A native macOS menu bar app that hides or quits apps after you stop using them for a set time.

<img src="assets/settings.png" width="595" alt="Quiescence settings: the Pause all timers switch, then one card per app with its Hide after and Quit after pickers">

## What it does

- Sits in the menu bar as a moon icon; it lightens when timers are paused
- Add apps from the running list or from /Applications
- Each app has a Hide timer and a Quit timer. Turn on either or both, each from 1 to 1440 minutes of idle time
- Hiding does not reset idle time. With Hide after 10 and Quit after 60, an idle app is hidden at 10 minutes and quit at 60
- An app's idle time starts when it stops being the frontmost app
- Quiescence never hides or quits the frontmost app, whatever its timeout
- Quit asks the app to quit politely. If the app refuses (for example, it has an unsaved document), Quiescence waits one more full timeout before it asks again
- Updates via Sparkle; a Check for Updates… item sits in the menu

Requires macOS 14 or later. Universal binary (Apple silicon and Intel).

## Installation

Two formats on every release — both signed and notarised, pick whichever suits:

- **[Installer (`.pkg`)](https://github.com/PerpetualBeta/quiescence/releases/latest/download/Quiescence.pkg)** — recommended for first-time installs. Double-click to run; macOS Installer places the app in `/Applications` without quarantine or App Translocation.
- **[Download (`.zip`)](https://github.com/PerpetualBeta/quiescence/releases/latest)** — unzip and drag `Quiescence.app` to your Applications folder.

Or install it with [Homebrew](https://brew.sh):

```sh
brew install --cask perpetualbeta/jorvik/quiescence
```

## Building from source

Quiescence is a Swift app with no dependencies beyond macOS system frameworks. No Xcode project is required.

The build is driven by the shared [`release.mk`](https://github.com/PerpetualBeta/jorvik-release) Make include, so `jorvik-release` has to be checked out **beside this repo** — the Makefile looks for it at `../jorvik-release/`. macOS ships GNU Make 3.81 as `make`, which is too old, so `gmake` comes from [Homebrew](https://brew.sh).

```bash
brew install make   # GNU Make 4+, if you do not already have gmake
git clone https://github.com/PerpetualBeta/jorvik-release.git
git clone https://github.com/PerpetualBeta/quiescence.git
cd quiescence
gmake build
open .build/Quiescence.app
```

The icon is generated, not stored art: `generate_icon.swift` draws it (the Jorvik brand plate with a moon glyph), `iconutil` packs the iconset into `AppIcon.icns`.

## Defaults and storage

- Rules live in the `cc.jorviksoftware.Quiescence` defaults domain, key `rules`, as JSON.
- An install that predates the release bundle id (`local.quiescence`) migrates its rules across on first launch. The old domain is left untouched.
- Diagnostic logging is off by default: `defaults write cc.jorviksoftware.Quiescence debugLogging -bool YES` writes timestamped lines to `~/Library/Logs/Quiescence/quiescence.log` (rotates at 4 MB, keeps one previous generation).

---

Quiescence is provided by [Jorvik Software](https://jorviksoftware.cc/). If you find it useful, consider [buying me a coffee](https://jorviksoftware.cc/donate).
