# Design

Optune is a settings app that people open for a minute. It should be calm, exact and look at home on a Mac.

## Rules

1. **Everything visual comes from `OptuneDesign`** in `Sources/OptuneUI/DesignSystem.swift`. If a value is missing there, add it there.
2. **One accent**, the colour chosen in System Settings. It marks what is selected or the value being changed, not decoration.
3. **Green, orange and red are states.** Never categories, never icons.
4. **Surfaces are solid** with a 1 pt border. No gradients, glows, or blur behind content.
5. **Dark is designed, not inverted.** What is closer is lighter; borders do the work of shadows.
6. **Nothing moves by itself**, except a placeholder while loading, and not with Reduce Motion on.

## Tokens

| | Light | Dark | For |
|---|---|---|---|
| `canvas` | F5F5F6 | 17181A | Behind everything |
| `sidebar` | ECECEE | 1C1D20 | Sidebar |
| `surface` | FFFFFF | 222327 | Cards, groups |
| `control` | F6F6F7 | 2B2C31 | Chips, quiet buttons |
| `border` | E1E1E4 | 35373C | Every hairline |
| `positive` / `warning` / `danger` | 18794E / A35200 / CD2B31 | 4CC38A / F1A10D / FF8589 | States |

- **Type:** SF Pro. 20 page title, 16 card title, 13 text, 11 caption. Semibold for headings only. Numbers are monospaced digits.
- **Spacing:** 4, 8, 12, 16, 20, 28. **Radius:** 12 card, 10 group, 7 control.

## Parts

`card()` and `surface()` for containers, `InsetGroup` with `GroupDivider` for lists, `.ghost` for buttons and at most one
`.prominentAction` per view, `CapabilityPill` for a value, `StatusDot` for a state.

## The mouse

A real photograph, only for the MX Master family it is a fair picture of. Any other model gets a plain grid of its controls.
To add a photo it must be free to reuse and adapt (CC BY, CC0), without the maker's logo, credited in
`THIRD_PARTY_NOTICES.md`, with its points added to `MouseHotspot`.

## Checking

Run the **Screenshots** workflow and look at every scene in light and dark.
