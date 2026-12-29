# Changelog

All notable changes to Optune are documented in this file.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versioning is [SemVer](https://semver.org/).

## [Unreleased]

## [0.13.0] — 2026-12-29

### Added
- **Saved settings come back on reconnect:** with General → On reconnect → Restore saved settings on, Optune re-applies
  your DPI, SmartShift (with its threshold), pointer speed, wheel and thumb-wheel settings when a mouse wakes or
  reconnects. Settings that already match the device are left alone, and **Apply saved settings** pushes them on demand.

### Fixed
- Toggling SmartShift from the menu bar, a button, `optune://smartshift/…` or `optune smartshift --enable` keeps the
  threshold the wheel is using instead of resetting it to 25.
- `optune smartshift --enable|--disable --json` prints JSON instead of ignoring `--json`.
- Choosing a DPI is remembered as your preferred DPI. Per-app profiles no longer overwrite the saved device
  preferences.
- Gesture buttons no longer pick up raw movement while paused or when no gesture is being tracked, and a second
  gesture button cannot cut an active gesture short.
- `optune thumbwheel` text output names the device.

## [0.12.0] — 2026-12-28

### Added
- **SmartShift switch in the menu bar**, so it takes one click.
- **Fully charged alert**, off until you turn it on under Notifications.
- **Menu bar percentage** can be hidden (General).
- **`optune status`**: battery, DPI and SmartShift of every connected device in one command, with `--json`.

## [0.11.0] — 2026-12-27

### Added
- **More button actions:** lock screen, three kinds of screenshot, emoji, zoom, Escape, Return, minimize, hide and quit.
- **Swipe distance:** choose how far a gesture-button swipe has to go (Buttons page).
- **Battery history export** as a CSV file (Devices page).

### Removed
- **Factory reset**, in the app and as `optune reset`. It never reset anything: the command it sent only reads a value.

## [0.10.1] — 2026-12-27

### Changed
- New logo and app icon.

### Fixed
- Long action names on the button map wrap instead of being cut off.
- The "Verify download" command in the release notes works: the checksum files no longer point into a build folder.

## [0.10.0] — 2026-12-27

### Fixed — the released app
- The app left out its own device list, and ended as soon as it looked for it, which it does when a Logitech device is
  connected. The list is now packaged, and a missing file no longer ends the program. CI starts the packaged tool to be sure.
- The `optune` command was documented as part of the app but was not in it.

### Fixed — talking to devices
Several commands used the wrong function or bit, so they did nothing or read something else. They are now checked by tests
against the layouts used by the Linux kernel, libratbag, logiops and Solaar.
- **Button remapping and gestures**: the flags said "do not divert".
- **SmartShift** on the 3S and 4 read the capabilities instead of the state, and "write" was a read. Changing the threshold
  no longer touches the torque. The older SmartShift of the MX Master, 2S and 3 is supported too.
- **Ratchet and free spin** go through SmartShift, the only feature that can switch them. **Scroll direction** used a bit that means nothing.
- **Hosts**: count, current slot and names were read from the wrong places.
- **Onboard profiles**: every status check called the function that *sets* the mode.
- **Keyboard backlight**: mode and level were misread, and a change erased the timeouts.
- **Errors** a device reports are recognised, instead of running into a timeout one second later.
- A reply meant for another program that uses the same device could be taken for our own.
- Buttons work again after the mouse slept, was switched off or came back from another computer.
- Possible crashes when a connection is closed while a report is still on its way, or cannot be opened at all.
- With a mouse and a keyboard connected, one could end up with the settings of the other.
- MX Vertical and MX Master 3 IDs were also listed under the MX Master 3S.
- Device writes that fail are in the diagnostic log.

### Added
- **Models Optune does not know yet** work, with whatever they report about themselves. DPI goes as far as the sensor does.
- **Battery of older mice** (feature 0x1000).
- **Search** in the list of button actions.

### Changed
- **New look**: solid surfaces, one accent, separately tuned light and dark. The Buttons page shows a photograph of the mouse.
  See `DESIGN.md`.
- New app icon.

### Added — Local diagnostic log
- Optune keeps a diagnostic log **only on this Mac** (`~/Library/Logs/Optune/`), redacted for serial numbers, nicknames and the home folder path. It is never uploaded.
- Settings → About shows the recent log in a read-only box with the notice "saved on this Mac only", plus Refresh, Show in Finder and Clear buttons.
- **Copy diagnostics** now includes the recent log, so bug reports carry the detail.

### Fixed
- **Next Track and Previous Track** media keys sent Fast-forward and Rewind (wrong IOKit key-type codes).

### Added — DPI step back
- **⌃⌥[** steps to the previous saved DPI stage (⌃⌥D still goes to the next one), and `optune://dpi/prev` does the same
  from Shortcuts or scripts. Both are in the DPI hotkey setting under Pointer.

## [0.9.0] — 2026-10-07

### Added — Button actions
- **Custom shortcut…**: record any key combination for a button or gesture, shown as readable keys (⇧⌘K).
- **Do nothing**: a button can now be disabled outright (the press is swallowed).

### Fixed
- The first choice in a button's menu said **Disabled** but actually removed the remap, restoring the button's
  normal function. It is now called **Default (original function)**.

### Changed — button map
- The illustrated mouse **adapts to the model**: ergonomic (MX Master), compact (MX Anywhere) or vertical (MX Vertical),
  with callouts placed to match.
- VoiceOver labels and keyboard access for the map's callouts.

### Added — Quality of life
- **Per-app profiles now restore your settings** when you switch to an app without a profile (and when profiles are
  turned off); the menu shows the active profile's name.
- **Copy diagnostics** in About: versions, permissions and device models — no serial numbers or settings.
- Original template **menu bar icon** (replaces an SF Symbol).

### Fixed
- Identify mode no longer breaks when you change a remap while it is on, and can't get stuck or leak its connection.

### Added — Press a button to find it
- While the Buttons pane is open, **pressing a button on your mouse lights it up on the map** and selects it so you
  can reassign it straight away. Optune takes over the reprogrammable controls for the duration — remaps are paused
  and everything is handed back when you leave the page. Left and right click can't be detected this way.

### Added — Visual button map
- The Buttons pane now shows an **illustrated mouse with a callout on each control**. Click a callout (or its dot)
  to see what it does and change it in place, including the gesture swipes. The full list remains below.
- The drawing is original, generic artwork — no manufacturer photos or trade dress. It is not your exact model,
  and only controls your device actually reports are shown.

## [0.8.0] — 2026-10-06

### Added — Automation & setup
- **Easy-Switch hotkeys**: ⌃⌥1/2/3 switch hosts from anywhere (opt-in).
- **`optune://` URL scheme** for Shortcuts ("Open URLs"), scripts and `open`: DPI, host, SmartShift, scroll mode,
  report rate. Off by default.
- **Settings backup** to a folder you choose (iCloud Drive, Git, …) — stable, diff-friendly JSON — and a warning
  before importing any settings file that binds shell commands.
- **Report rate** (HID++ `0x8060`): `optune rate`, plus a polling-rate picker in Pointer for devices that support it.
- **Setup checklist** at the top of the menu bar dropdown while Input Monitoring or Accessibility is missing.
- Per-app profiles can set the side-wheel direction.

### Fixed — Docs
- Privacy Policy, site and docs now name the real settings file (`settings.json`) and describe the current
  battery history.

### Added — Legal & policies
- Privacy Policy, Terms of Use, Trademarks/non-affiliation notice, Third-party notices, Security policy,
  Contributing guide (with DCO) and Code of Conduct — in the repo and on the website under `/docs/`.
- About pane links to the policies and carries a non-affiliation notice.

### Changed
- App icon and logo tiles are now original drawn artwork (no longer built from an Apple SF Symbol,
  whose licence doesn't permit use in icons/logos).
- Website and docs load no third-party fonts or scripts.
- About pane said "macOS 14+"; the requirement is macOS 15+.

## [0.7.0] — 2026-10-05

### Changed — UI
- **New glass design system**: layered Liquid Glass surfaces (native `glassEffect` when built with
  the macOS 26 SDK), an ambient colour backdrop, glass-lit pills, buttons and sidebar selection.
- Menu bar device card leads with a **battery ring gauge**.
- Battery trend chart auto-scales its axis and marks the latest reading.
- Pill text is darker on light backgrounds for legibility.
- Version string fixed (the app reported 0.4.0).

### Docs
- README rewritten with new screenshots, feature highlights and in-depth sections.
- Screenshots are generated by the `Screenshots` workflow from `OptuneShowcase` (headless render).

### Added — DPI stages
- User-defined **DPI stages** (up to 6, snapped to the device step), edited in the Pointer pane; defaults to low/mid/high for the device range.
- **Menu bar quick-switch**: one-tap stage chips under the Pointer row.
- **⌃⌥D global hotkey** (opt-in) cycles to the next stage from anywhere; no extra permissions needed.
- "Cycle DPI Presets" button action now rotates through the saved stages instead of fixed 800/mid/3200.

### Added — Gesture remaps
- Gesture buttons (CIDs 0x00C3 / 0x00D7 / 0x00ED) now support hold-and-swipe: one action each for
  up / down / left / right, set from the Buttons pane. A plain press still fires the button's own action.
- Raw-XY diversion + `GestureRecognizer` (in `OptuneCore`) classify the drag on release; gestures persist per device.

### Added — Battery insights
- **Longer history**: battery samples now keep 14 days (deduplicated, capped at 2000) instead of the last 60.
- **Estimates**: drain rate (%/hr), time remaining, last charged, and charge-session count, derived from the current discharge run (`BatteryInsights` in `OptuneCore`).
- **Trend chart** with 24 h / 7 d / 14 d range on a real time axis.
- **Per-device low-battery threshold** that overrides the app-wide value.

### Fixed — Docs
- README CLI command list now covers the full surface (`fw`, `name`, `host`,
  `profile`, `wheel`, `speed`, `thumbwheel`, `reset`, `monitor`, `export`) and
  corrects `host` (previously listed as `hosts`).
- `devices.json` `$comment` pointed at a nonexistent
  `OptuneCore/DeviceRegistryLoader.swift`; the registry lives in
  `OptuneCore/DeviceRegistry.swift` and loads the file at runtime.

## [0.6.0] — 2026-05-09

### Added — App
- **Accessibility (`AXIsProcessTrusted`) gate** in `RemapEngine` — `CGEvent.post` is now blocked
  on TCC denial instead of silently no-oping. The first denied click triggers the system prompt.
- **`AccessibilityChecker`** — `@MainActor ObservableObject` singleton that polls trust state
  every 2 s, exposes `isTrusted` for live UI binding, and stops polling once granted.
- **Welcome screen** rewritten — now lists **two** required permissions (Input Monitoring +
  Accessibility) with live status, Grant buttons, and a callout explaining that updating the app
  binary invalidates the existing TCC grant (root cause of "I gave permission but remap broke").
- **ButtonsPane TCC banner** — orange recovery card surfaces when remaps are bound but
  Accessibility is missing; one-tap "Grant" + "Open Settings" + recovery instructions inline.
- `LSUIElement` already documented in `Scripts/bundle-app.sh` since v0.1 — confirmed.

### Added — Distribution
- **Homebrew tap**: `brew tap sanjays2402/optune && brew install --cask optune` (live).
- `.github/workflows/bump-tap.yml` — release-triggered cask SHA bump (gated on
  `HOMEBREW_TAP_TOKEN` PAT secret; inert until set).
- README install section with tap-first instructions.

### Changed
- `CFBundleVersion` 0.5.0 → 0.6.0 in bundle script.

### Fixed
- TCC trap on app updates — re-installing `/Applications/Optune.app` invalidates the
  existing Accessibility grant; banner now tells the user to toggle off/on or
  remove + re-add Optune in System Settings.

### Known limitations
- Ad-hoc signed only — Apple Developer Program ($99/yr) + notarisation pending.
- Auto-bump workflow inert until `HOMEBREW_TAP_TOKEN` PAT is set on the repo.

## [0.5.0] — 2026-05-09

### Added — HID++
- Feature `0x1B04` **ReprogrammableControlsV4** — `getControlIdReporting` / `setControlIdReporting`
  with full divert flag handling. Decodes `0x00` button-pressed events into `(cid, downBitmap)`.
- `HIDPPTransport.addEventSubscriber(_:) -> UInt64` / `removeEventSubscriber(_ token: UInt64)` —
  one-handler-many-subscribers fan-out keyed by token, including `swID == 0` event delivery.

### Added — App
- **Custom button remap** — bind any divertable Logitech button (G3 thumb, G4/G5 side, gestures)
  to keystroke, system swipe, screenshot, mute, brightness, app launch, or shortcut.
- `RemapEngine` — diverted-event listener that fans subscribed CIDs into `CGEvent` synthesis,
  with per-CID debounce, modifier handling, and TCC trust check.
- **ButtonsPane** in Settings — full bind/unbind UI with live event log + capture-key picker.
- Hot-plug hydration — bindings persist in `SettingsStore.remapBindings`; `RemapEngine` is
  reconciled on every `appearing` / `disappearing` device delta.

### Known limitations
- Onboard-profile DPI/button writes still pending (read-only).

## [0.4.0] — 2026-05-09

### Added — HID++ features
- Feature `0x0003` **DeviceFwVersion** — entity count, per-entity firmware string with prefix/version/build.
- Feature `0x0005` **DeviceTypeName** — device kind (mouse/keyboard/etc) and friendly model name from the firmware.
- Feature `0x0007` **DeviceFriendlyName** — user-set nickname read/write.
- Feature `0x1814` **ChangeHost** — query host count + active host, switch host atomically.
- Feature `0x1815` **HostsInfo** — per-slot host descriptor (BT name, paired vs not, last seen).
- Feature `0x8100` **OnboardProfiles** — read profile mode, count, slot metadata (groundwork for 0.5 profile editing).
- Feature `0x2121` **HiResWheel** — capability bits, resolution multiplier, ratchet engage/free-spin toggle, wheel-inversion preference.
- Feature `0x2205` **PointerSpeed** — 8.8 fixed-point multiplier read/write (clamped 0.5×–4.0×).
- Feature `0x1D4B` **WirelessDeviceStatus** — link state + transport hint without re-enumerating.

### Added — CLI
- `optune firmware`, `optune name`, `optune nickname`, `optune hosts`, `optune host-switch`,
  `optune profiles`, `optune wheel`, `optune speed` — 8 new subcommands, all with `--json`
  + `--pid` and the same TCC error story as `optune battery`. (`optune reset` deferred to
  v0.5 alongside profile editing.)

### Added — App
- **Settings persistence** (`~/Library/Application Support/Optune/settings.json`): preferred
  DPI, SmartShift state, pointer-speed multiplier, wheel ratchet, nickname, low-battery
  threshold, login-item state, and a 60-sample battery ring buffer per device.
- **Low-battery notifications** via `UserNotifications` — fire once per drain cycle, reset
  on charge. Threshold and on/off control surfaced in the new General pane.
- **Sleep/wake observer** — re-polls all devices on `NSWorkspace.didWakeNotification` so
  battery & link state are fresh after the lid opens.
- **Login item** via modern `SMAppService.mainApp` (no legacy `LSSharedFileList`).
- **New Settings panes**: Wheel (ratchet + multiplier + invert), Hosts (slot list +
  switch-host confirmation dialog), General (notifications, login-item, factory reset).
- **About pane** — now live: shows firmware version, device type, friendly name from the
  feature reads instead of static placeholder copy.
- **Battery sparkline** — Path-rendered ring buffer chart in each device card.
- **Menu-bar label** — battery % now appears next to the mouse glyph (red ≤15%, orange
  ≤30%, lightning bolt while charging).
- **Procedural app icon** — generated at all 9 sizes via SwiftUI/CoreGraphics
  (`scripts/generate_appicon.swift` → `Resources/AppIcon.iconset` → `AppIcon.icns`).
  No raster assets checked in beyond the generated outputs.

### Changed
- Bundle script now bumps `CFBundleShortVersionString` to `0.4.0` and references the
  procedural `AppIcon.icns` if present.

### Known limitations
- The same Input Monitoring TCC requirement still applies — every new feature degrades
  to a clear "Input Monitoring required" pill rather than silently breaking.
- 0x8100 OnboardProfiles is **read-only** in 0.4 (slot listing only). Profile editing
  lands in 0.5.

## [0.2.0] — 2026-05-09 — HID++ transport

### Added
- `HIDPPTransport` — async HID++ 2.0 transport over IOKit. 7-byte short and 20-byte
  long reports, software-id correlation, dispatch-queue scheduling (works in CLI without
  an active CFRunLoop), per-request timeouts, proper teardown via `IOHIDDeviceCancel`.
- Feature `0x0000` Root.GetFeature lookup (`Sources/OptuneCore/Features/Root.swift`).
- Feature `0x1004` UnifiedBattery (`Sources/OptuneCore/Features/UnifiedBattery.swift`)
  with `ChargingState` enum and external-power detection.
- `optune battery` CLI subcommand — opens the device, looks up Feature 0x1004 via Root,
  queries unified-battery status. `--json` and `--pid` flags supported.
- `optune doctor` now actually opens the device and round-trips a Root probe to detect
  TCC denial (Input Monitoring) — surfaces a clear actionable message rather than
  silently failing.
- `OPTUNE_HIDPP_DEBUG=1` environment flag dumps every TX/RX frame as hex for protocol
  debugging.
- **Menu bar app**: live battery row replaces the old "pending HID++" placeholder.
  Polls every 60s in the background, refreshes immediately when the user clicks
  Refresh, and shows a tinted icon (red <20%, green when charging) plus charging /
  plugged-in state. On TCC denial it surfaces an actionable hint inline rather than
  silently spinning.

### Known limitations
- Requires **Input Monitoring** (System Settings → Privacy & Security → Input Monitoring)
  for the running binary. macOS attributes the request to the *responsible parent process*
  for child processes; spawn `optune` from Terminal/Finder or grant Input Monitoring to
  the parent.
- BLE-paired devices on macOS only expose the long-report (0x11) HID++ surface — short
  (0x10) requests are rejected with `IOReturn 0xE00002F0`. All current feature calls
  use long reports.

## [0.1.0] — 2026-05-09

### Added
- Swift Package with three products: `OptuneCore` library, `optune` CLI, and `OptuneApp` menu bar app.
- IOKit-based Logitech HID device enumeration (`HIDEnumerator.logitechDevices()`).
- Built-in MX Master 3S descriptor (Bolt 0xB034, Unifying 0x4082, Bluetooth 0x407B).
- HID++ usage-page constants and feature ID enum (`HIDPP.Feature`).
- `optune devices` CLI with human-readable and JSON output, plus `--all` filter toggle.
- `optune doctor` readiness check (devices visible, descriptors matched, HID++ reachable).
- SwiftUI MenuBarExtra app with Liquid Glass-styled menu, header card, device card, and capability rows.
- Settings window with Devices and About tabs.
- GitHub Actions CI workflow (macOS-15, `swift build` + `swift test`).
- XCTest suite covering device modeling, HID++ constants, descriptor lookup, and metadata.
- GPL-3.0-or-later license.
