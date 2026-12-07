<p align="center">
  <img src="docs/menu.png" alt="Brio's menu bar panel" width="360">
</p>

# Brio

**Unlock the full brightness of your XDR display.** MacBook Pro Liquid Retina XDR, Pro Display XDR and Studio
Display XDR panels can show 1000 nits full-screen and 1600 nits in highlights, but macOS keeps everything that isn't
HDR video at 500 nits. Brio lifts every app into that reserve, from the menu bar.

Brio speaks English and French, and is free and open source.

## Download

Get **Brio.dmg** from the [latest release](../../releases/latest), open it and drag Brio onto the Applications
folder.

<p align="center"><img src="docs/install.png" alt="The Brio disk image window" width="520"></p>

On first launch a welcome window checks that your display is compatible, lets you choose what Brio does at login,
and offers to move it into Applications if you opened it from somewhere else.

<p align="center"><img src="docs/welcome.png" alt="Brio's welcome window" width="420"></p>

Brio keeps itself up to date: it checks GitHub Releases at launch and every 6 hours, then downloads the new version,
replaces itself and reopens in about a second, with your settings and the boost as they were. Automatic installs can
be turned off in **Settings › Updates**, which also has a **Check Now** button.

Brio is not notarized: the first time, macOS may refuse to open it. Go to **System Settings › Privacy & Security**
and click **Open Anyway**.

Requires macOS 15 or later and an XDR display set to an XDR preset (for example *Apple XDR Display (P3-1600 nits)*
in **System Settings › Displays › Preset** — the 500-nit presets have no HDR headroom).

## Features

**Brightness**
- Turn the boost on and off from the menu bar, with a keyboard shortcut (⌃⌥B by default) or ⌥-click / right-click on
  the menu bar icon.
- A slider for the maximum brightness, and the brightness at 100 %: ≈ 800, 1000, 1200 (default) or 1600 nits at full
  macOS brightness.
- Smooth fade in and out; the boost never goes past the headroom macOS has opened, so highlights don't clip.
- Choose the displays: all of them, the MacBook display only, external displays only, or one by one — with one shared
  level or a level per display.

**Eclipse and ring light**
- **Eclipse** makes the screen darker than macOS's lowest brightness, for night time.
- **Ring light**: a bright frame around every screen to light your face in video calls, with adjustable thickness
  and tone (2700–6500 K).

**Automations**
- Turn Brio off after a chosen time.
- Pause below a battery level (on battery only), in Low Power Mode, or when macOS reports your Mac is hot.
- Pauses while the screens sleep, and picks up displays as they are connected or woken.

**Everything else**
- Global shortcuts for on/off, brighter, dimmer, Eclipse and ring light (work on any keyboard layout, AZERTY included).
- A round on-screen indicator when the brightness changes (can be turned off).
- Open at login and enable, open without enabling, or don't open.
- Optional Dock icon.
- A warning when another app keeps changing the display colors.
- URL scheme for automation: `brio://on`, `brio://off`, `brio://toggle`, `brio://brighter`, `brio://dimmer`,
  `brio://eclipse`, `brio://ringlight`, `brio://level?value=0.6`, `brio://settings`, `brio://update`.

## How it works

1. An invisible, one-point, click-through window holds a Metal layer marked as extended dynamic range (EDR). Its
   presence makes macOS raise the panel's backlight and open the HDR headroom; SDR content is dimmed in the display
   pipeline so it looks unchanged.
2. Brio waits for the headroom to stop rising, then multiplies the display's transfer (gamma) table, which lifts all
   SDR content into the headroom. The table works on gamma-encoded values, so ×1.37 in the table is about twice the
   light.
3. Boosted tables are written with 256 samples: the display driver keeps values above 1.0 in a 256-entry table but
   clamps them in a 1024-entry one.
4. Turning Brio off fades the table back to the display's own, then removes the window. Quitting or a crash also puts
   the display back: macOS restores the tables of a process that exits.

No data leaves your Mac.

## Build

```sh
Scripts/build-app.sh        # builds build.noindex/Brio.app, Brio.zip (for the updater) and Brio.dmg
swift test                  # unit tests for the brightness math, automations and display rules
Scripts/release.sh 1.1.0 "What changed"   # tags, builds and publishes a GitHub release
```

The disk image window is laid out by Finder, so the first build may ask to let your terminal control Finder.

`Brio --snapshot <folder>` renders the menu, settings and welcome window to PNG files without touching the display.
Set `BRIO_DEBUG=1` to log the headroom and the applied factor on every update.
