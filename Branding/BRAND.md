# Custodian — Brand Guide

The identity for Custodian, the macOS public-records manager. Everything
here is reproducible: the icon, banner, and palette strip are rendered by
[`Scripts/render-icon.swift`](Scripts/render-icon.swift) — edit the script,
rerun it, and every asset regenerates pixel-perfect at every size.

```
swift Branding/Scripts/render-icon.swift
swift Branding/Scripts/render-logo-kit.swift
```

The first script renders the app icon, banner, and palette strip. The
second renders the logo kit (README headers, marks, wordmarks, social
preview, `Custodian.icns`) from those icons; run it after the first.

---

## Name & voice

**Custodian** — the statutory title of the official who keeps public
records. The name puts the user in the records-keeping seat.

- **Tagline:** *Public records, kept in order.*
- **Voice:** calm, precise, quietly confident. Custodian talks like a good
  clerk: it cites the statute, states the deadline, and never editorializes.
- **Never:** exclamation points, urgency theater, legalese for its own sake.
- Say "request," "custodian," "response," "deadline" — the statute's own
  vocabulary. Jurisdiction-specific terms (OPRA, FOIA) come from the law
  engine, never hard-coded into copy.

## Mark

The mark is a white records hall (SF Symbols `building.columns.fill`) on a
blue gradient squircle — the seat of government, held inside the machine
that keeps it accountable. It follows the macOS icon grid exactly: 824/1024
canvas, 22.5 % corner radius, baked drop shadow.

| Asset | File | Use |
| --- | --- | --- |
| App icon, all slots | `AppIcon/icon_16…1024.png` | Installed in `Assets.xcassets` |
| Marketing icon | `AppIcon/icon_1024.png` | App Store, press |
| Oversize icon | `AppIcon/icon_2048.png` | Web, print |
| Banner | `banner.png` (1800×1000) | Website hero, GitHub social card |
| Palette strip | `palette.png` | Design reference |

**Do:** use the supplied renders; keep clear space of at least ¼ the icon's
width; place on Deep Docket, Ink, white, or photography with a scrim.
**Don't:** recolor the squircle, outline it, rotate it, place the glyph
without its squircle, or typeset "Custodian" inside the mark.

## Color

| Name | Hex | Role |
| --- | --- | --- |
| **Custodian Blue** | `#2F6FED` | Primary brand & accent (light mode) |
| **Sky Accent** | `#4A8CFF` | Accent (dark mode), gradient top |
| **Deep Docket** | `#16346B` | Gradient base, dark surfaces |
| **Ink Navy** | `#0B1F3F` | Marketing backgrounds |
| **Deadline Orange** | `#FF9F0A` | Approaching deadlines |
| **Signal Green** | `#30D158` | Completed / healthy |
| **Overdue Red** | `#FF453A` | Overdue / denied |
| **Slate** | `#8E8E93` | Secondary text, neutral status |

Rules:

- Custodian Blue is the only brand color that appears as a tint in the app
  (`AccentColor` in the asset catalog; Sky Accent in dark mode).
- Orange/green/red are **semantic** — they mean deadline state, never
  decoration. If it's orange, something is due.
- Status and tag colors in-app come from the seeded catalog (see
  `BuiltInStatus.colorHex`), which draws from this family.
- Marketing surfaces are Ink Navy → Deep Docket gradients with white type.

## Typography

- **App:** system fonts only — SF Pro via SwiftUI's `.font` system styles.
  Titles `.largeTitle`/`.title` semibold; metrics use
  `design: .rounded` semibold; numbers always `.monospacedDigit()`.
- **Generated letters:** system serif (`design: .serif`) — the one place
  Custodian is deliberately bookish, because the output is a legal letter.
- **Wordmark:** Baskerville, and only the wordmark. "Custodian" is set in
  Baskerville SemiBold; the tagline *Public records, kept in order.* is set
  in Baskerville Italic. Baskerville ships with macOS
  (`/System/Library/Fonts/Supplemental/Baskerville.ttc`); the logo kit
  renders the type to PNG, so nothing needs the font installed. Do not use
  Baskerville for headlines, body copy, or anything inside the app. The app
  UI stays on the system font.
- **Marketing:** SF Pro Display semibold for headlines (tight tracking,
  −1 to −2 kern), SF Pro Text regular for body, white at 70 % for
  secondary lines on navy.

## Iconography

SF Symbols everywhere, `weight: .medium` in the mark, default weights in
the app. The recurring motifs: `building.columns` (agencies/government),
`paperplane` (submission), `clock`/`calendar.badge.clock` (deadlines),
`checkmark.seal` (completion), `sparkles` (on-device intelligence — used
**only** for Apple Intelligence features, so users always know when a
model is involved).

## App Store boilerplate

> **Custodian** keeps every public-records request on the rails — OPRA
> today, FOIA tomorrow. Draft statute-correct letters, track every agency
> and deadline on New Jersey's legal calendar, file responses and
> correspondence, and see your whole practice at a glance. On-device
> Apple Intelligence fills in the busywork; nothing leaves your Mac.

Category: Productivity. Keywords: OPRA, FOIA, public records, records
request, transparency, government, New Jersey, deadline, custodian.

---

## Logo kit

Everything below is generated by
[`Scripts/render-logo-kit.swift`](Scripts/render-logo-kit.swift) from
`AppIcon/icon_*.png`; do not edit the PNGs by hand. The `.icns` is built
with `iconutil` from a temporary `.iconset` that the script creates and
removes.

| File | Size | Use |
| --- | --- | --- |
| `Header/header-light.png` | 1600×400 (2x) | README header on light backgrounds. Rounded app icon, wordmark, and tagline; near-black text (`#101418`) on transparent. |
| `Header/header-dark.png` | 1600×400 (2x) | README header on dark backgrounds. Same lockup, near-white text (`#F5F7FA`) on transparent. |
| `Logos/app-icon/icon_16…1024.png` | 16, 32, 64, 128, 256, 512, 1024 | Rounded macOS app icon, copied from `AppIcon/`. Slides, docs, web. |
| `Logos/Custodian.icns` | 16–1024 (all ten iconset slots) | Disk images, installers, Finder icons. |
| `Logos/mark-flat.png` | 1024×1024 | Flat mark: the records hall glyph in Custodian Blue (`#2F6FED`) on transparent. No squircle, no gradient. Small marks and favicons on light surfaces. |
| `Logos/mark-black.png` | 1024×1024 | Monochrome black mark on transparent. Print, fax, one-color stamps. |
| `Logos/mark-white.png` | 1024×1024 | Monochrome white mark on transparent. One-color use on dark or photographic backgrounds. |
| `Logos/wordmark-light.png` | 1564×300 | "Custodian" in Baskerville SemiBold, near-black, tightly cropped on transparent. For light backgrounds. |
| `Logos/wordmark-dark.png` | 1564×300 | Same wordmark in near-white. For dark backgrounds. |
| `Logos/social-preview.png` | 1280×640 | GitHub social preview (Settings → General → Social preview). Ink Navy gradient, white type. |

Notes:

- `banner.png` and `palette.png` are produced by `render-icon.swift` and are
  unchanged. The banner predates the Baskerville wordmark and still sets
  the name in SF Pro; the header and social preview are the current
  lockups.
- The flat and monochrome marks are the glyph alone. The "don't place the
  glyph without its squircle" rule above applies to the app icon and
  marketing surfaces; use the flat or monochrome marks only where the
  squircle cannot be used (one-color, tiny sizes, stamps).
- Keep clear space around any lockup of at least ¼ the icon's width.
- GitHub does not read the social preview from the repository. Upload
  `Logos/social-preview.png` in the repository settings.
