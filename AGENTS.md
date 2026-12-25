# DeskBar fork

Use `adamwojtkiewicz/deskbar` for all DeskBar development and local installations. The canonical branch is `origin/main`. Keep changes in this fork, including changes first tested locally. Do not send changes or open pull requests against the parent project unless the owner explicitly requests it.

## Workflow

1. Check the working tree, branch and remote before editing. Preserve unrelated work. Keep local preferences, machine identifiers, signing credentials and build products out of Git.
2. Run `swift test` and check the affected behavior. For changes to display placement, use disposable test windows and verify the selected window, display, and workspace. Avoid moving the user's windows for tests.
3. Commit the tested source to this fork. Integrate changes without rewriting shared history. Check that the installed build comes from the same source revision.
4. For an app update, back up the existing bundle and preferences. Build with `swift build -c release` and package with `bash scripts/package.sh`. Verify with `codesign --verify --strict .build/release/DeskBar.app`. Preserve the existing signing identity when available. Ad-hoc signing can require macOS permissions again.
5. Stop DeskBar gracefully, wait for it to exit, install with `ditto`, and restart it using its existing launch method. Check for one running instance, the expected display panels and preserved preferences. Never grant permissions on the user's behalf.

## Repo reference

- `Sources/DeskBar/App/` - `AppDelegate`, single-instance lock, permissions
- `Sources/DeskBar/Services/` - `WindowManager` (window list), `AccessibilityService`, `ThumbnailService`, `WindowSwitcherService` (Option+Tab), `DockManager`
- `Sources/DeskBar/Views/` - `TaskbarPanel`, `TaskbarContentView`, `TaskButtonView`, `SettingsView`
- `Sources/DeskBar/Plugins/SMPlugin/` - Session Manager plugin; polls the `sm` server's `/sessions` and `/session-obligations`
- `Tests/DeskBarTests/` - unit tests (`swift test`)
- `SPEC.md` - product spec
