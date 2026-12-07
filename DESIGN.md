# DESIGN.md

Design brief for the Flutter app (`lib/`). Read it before any UI work. The CLI TUI follows the terminal rules in `CLAUDE.md`, not this file.

## Tokens (no raw hex or `Color(0x…)` in widgets)

- Colors come from `Theme.of(context).colorScheme` only, through six semantic jobs:
  - **background**: `surface` (scaffold)
  - **surface**: `surfaceContainerLow` (cards, sheets, list groups)
  - **foreground**: `onSurface` (titles, body)
  - **text-secondary**: `onSurfaceVariant` (metadata, counts, paths)
  - **border**: `outlineVariant` (dividers, outlines)
  - **accent**: `primary` (one accent, only for the selected, active or primary thing: the chosen format, the current step, the single Convert button)
- Status colors (`error`, plus warning and success as a `ThemeExtension`) appear only for status, never as decoration.
- The palette comes from `flex_color_scheme` in `lib/app.dart` and `settings/application/themes.dart`. Add a token there, never in a widget.
- Spacing: 4/8 scale via `packages/constants` (`gap4`…`gap48`, `p4`…`p48`, `ph*`). No literal `EdgeInsets` numbers off that scale.
- Radius: 4–6 on controls (buttons, fields, chips), 8–10 on cards and sheets. No stadium/pill shapes unless asked. M3 defaults to pill buttons, so set radii in `FlexSubThemesData`, not per widget.
- Type: max 2 weights per family, and hierarchy by extremes (200 vs 800), never 400 vs 600.
- Typefaces: no Inter, Roboto, Arial, Geist or Space Grotesk as a default. Pairing: **Fraunces** (display serif: screen titles, manga titles in detail views) + **JetBrains Mono** (format aliases, source IDs, file paths, counts). Noto Sans stays as the body/fallback face because manga titles need CJK coverage.

## Bans (the AI default tells)

- No purple-to-blue or indigo gradients as decoration.
- No icons in tinted circles.
- No rows of 3 identical feature cards (icon + title + blurb).
- No announcement pill above a hero ("Now in public beta").
- No tiny all-caps eyebrow labels above headings.
- No colored left/top borders on plain cards.
- No emoji as icons. Use `Icons.*` or the app's assets.
- No lorem ipsum. Use real product copy: "Mihon backup → Aidoku · 214 manga · 3 need a match", "Solo Leveling — 179 chapters, read to 152".
- No glow or glassmorphism (`BackdropFilter` blur) unless it has a reason.
- No nested cards, no stacked shadows. One light shadow, only on things that float (menus, dialogs, FAB).
- Sentence case everywhere ("Choose extensions", not "Choose Extensions"). No all-caps, including button labels.

## Motion

- Interface motion under 300 ms. Exits faster than entries (e.g. 220 ms in, 150 ms out).
- Curves: `Curves.easeOutCubic` in, `Curves.easeInCubic` out. No bounce, elastic or overshoot curves.
- Pressable controls scale to 0.97 on press.
- Respect `MediaQuery.disableAnimations`.

## Process

1. Plan in text before code: 4–6 named colors with their jobs, typefaces with roles, an ASCII wireframe, and 3–5 principles for the screen.
2. Offer 3–4 layout options (ASCII) and let the human pick before building.
3. Reuse before writing: `lib/src/common/widgets/`, the feature's `presentation/widgets/`, `packages/constants`. Follow the `example_feature` layering and use directional widgets (`EdgeInsetsDirectional`, …).
4. Before calling it done, screenshot at 1440 px and 390 px wide (web build or integration-test screenshot), in light and dark, and check both against this file.
