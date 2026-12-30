---
title: Per-app profiles
section: Features
order: 170
description: Choose apps, set pointer and wheel controls, and create an optional default profile for other apps.
lede: Give Safari and Preview a slower pointer or a notched wheel. One profile can cover both apps.
---

# Per-app profiles

## Create a profile

1. Open **Settings → App Profiles**. Under **Auto-switch**, turn on **Apply profile when frontmost app changes**.
2. Click **New profile** and give it a name, such as **Reading**.
3. Under **Apps**, select Safari and Preview from the list of installed apps. To create a default profile for other apps, leave all apps unchecked.
4. Under **Settings**, turn on **Set DPI** and choose a value your mouse supports. The example below uses 1200 DPI. For a notched wheel, turn on **Set wheel mode** and **Ratchet (notched)**.
5. Click **Save**, then switch to either app. Open the menu bar dropdown to see the active profile's name.

## Choose what changes

Each **Set** switch controls whether the profile includes that setting. For example, to turn SmartShift off in an app, turn on **Set SmartShift** and turn off **SmartShift enabled**. Leaving **Set SmartShift** off skips the setting entirely.

- **Set DPI** changes the sensor resolution (`dpi`).
- **Set pointer speed** adjusts the speed multiplier (`pointerSpeed`).
- **Set SmartShift** controls automatic switching between ratchet and free spin (`smartShiftEnabled`). When SmartShift is on, use the slider to choose a threshold from 1 to 50 (`smartShiftThreshold`).
- **Set wheel direction** selects normal or inverted scrolling (`wheelInverted`).
- **Set wheel mode** selects ratchet (`wheelRatchet` set to `true`) or free spin (`false`).
- **Set side-wheel direction** lets you invert the thumb wheel (`thumbWheelInverted`).

Available effects depend on the device. [Button assignments](buttons.html) stay the same across apps.

## When you switch apps

`AppProfileManager` listens for app activations from macOS. Its `matchProfile(for:)` method selects one profile in this order.

1. The first profile whose `bundleIDs` contains the frontmost app's bundle ID wins.
2. If none matches, the first profile with an empty `bundleIDs` array acts as the default.
3. If neither exists, Optune clears the active profile and restores the settings it captured before the first profile took effect.

The default applies only to unmatched apps. It does not fill in missing fields in another profile.

> **Switching directly between profiles can leave settings in effect.** If Safari sets DPI to 1600 and Xcode sets only pointer speed, DPI can stay at 1600 in Xcode. Set DPI in both profiles if you want it to change. See [issue #21](https://github.com/Sanjays2402/optune/issues/21).

## Pause automatic switching

Turn off **Apply profile when frontmost app changes** to clear the active profile and restore your previous settings. Optune keeps all your profiles. When you turn the switch back on, it checks the app currently in front.

Restoration uses the DPI and SmartShift values Optune could read before applying the first profile, plus the saved pointer speed and wheel preferences for the primary device. Optune skips any values it could not capture.

## How profiles are stored

Optune saves profiles in `~/Library/Application Support/Optune/settings.json`. The `app` object holds the `appProfilesEnabled` switch and the ordered `appProfiles` array. Each `AppProfile` has a UUID (`id`), a `name`, a list of app bundle IDs and the settings you chose.

In this example, Safari and Preview use **Reading**. The empty list in **Other apps** makes it the default. Use the editor to make changes so you keep your other settings.

```json
{
  "app": {
    "appProfilesEnabled": true,
    "appProfiles": [
      {
        "id": "75248280-D360-4480-8AE5-0C645C6B2658",
        "name": "Reading",
        "bundleIDs": ["com.apple.Safari", "com.apple.Preview"],
        "dpi": 1200,
        "wheelRatchet": true
      },
      {
        "id": "240C47F2-FDC3-45BB-AE77-9D0FB0316D36",
        "name": "Other apps",
        "bundleIDs": [],
        "dpi": 1600,
        "wheelRatchet": false
      }
    ]
  },
  "devices": []
}
```
