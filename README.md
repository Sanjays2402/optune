<div align="center">

<img src="Resources/AppIcon.iconset/icon_128x128@2x.png" width="96" alt="">

# Optune

**Set up your Logitech mouse on a Mac without Logi Options+.**

A native menu bar app and a command line tool. No account, no telemetry, no background service.

[![CI](https://github.com/Sanjays2402/optune/actions/workflows/ci.yml/badge.svg)](https://github.com/Sanjays2402/optune/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/Sanjays2402/optune)](https://github.com/Sanjays2402/optune/releases/latest)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue)](LICENSE)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-lightgrey)

[**Download**](https://github.com/Sanjays2402/optune/releases/latest) · [Install](#install) · [Command line](#command-line) · [Devices](#devices) · [Changelog](CHANGELOG.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/hero-dark.png">
  <img src="docs/screenshots/hero-light.png" alt="The Optune menu next to its Devices page, with battery, DPI and SmartShift of an MX Master 3S" width="900">
</picture>

</div>

## What it does

- **Buttons.** Give any button a shortcut, a media key, a mouse click, Mission Control, an app or a shell command. Press a button on the mouse to find it on the page.
- **Gestures.** Hold the thumb button and swipe: four directions, four actions, and you choose how far a swipe has to go.
- **Pointer.** Set the DPI, keep up to six stages and step through them from the menu bar or with <kbd>⌃</kbd><kbd>⌥</kbd><kbd>D</kbd>.
- **Wheel.** SmartShift and its threshold, ratchet or free spin, scroll direction, thumb wheel.
- **Battery.** Two weeks of history, time left, an alert at a level you choose per device, and CSV export.
- **Per-app profiles.** Pointer and wheel settings follow the app in front, and go back when you leave it.
- **Easy-Switch.** See which computers the device is paired with and move it to another one.
- **Automation.** `optune://` links for Shortcuts, JSON from the command line, automatic settings backup.

<table>
  <tr>
    <td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/buttons-dark.png"><img src="docs/screenshots/buttons-light.png" alt="Buttons page: a photo of the mouse with a callout for each control"></picture></td>
    <td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/pointer-dark.png"><img src="docs/screenshots/pointer-light.png" alt="Pointer page: sensitivity, DPI stages and SmartShift"></picture></td>
  </tr>
</table>

<sub>The pictures are rendered from the app's own components with sample data.</sub>

## Install

```sh
brew tap sanjays2402/optune
brew install --cask optune
```

Or download the DMG from [Releases](https://github.com/Sanjays2402/optune/releases/latest) and drag **Optune** to Applications. The app is not notarised, so macOS blocks the first launch: allow it under **System Settings → Privacy & Security → Open Anyway**.

You need macOS 15 or later. Optune asks for two permissions when it first needs them:

| Permission | What for |
|---|---|
| Input Monitoring | Talking to the device at all |
| Accessibility | Buttons that press keys or click |

## Devices

Optune asks a device what it can do instead of relying on a list, so a mouse or keyboard that speaks HID++ 2.0 over **Bluetooth or a cable** should work, including models newer than the app. These are known by name:

MX Master, 2S, 3, 3S and 4 · MX Anywhere 2S, 3 and 3S · MX Vertical

**Not supported yet:** devices connected through a Logi Bolt or Unifying receiver. Use Bluetooth instead.

Something missing or wrong? Run `optune devices --json --all` and [open an issue](https://github.com/Sanjays2402/optune/issues/new/choose) with the output.

## Command line

The tool is inside the app. Link it once:

```sh
sudo ln -sf /Applications/Optune.app/Contents/MacOS/optune /usr/local/bin/optune
```

```sh
optune doctor                              # what is connected, and does it answer
optune status                              # battery, DPI and SmartShift of every device
optune battery
optune dpi --value 1600
optune smartshift --enable --threshold 20
optune wheel --freespin
optune host switch 1                       # slots count from 0
```

Most commands take `--json`. All of them are in the [CLI reference](docs/site/pages/cli.md).

## Build it

```sh
git clone https://github.com/Sanjays2402/optune.git
cd optune
swift build -c release
swift test
bash Scripts/bundle-app.sh release   # → .build/OptuneApp.app
```

| Target | What it is |
|---|---|
| `OptuneCore` | HID++ transport and features, device registry, battery and gesture logic |
| `OptuneUI` | Colours, type and shared views; the rules are in [DESIGN.md](DESIGN.md) |
| `OptuneApp` | The menu bar app |
| `OptuneCLI` | The `optune` command |
| `OptuneShowcase` | Renders the pictures above (**Screenshots** workflow) |

## Contributing

Issues and PRs are welcome — run `swift build` and `swift test` first. Adding a device is a one-file change to [`devices.json`](Sources/OptuneCore/Resources/devices.json) with no Swift edits; see [docs/adding-a-device.md](docs/adding-a-device.md). To report an unsupported device, run `optune devices --json --all` and open an issue with the output.

## Legal

Optune is free software, provided **without warranty**. It changes real settings on your devices — read the [Terms of Use](TERMS.md) before use.

- [Privacy Policy](PRIVACY.md) — no accounts, no analytics; one optional update check to GitHub
- [Terms of Use](TERMS.md)
- [Trademarks and non-affiliation](TRADEMARKS.md) — Optune is independent and **not affiliated with or endorsed by Logitech or Apple**; product names belong to their owners
- [Third-party notices](THIRD_PARTY_NOTICES.md)
- [Security policy](SECURITY.md) — how to report a vulnerability (note: shell-command remaps run as you, so only import settings you trust)
- [Contributing](CONTRIBUTING.md) · [Code of Conduct](CODE_OF_CONDUCT.md)

## Credits & license

Inspired by [Solaar](https://github.com/pwr-Solaar/Solaar) and [logitune](https://github.com/mmaher88/logitune); an independent implementation that shares no code with either. HID++ 2.0 was documented by the Solaar, logiops and libratbag communities.

GPL-3.0-or-later — see [LICENSE](LICENSE).

## Content, Assets & Fair Use

- **Mouse photo.** MX Master 3S by [Hayden Schiff](https://commons.wikimedia.org/wiki/File:Logitech_MX_Master_3S_HS09.jpg), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); background and logo removed.
- **Original work.** Unless noted otherwise (including below), the code, text, design, and images in this repository were created by the author.
- **Libraries, fonts, and icons.** Third-party libraries, fonts (for example Google Fonts), and icon sets belong to their creators and are used under their own licenses; see the dependency manifests and each source for terms.
- **Logos, brands, and screenshots.** Third-party names, logos, and screenshots appear only to identify or describe their products (nominative use). They remain the property of their owners and do not imply affiliation or endorsement.
- **Ideas and inspiration.** Where this project is inspired by another product, game, or idea, it is an independent implementation. It borrows only general ideas, mechanics, or styles, which are not anyone's exclusive property, and is meant to contain no third-party code or artwork used without permission.
- **Fair use and fair dealing.** Any third-party material is used in limited ways for purposes such as education, research, review, commentary, or identification, relying on fair use in the USA (17 U.S.C. § 107), fair dealing in Canada (Copyright Act, ss. 29–29.2), and fair dealing in India (Copyright Act, 1957, s. 52), where they apply.
- **Concerns and takedown requests.** If you own rights in something here and believe it is used improperly, [open an issue](https://github.com/Sanjays2402/optune/issues) or contact the author through their GitHub profile with a link to the material and your claim. It will be reviewed promptly and credited, changed, or removed as appropriate. You may also use GitHub's DMCA process.
- **Contributions.** By contributing, you confirm you have the right to submit your contribution and agree it is licensed under this repository's license.
