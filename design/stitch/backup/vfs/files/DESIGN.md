---
name: "Teshii Studio — Obsidian Fluent"
description: "High-precision dark desktop design system for Teshii Studio, blending Fluent Mica translucency, obsidian surfaces, and dynamic wallpaper-driven cyan accents."
---

## Overview

Teshii Studio is a native Windows customization ecosystem built for desktop enthusiasts, gamers, and workspace perfectionists. The interface embodies **Obsidian Fluent**: a dark, disciplined desktop architecture inspired by Wallpaper Engine, Windows 11 Fluent Design, and Razer Synapse. Surfaces rely on tonal obsidian layering, subtle frosted translucency, and hairline 1px outlines rather than heavy drop shadows or excessive rounded cards. Dynamic wallpaper-derived cyan accents highlight active states, telemetry, and live previews without visual noise.

## Colors

The palette is anchored in deep obsidian neutrals (`#090F11` to `#2F3638`) that prevent halation on high-refresh desktop monitors, paired with an electric cyan primary (`#22D3EE` container / `#8AEBFF` dark primary) that reflects dynamic wallpaper accent extraction. Amber tertiary (`#FFB13B`) is reserved for hardware warnings, GPU load, and featured marketplace badges.

```yaml
colors:
  success: "#22C55E"
  on-success: "#052E16"
  warning: "#F59E0B"
  on-warning: "#451A03"
  light:
    primary: "#006877"
    on-primary: "#FFFFFF"
    primary-container: "#22D3EE"
    on-primary-container: "#005763"
    secondary: "#33656F"
    on-secondary: "#FFFFFF"
    secondary-container: "#B8EBF7"
    on-secondary-container: "#3A6B76"
    tertiary: "#835400"
    on-tertiary: "#FFFFFF"
    tertiary-container: "#FFB13B"
    on-tertiary-container: "#6E4600"
    error: "#BA1A1A"
    on-error: "#FFFFFF"
    error-container: "#FFDAD6"
    on-error-container: "#93000A"
    background: "#F4FAFC"
    on-background: "#161D1E"
    surface: "#F4FAFC"
    surface-dim: "#D4DBDD"
    surface-bright: "#F4FAFC"
    surface-container-lowest: "#FFFFFF"
    surface-container-low: "#EEF5F7"
    surface-container: "#E8EFF1"
    surface-container-high: "#E3E9EB"
    surface-container-highest: "#DDE4E5"
    on-surface: "#161D1E"
    surface-variant: "#D7E5E9"
    on-surface-variant: "#3C494C"
    outline: "#6C797D"
    outline-variant: "#BBC9CD"
    inverse-surface: "#2B3233"
    inverse-on-surface: "#EBF2F4"
    inverse-primary: "#2FD9F4"
  dark:
    primary: "#8AEBFF"
    on-primary: "#00363E"
    primary-container: "#22D3EE"
    on-primary-container: "#005763"
    secondary: "#9DCFDA"
    on-secondary: "#00363E"
    secondary-container: "#1B5059"
    on-secondary-container: "#8FC0CC"
    tertiary: "#FFD6A3"
    on-tertiary: "#462B00"
    tertiary-container: "#FFB13B"
    on-tertiary-container: "#6E4600"
    error: "#FFB4AB"
    on-error: "#690005"
    error-container: "#93000A"
    on-error-container: "#FFDAD6"
    background: "#0E1416"
    on-background: "#DDE4E5"
    surface: "#0E1416"
    surface-dim: "#0E1416"
    surface-bright: "#343A3C"
    surface-container-lowest: "#090F11"
    surface-container-low: "#161D1E"
    surface-container: "#1A2122"
    surface-container-high: "#242B2D"
    surface-container-highest: "#2F3638"
    on-surface: "#DDE4E5"
    surface-variant: "#3C494C"
    on-surface-variant: "#BBC9CD"
    outline: "#859397"
    outline-variant: "#3C494C"
    inverse-surface: "#DDE4E5"
    inverse-on-surface: "#2B3233"
    inverse-primary: "#006877"
```

## Typography

**Alata** provides crisp geometric clarity for studio headers and section titles, **Instrument Sans** delivers high-legibility neo-grotesque precision for compact desktop controls and inspector labels, and **Red Hat Mono** renders coordinates, FPS telemetry, hex values, and resolution specs with tabular alignment.

```yaml
typography:
  display-lg:
    fontFamily: "Alata"
    fontSize: 36px
    fontWeight: 400
    lineHeight: 42px
    letterSpacing: -0.5px
  display-lg-mobile:
    fontFamily: "Alata"
    fontSize: 28px
    fontWeight: 400
    lineHeight: 34px
    letterSpacing: -0.25px
  headline-lg:
    fontFamily: "Alata"
    fontSize: 24px
    fontWeight: 400
    lineHeight: 30px
    letterSpacing: -0.2px
  headline-md:
    fontFamily: "Alata"
    fontSize: 18px
    fontWeight: 400
    lineHeight: 24px
    letterSpacing: 0px
  title-md:
    fontFamily: "Instrument Sans"
    fontSize: 15px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: 0px
  title-sm:
    fontFamily: "Instrument Sans"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0.1px
  body-md:
    fontFamily: "Instrument Sans"
    fontSize: 13px
    fontWeight: 400
    lineHeight: 19px
    letterSpacing: 0px
  body-sm:
    fontFamily: "Instrument Sans"
    fontSize: 12px
    fontWeight: 400
    lineHeight: 17px
    letterSpacing: 0.1px
  label-lg:
    fontFamily: "Instrument Sans"
    fontSize: 13px
    fontWeight: 500
    lineHeight: 18px
    letterSpacing: 0.1px
  label-sm:
    fontFamily: "Instrument Sans"
    fontSize: 11px
    fontWeight: 600
    lineHeight: 14px
    letterSpacing: 0.4px
  mono-md:
    fontFamily: "Red Hat Mono"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0px
  mono-sm:
    fontFamily: "Red Hat Mono"
    fontSize: 11px
    fontWeight: 400
    lineHeight: 14px
    letterSpacing: 0px
```

## Layout & Spacing

Designed primarily for **1440x900** desktop application windows with graceful reflow down to **1024px**. The application shell pairs a fixed `36px` custom Windows title bar, a collapsible `224px` navigation sidebar (`64px` collapsed), and an independently scrollable main studio canvas with `20px` outer padding and `12px`–`16px` compact grid gutters.

```yaml
spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 12px
  gutter-lg: 16px
  gutter-xl: 20px
  section: 24px
  page-margin: 20px
```

## Elevation & Depth

Hierarchy relies on **tonal obsidian layering** (`surface-container-lowest` for titlebar and window chrome, `surface-container-low` for sidebar and inspector rails, `surface-container` for studio panels, `surface-container-high` for interactive cards) combined with crisp `1px` `outline-variant` hairline borders and subtle `backdrop-blur-md` frosted glass on floating overlays, modals, and live desktop preview HUDs.

## Shapes

Sharp, disciplined desktop geometry: `4px` (`sm`) for inputs, badges, and compact toolbars; `6px` (`DEFAULT`) for buttons and list rows; `8px` (`md`) for studio panels and media thumbnails; `12px` (`lg`) for modals and hero desktop preview frames. Avoid overly bubbly pill cards.

```yaml
rounded:
  sm: 4px
  DEFAULT: 6px
  md: 8px
  lg: 12px
  full: 9999px
```

## Motion & Micro-interaction

Interactions are immediate and mechanical like native WinUI 3 controls: `100ms` hover and toggle transitions, `180ms` panel and drawer entrances, `0ms` layout shifts.

```yaml
motion:
  state-change:
    duration: 100ms
    delay: 0ms
    timingFunction: ease-out
  surface-enter:
    duration: 180ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
  surface-exit:
    duration: 120ms
    delay: 0ms
    timingFunction: cubic-bezier(0.3, 0, 1, 1)
```

## Voice & Content Strategy

- **Tone of voice:** Precise, technical, and direct. Labels name exact Windows parameters (e.g., *Acrylic Opacity*, *60 FPS Cap*, *Explorer.exe Hook*) rather than marketing fluff.
- **Capitalisation:** Title Case for studio names, navigation items, and dialog headers; Sentence case for helper descriptions and status messages.
- **Button labels:** Action-oriented verb + object (*Apply Theme*, *Export Profile*, *Pause Queue*, *Retry Install*).
- **Numbers & telemetry:** Always `tabular-nums` in `Red Hat Mono` for FPS, MB/s, percentages, pixel dimensions, and hex codes.

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Input Field** → `@components/input-field.html` — `input-field-text`, `input-field-icon`
- **Slider** → `@components/slider.html` — `slider-continuous`, `slider-discrete`, `slider-range`
- **Tabs** → `@components/tabs.html` — `tabs-horizontal`, `tabs-with-icon`
- **Toggle** → `@components/toggle.html` — `toggle-standard`, `toggle-label`, `toggle-description`
