---
title: CLI reference
section: Reference
order: 200
description: The optune CLI is the same code path as the GUI — every feature is scriptable.
lede: Every feature in Optune ships with a CLI command. The GUI and the CLI both call OptuneCore, so anything you can click you can also script.
---

# CLI reference

## Install

The tool is inside the app, at `Optune.app/Contents/MacOS/optune`. Link it to somewhere on your path:

```bash
sudo ln -sf /Applications/Optune.app/Contents/MacOS/optune /usr/local/bin/optune
```

## Commands

| Command | What it does |
|---|---|
| `optune devices [--all] [--json]` | List the Logitech devices macOS sees. `--all` includes every interface. |
| `optune doctor` | Check that a device is there, answers, and what it can do. Start here when something is wrong. |
| `optune status [--json]` | Battery, DPI and SmartShift of every connected device |
| `optune battery [--json]` | Charge and charging state |
| `optune fw [--json]` | Firmware versions |
| `optune dpi [--value 1600] [--json]` | Read or set the sensitivity |
| `optune speed [1.2]` | Read or set the pointer speed, 0.4 to 2.0 |
| `optune rate [500] [--json]` | Read or set the polling rate in Hz |
| `optune smartshift [--enable \| --disable] [--threshold 1…50] [--json]` | SmartShift |
| `optune wheel [--ratchet \| --freespin] [--invert] [--json]` | Wheel mode. `--invert` flips the current direction. |
| `optune thumbwheel [--divert \| --native] [--invert] [--json]` | Thumb wheel |
| `optune buttons [--include-fixed] [--json]` | List the buttons that can be reassigned. Assigning them is done in the app. |
| `optune name ["New name"]` | Read or set the name stored on the device |
| `optune host list [--json]` | The computers the device is paired with |
| `optune host switch 1` | Move to another one. Slots count from 0. |
| `optune profile [--json]` | State of the onboard profiles |
| `optune monitor [--interval 10] [--samples 5]` | Print readings until stopped |
| `optune export` | Everything the device reports, as JSON |

`optune <command> --help` has the details.

## More than one device

Optune takes the best known one. Name another by its product ID, which `optune devices` prints:

```bash
optune battery --pid 0xB034
```

## Notify when the battery is low

```bash
#!/bin/bash
pct=$(optune battery --json | jq .percent)
if (( pct < 15 )); then
  osascript -e "display notification \"$pct% left\" with title \"Mouse battery\""
fi
```

## See the traffic

`OPTUNE_HIDPP_DEBUG=1 optune battery` prints every HID++ report that is sent and received. Please include it in a bug report.
