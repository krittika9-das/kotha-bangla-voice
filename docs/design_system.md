# Kotha Design System (Reconciled v2 — Production Android)

Material Design 3 **Light Theme** design system for **কথা (Kotha)** (`com.krittika.kotha`), pairing deep indigo and teal with bundled static **Plus Jakarta Sans** and **Hind Siliguri** fonts.

## Navigation Structure (Updated from v1 Stitch Reference)
The v1 prototype's `Demo` tab is removed and replaced with a real **`Watchlist`** tab:
1. **`Home`** (`route=home`): Rounded place pill, degraded-mode/Keystore banners (only when applicable), live `HeroWeatherCard` (or cold-start location CTA), Pending & Completed voice task lists, circular teal `+` FAB.
2. **`Watchlist`** (`route=watchlist`): Live 7-day forecast strip, pull-to-refresh + explicit Refresh button, `≥ 30%` active watchlist trend cards (`new`, `increased`, `decreased`, `cleared`, `unchanged`), recent 3× daily `weather_checks` history, and honest cold-start empty state.
3. **`Settings`** (`route=settings`): ElevenLabs card (API Key, Voice ID, Model selector defaulting to `eleven_flash_v2_5`, live quota meter, high-level Setup Guide linking official dashboard), Edge TTS card (toggle + voice selector + live circuit breaker badge), Privacy & Automation (`Offline-Only Voice`, 3× weather auto-check, 10:00 PM alert toggle, default `2× Repeat`, `Clear Voice Cache`), `PermissionChecklistCard` (incl. `USAGE_ALARM` volume/DND & `bn-IN` pack), **Diagnostics & Live Test**, and recent 20 `event_log` entries.

## Colors
- **M3 Light `ColorScheme`:**
  - `primary`: `#1E1B4B` / `onPrimary`: `#FFFFFF`
  - `primaryContainer`: `#E3DFFF` / `onPrimaryContainer`: `#1E1B4B`
  - `secondary`: `#006A61` (WCAG AA for buttons/chips with white text) / `onSecondary`: `#FFFFFF`
  - `secondaryContainer`: `#CCFBF1` / `onSecondaryContainer`: `#005049`
  - `error`: `#BA1A1A` / `onError`: `#FFFFFF`
  - `surface`: `#F8FAFC` / `surfaceContainerLowest`: `#FFFFFF`
  - `surfaceContainerLow`: `#F1F5F9` / `surfaceContainer`: `#E2E8F0`
  - `onSurface`: `#0F172A` / `onSurfaceVariant`: `#475569`
  - `outline`: `#64748B` / `outlineVariant`: `#CBD5E1`
- **`KothaColors` Brand & Status Extension:**
  - `brandTeal`: `#0D9488` (decorative hero gradient end, switches, waveforms)
  - `tealSoft`: `#CCFBF1` | `indigoSoft`: `#E0E7FF`
  - `warningBg`: `#FEF3C7` | `warningText`: `#92400E`
  - `successBg`: `#DCFCE7` | `successText`: `#166534`

## Typography & Accessibility
- **English / Numerals:** Bundled static `PlusJakartaSans` (400–800) with `FontFeature.tabularFigures()` for timestamps, percentages, and quotas.
- **Bengali Copy:** Bundled static `HindSiliguri` (400–700).
- **Motion:** Waveform and state transitions respect `MediaQuery.disableAnimationsOf(context)`.

## Shapes & Spacing
- Horizontal gutters: `20px`; section spacing: `20–24px`; card padding: `16–20px`.
- Radii: Hero `24px`, Cards `20px`, Inner panels/inputs `14px`, Pills/FAB/Switches `9999px`.
