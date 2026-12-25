# DeskBar

A native macOS taskbar replacement built with Swift and AppKit. Sits at the bottom of your screen and shows your running windows — click to switch, right-click for a Dock-style menu.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue) ![Swift](https://img.shields.io/badge/Swift-5.9-orange) ![License](https://img.shields.io/badge/license-MIT-green)

## Why

macOS doesn't have a Windows-style taskbar — the Dock shows apps, not windows. If you work with many windows across multiple apps, switching between them means Cmd+Tab, Mission Control, or clicking through stacks. DeskBar gives you a persistent bottom bar with one button per window, so you always know what's open and can switch with a single click.

This fork supports optional window placement through Rift. The default placement mode works without Rift.

## Features

- **Three-zone layout** — Launcher (pinned apps) | Task Zone (windows) | Running-App Tray
- **System resource widget** — collapsible MEM/CPU/GPU widget with per-metric toggles and Activity Monitor history shortcuts
- **Per-window switching** — click a task button to raise that specific window, not all windows from the app
- **AltTab-style window switcher** — Option+Tab cycles individual windows with a bold glass thumbnail overlay
- **Dock-style right-click menus** — task and launcher menus expose windows plus Show All Windows, Hide, Quit, and launcher options
- **Real-time updates** — windows appear/disappear as you open/close them, no polling lag
- **Multi-monitor** — taskbar on every display, each showing only that display's windows
- **Hover thumbnails** — live window previews via ScreenCaptureKit (requires Screen Recording permission)
- **Window grouping** — optionally group windows by app with expandable groups
- **Drag reorder** — rearrange task buttons, pinned items hold position across activations
- **Persistent app order** — optionally remember app positions across launches and share the order across displays
- **App placement** — open or bring an app to the display where you clicked, with per-app exceptions
- **Minimized windows** — restore individual windows from the tray
- **Settings** — configurable full-width/compact layouts, shortcuts, appearance, Dock behavior, launchers, and blacklist
- **Dock coexistence** — three modes (independent, auto-hide, hidden) with crash-safe restore
- **Start at login** — LaunchAgent-based, no Developer ID required
- **Blacklist** — hide apps you don't want in the taskbar
- **Badges** — show a dot or the unread count supplied by the Dock
- **Smooth animations** — fade in/out on window appear/disappear
- **Accessibility graceful degradation** — works in reduced mode without AX permission

## Install

```bash
# Clone and build
git clone https://github.com/adamwojtkiewicz/deskbar.git
cd deskbar
swift build -c release

# Package into .app bundle
bash scripts/package.sh

# Install
ditto .build/release/DeskBar.app /Applications/DeskBar.app
```

Then open `/Applications/DeskBar.app`. Use `ditto` rather than `cp -r` so the
code signature survives the copy intact.

## First Launch

1. **Accessibility permission** — an amber banner will appear. Click it to open System Settings, then add DeskBar under Privacy & Security > Accessibility.
2. **Screen Recording permission** (optional, for hover and switcher thumbnails) — System Settings > Privacy & Security > Screen Recording > add DeskBar.
3. **Gear icon** in the menu bar — access Settings or Quit.

Rebuilding and reinstalling does *not* cost you those grants, as long as the
bundle is signed with a persistent certificate -- see [Code signing](#code-signing).
If you do need to start over:
```bash
tccutil reset Accessibility com.deskbar.app
tccutil reset ScreenCapture com.deskbar.app
```

## Code signing

macOS remembers an Accessibility or Screen Recording grant by the app's
*designated requirement*, not by its path. An ad-hoc signature (`codesign -s -`)
has no certificate to anchor that requirement to, so every rebuild looks like a
different app and macOS asks for permission all over again.

`scripts/package.sh` therefore signs the bundle with a persistent local
certificate, and verifies afterwards that the identifier and designated
requirement came out exactly as configured -- a mismatch fails the package
rather than handing you a bundle that will silently ask for approval again. The
identity lives in `config/signing.env` as the SHA-1 fingerprint from
`security find-identity -v -p codesigning`.

On a machine without that certificate, packaging warns loudly and falls back to
ad-hoc signing so a fresh clone still builds. Set `DESKBAR_REQUIRE_SIGNING=1` to
make that a hard failure instead.

To use your own certificate, create a self-signed code signing certificate in
Keychain Access (*Certificate Assistant > Create a Certificate*, type *Code
Signing*, self-signed), then point the config at it. The requirement has to be
read back off a bundle your certificate actually signed rather than assembled by
hand, so this is a two-step bootstrap:

```bash
# 1. Copy the 40-hex fingerprint of your certificate
security find-identity -v -p codesigning

# 2. In config/signing.env, set DESKBAR_SIGN_IDENTITY to that fingerprint and
#    leave DESKBAR_SIGN_DESIGNATED_REQUIREMENT empty. An empty requirement
#    skips the requirement check, which is what makes this first package
#    possible before the expected value is known.

# 3. Package, then read back the requirement your certificate produced
swift build -c release
bash scripts/package.sh
codesign -d -r- .build/release/DeskBar.app   # copy the exact 'designated =>' line

# 4. Paste that line into config/signing.env as
#    DESKBAR_SIGN_DESIGNATED_REQUIREMENT, and repackage to confirm it passes
bash scripts/package.sh
```

Leaving the requirement blank permanently is not the same thing: the check is
the only guard that a certificate swap has not quietly changed the identity your
existing grants are keyed to. Switching certificates does change the designated
requirement, so the permissions have to be granted once more after a switch.

## Usage

| Action | What happens |
|--------|-------------|
| **Click** a task button | Raises that specific window |
| **Right-click** a task button | Dock-style menu: window list, Show All Windows, Hide, Pin, Blacklist, Quit |
| **Click** the Apps button | Opens the macOS Apps launcher |
| **Click** a launcher icon | Activates the app (launches if not running) |
| **Right-click** a launcher icon | Dock-style menu: app-specific actions, window list, Options, Show All Windows, Hide, Quit |
| **Option+Tab** | Opens the window switcher and advances to the next window |
| **Shift+Option+Tab** | Moves backward in the window switcher |
| **Release Option** | Activates the highlighted window |
| **Escape** while switching | Cancels the switcher without changing windows |
| **Apps launcher shortcut** | Opens the macOS Apps launcher; defaults to Control-Option-Return and can be changed in Settings |
| **Hover** a task button | Shows live window thumbnail (if Screen Recording granted) |
| **Middle-click** a task button | Closes that window |
| **Click a tray icon** | Activates the app, or reopens it if it is running without windows |
| **Drag** task buttons | Reorder; dragged items hold position |
| **Gear icon** in menu bar | Open Settings or Quit |

## Settings

Accessible via the gear icon in the menu bar.

| Tab | Options |
|-----|---------|
| General | Start at login, Dock mode |
| Appearance | DeskBar layout, taskbar height, icon size, font size, max button width, show titles, thumbnail size, reset sliders |
| Behavior | App placement and exceptions, fixed app order, unread counts, hover delay, grouping by app or screen side, drag reorder, middle-click closes, attention/progress indicators, activity mode, show over full-screen, multi-monitor, Alt-Tab / Option-Tab, Apps launcher shortcut |
| Widgets | System resource widget on/off, display pinning, memory/CPU/GPU metric toggles |
| Launcher | Manage pinned apps |
| Blacklist | Manage hidden apps |

**Icon size** adjusts taskbar, launcher, and tray icons from 24 to 48 pt. DeskBar leaves 4 pt above and below each icon. If the bar is too short, the slider shows the size in use alongside your selection. Raising the bar restores the selected size automatically.

### App placement with Rift

Choose **Settings → Behavior → App placement**. With two or more displays, this affects pinned app clicks, the running-app tray (including overflow), and minimized window buttons. Ordinary task buttons still address their individual windows.

| Mode | On click |
|---|---|
| Default | Use DeskBar's usual launch or activation behavior. |
| Open on clicked display | Move a newly opened window to the clicked display. Existing windows keep their positions. |
| Open or move to clicked display | Prefer a window already on the clicked display's active workspace. Otherwise bring one window, preferring the focused or frontmost one, to that display. |

**Exceptions** lists apps that keep normal placement. Choose **Add Application…** to select one or more apps. Click a checked name to remove it. Excluding an app preserves any workspace rule you already have for it.

Placement uses the Homebrew installation of `rift-cli` and global workspaces, tested against the 0.9.4 query format. DeskBar records the display at click time. A window may briefly appear on its original display before Rift moves it. A move changes the window's workspace to the one active on the destination. DeskBar leaves the Rift configuration alone. If Rift is unavailable or cannot uniquely identify the window, DeskBar falls back to normal activation. Unmanaged windows, full-screen surfaces and windows created after the launch timeout may stay on their original display.

### Task buttons

In **Settings → Behavior**, turn on **Keep apps in a fixed order** to keep the order after quitting and reopening an app. Dragging a button updates the shared app order. Turn off **Group windows by screen side** to keep a single row when windows are tiled. **Show unread counts on app icons** checks the Dock approximately every five seconds and requires Accessibility access. An app that supplies only a dot has no count to display.

## Requirements

- macOS 14.0+
- System frameworks for core features. Optional Rift CLI for display placement.
- No Xcode required — builds with Swift Package Manager

## Architecture

Pure AppKit, no SwiftUI. Key components:

- **TaskbarPanel** — `NSPanel` with `.nonactivatingPanel` at `.statusBar` level
- **WindowManager** — two-tier storage (authoritative + provisional), AXObserver + CGWindowList polling
- **AccessibilityService** — `_AXUIElementGetWindow` via dlsym with frame-matching fallback
- **ThumbnailService** — ScreenCaptureKit capture with 2s cache
- **WindowSwitcherService** — global Option+Tab event tap, glass overlay, and deferred per-window activation
- **DockManager** — three-mode Dock control with watchdog LaunchAgent for crash recovery

## License

MIT
