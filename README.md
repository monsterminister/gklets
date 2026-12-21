# Gklets

**Shell output on your Mac desktop – a lightweight, native successor to GeekTool.**

🌐 [Website](https://monsterminister.github.io/gklets/) · ⬇️ [Download](https://github.com/monsterminister/gklets/releases/latest) · 🧰 [More projects by Martin Schenk](https://monsterminister.github.io/)

![Clock, date and weather as a Gklet](docs/hero.jpg)

Remember GeekTool and its *geeklets*? Gklets brings the idea back for current macOS: every **Gklet** is a small desktop widget that shows the output of a shell command (or an image) and refreshes it at the interval you choose. No web views, no frameworks, no dependencies – one native Swift/AppKit app that uses almost no CPU.

If you can write it in the Terminal, you can put it on your desktop.

![Gklets on a desktop: clock and weather, calendar and system info](docs/desktop.jpg)

### Your desktop, your layout

![Many Gklets: clock and weather, calendar, world clock, disks, top memory, system info, online status and battery](docs/screenshot.jpg)

| Just the essentials | Arranged your way |
|---|---|
| ![Only clock, weather and calendar](docs/minimal.jpg) | ![The same Gklets in a different arrangement](docs/arranged.jpg) |

## Features

- **Any shell command as a widget** – clock, calendar, system info, weather, ping, disk space, your own scripts …
- **Pictures** – show an image file or a picture from the web that refreshes, e.g. a satellite image of the Earth or a webcam
- **Stays put on every screen** – anchor a Gklet to one of 9 positions (corners, edges, center); it keeps its place when you switch between your laptop and a big monitor
- **Edit mode** – drag and resize Gklets with the mouse, pick positions and text alignment in a small panel
- **Peek** – click the menu bar icon or press **⌃⌥⌘Space** to bring all Gklets in front of your windows for a moment
- **Behind the desktop icons** – Gklets sit between wallpaper and icons, so you can still drop files on your desktop
- **Click actions** – e.g. click the calendar to open Calendar
- **Colors** – ANSI escape codes from your scripts are rendered (bold, dim, 16/256/RGB colors)
- **Per-line styles** – one big thin clock line, smaller lines below, all from one script
- **A config file that explains itself** – JSON with comments; Gklets keeps your comments when it saves
- **Ready-made scripts and examples** – system info, calendar (with ISO weeks and holidays), clock & weather, world clock, battery bar, online status and more
- **Stable** – commands run in the background with a timeout; a hanging script never freezes anything
- **English and German** user interface

## Requirements

- macOS 14 (Sonoma) or later on an **Apple Silicon** Mac
- To build from source: the Xcode Command Line Tools (`xcode-select --install`)

## Installation

**Download:** get the latest `Gklets-x.y.z.dmg` from the [Releases](https://github.com/monsterminister/gklets/releases) page, open it and drag **Gklets** to **Applications**. The app is signed with a Developer ID and notarized by Apple, so it opens without warnings.

**Homebrew:**

```bash
brew trust monsterminister/tap    # once: Homebrew only loads casks from taps you trust
brew install --cask monsterminister/tap/gklets
```

**Updates:** from version 1.0.1 on, Gklets checks GitHub at launch and once a day and tells you when a new version is out (Settings → *Check for Updates Automatically*). Homebrew users update with `brew upgrade`.

On first launch Gklets creates `~/.config/gklets/` with a commented example configuration and its scripts. Turn on *Launch at Login* in the Settings window if you like.

**Build from source** – takes about a minute:

```bash
git clone https://github.com/monsterminister/gklets.git
cd gklets
./Tools/make_signing_cert.sh   # optional, once: a local signing certificate (see below)
./build.sh
```

`build.sh` compiles the app, installs it to `~/Applications/Gklets.app` and starts it.

## Quick start

1. After the first start you see a clock with date and weather, a calendar and a system-info panel on your desktop.
2. **Click the menu bar icon** (a little window with `>_`) to bring all Gklets to the front for two seconds.
3. **Right-click the icon** for the menu:
   - **Edit Mode** – move and resize Gklets, choose positions in the *Gklet Position* panel, and add new Gklets with **New Gklet …**
   - **Settings …** – launch at login, open `config.json` (everything else is set there; changes apply within 2 seconds) and the config folder, plus version and credits
4. Open `~/.config/gklets/config.json`: the top of the file explains every field, and at the end of the list you find more example Gklets to switch on.

## Usage

### Peek – show all Gklets for a moment
Gklets live on the desktop, behind your windows. To glance at them:
- **click the menu bar icon**, or
- press **⌃⌥⌘Space** (configurable): tap it to show them for 2 seconds, hold it to keep them visible until you let go, tap again to hide them right away.

They fade in front of your frosted windows – or, if you prefer, your desktop picture or any picture you choose (`peekBackground`) – and go back afterwards. Clicking the background ends the peek early; Gklets with a click action are clickable while shown.

### Edit mode
![Edit mode with the Gklet Position panel](docs/edit-mode.jpg)

Right-click the menu bar icon → **Edit Mode**. The Gklets come to the front in front of the same background as when peeking. Drag Gklets with the mouse and resize them at the bottom-right corner; positions are saved automatically. In the **Gklet Position** panel, click a Gklet (orange frame) and then
- pick one of **9 positions** (left/center/right × top/middle/bottom) – the Gklet stays in that corner on every screen size,
- pick the **text alignment** (left, center, right),
- tick **Size follows output** to let a Gklet grow and shrink with its output – handy for lists of changing length such as drives or processes (new Gklets with your own command start with it on);
- tick **Directly clickable** to keep a Gklet with a click action above the desktop icons, so a click reaches it directly (otherwise click actions work while peeking).

**New Gklet …** in the panel offers ready-made templates – clock & weather, calendar, world clock, disks, battery, online status, countdown, the Earth from space and more – or your own command. Pick one, adjust name, command and interval, try it right in the dialog, and the new Gklet appears in the middle of the screen, ready to be placed. The templates are the examples in the bundled `config.json`: every entry there with a `// ── Gklet: name – description` line shows up in the dialog. **Reload Gklets** reloads `config.json` and runs every Gklet again. **Edit config.json …** leaves edit mode and opens the file. Clicking the background deselects the current Gklet; **Esc** or **Done** ends edit mode.

When you drag a Gklet, its anchor is set to the third of the screen it lands in. Drag it to another display and it remembers that display; if the display is disconnected, the Gklet shows up on the main screen.

### Menu
Right-click (or ⌃-click / ⌥-click) the menu bar icon: edit mode, turn single Gklets on or off, **Settings …**, quit. That's all – peeking is a left-click on the icon (or the shortcut shown in its tooltip), and new Gklets, reloading and editing `config.json` live in the edit-mode panel.

The **Settings** window holds *Launch at Login*, buttons to edit `config.json` and to open the config folder, and the version, license and credits.

## Configuration: `~/.config/gklets/config.json`

The file is **JSON with comments (JSON5)**: `//` and `/* */` comments and trailing commas are allowed. It starts with a reference of all fields, every Gklet has a `// ── Gklet: name – description` line, and commented-out examples wait at the end of the list. When Gklets saves changes itself (edit mode, menu), it patches only the affected values, so your comments and formatting stay intact.

The smallest possible Gklet:
```json5
{ "name": "uptime", "command": "uptime", "interval": 60,
  "anchor": "center", "x": 0, "y": 0, "width": 420, "height": 30 }
```

### Gklet fields
| Field | Meaning | Default |
|---|---|---|
| `name` | Display name in the menu | |
| `type` | `shell` or `image` (file or URL) | `shell` |
| `enabled` | active? | `true` |
| `command` | Shell command (zsh) | |
| `path` | Image file or URL (for `image`); web images are always fetched fresh, so webcams stay current | |
| `interval` | Seconds between refreshes (0 = run once) | 10 |
| `timeout` | Command is terminated after this many seconds | 10 |
| `onClick` | Shell command run on click, e.g. `open -b com.apple.iCal` (Calendar) or `open -a Terminal`. Without `onClick`, Gklets are click-through. | – |
| `aboveIcons` | `true` = this Gklet sits above the desktop icons, so clicks reach it directly. Overrides the global setting. | global value |
| `anchor` | `topLeft`, `top`, `topRight`, `left`, `center`, `right`, `bottomLeft`, `bottom`, `bottomRight` | `topLeft` |
| `x`, `y` | Distance from the anchor edge in points (for center: offset from the screen center), excluding menu bar and Dock | required |
| `width`, `height` | Size in points | required |
| `autoSize` | `true` = the size follows the output: the Gklet grows and shrinks with it, the anchored edge stays in place. `width`/`height` are then only used when you turn it off. Shell Gklets only. | `false` |
| `screen` | Display index (0 = main display) | 0 |
| `font` | `mono`, `system` or a font name | `mono` |
| `fontSize`, `fontWeight` | e.g. 14, `thin`/`light`/`bold` | 13, `regular` |
| `color`, `background` | `#RRGGBB` or `#RRGGBBAA` | white / transparent |
| `align` | `left`, `center`, `right` | `left` |
| `shadow`, `cornerRadius`, `padding` | Appearance | off / 0 / 0 |
| `lineStyles` | A style per output line: `[{ "fontSize": 96, "fontWeight": "thin" }, { "fontSize": 22, "color": "#FFFFFFCC" }]`. Each entry may set `font`, `fontSize`, `fontWeight`, `color` and `spaceBefore` (extra space above the line, in points); the last one repeats for further lines. | – |

### Global settings
| Field | Meaning | Default |
|---|---|---|
| `shell` | Shell used to run commands | `/bin/zsh` |
| `path` | PATH for all commands (includes Homebrew) | |
| `peekHotkey` | Global shortcut to show all Gklets, e.g. `ctrl+opt+cmd+space`, `cmd+shift+space`, `ctrl+f12`. Modifiers: `ctrl`, `opt`, `cmd`, `shift`; keys: `a`–`z`, `0`–`9`, `space`, `f1`–`f12` (US key positions). Empty string = off. | `ctrl+opt+cmd+space` |
| `peekSeconds` | How long the Gklets stay in front after a tap or click | 2 |
| `peekVeil` | Strength of the frosted background while peeking: `0` = none, `1` = full blur | 0.5 |
| `peekColor` | Tint of that background, `#RRGGBB` or `#RRGGBBAA` (AA = opacity), e.g. `#1E3A8A55` for a blue tint | `#00000033` |
| `peekBackground` | What you see behind the Gklets while peeking: `windows` = your windows, frosted (strength `peekVeil`); `wallpaper` = the desktop picture; or a path to a picture, e.g. `~/Pictures/peek.jpg`. `peekColor` tints all of them. If your wallpaper is a moving (Aerial) one or changes automatically, macOS may only report a still or default picture – then use a picture path instead. | `windows` |
| `aboveIcons` | Where Gklets rest: `false` = behind the desktop icons (you can drop icons on them; click actions work while peeking), `true` = above the icons (directly clickable, but they cover icons) | `false` |

## Bundled scripts and example Gklets

On first launch, Gklets copies its scripts to `~/.config/gklets/scripts/` (existing files are never overwritten). Each one has its settings at the top and ready-made variants as comments – remove the leading `# ` to enable one.

- **`clock.sh`** – time, date and weather, one per line, styled via `lineStyles`. Variants for seconds, 12-hour clock and date formats; the date follows the system language.
- **`weather.sh`** – weather from [wttr.in](https://wttr.in) (no API key): icon, temperature, condition, wind, humidity, sunrise and sunset. Place, units and fields are set at the top; results are cached for 15 minutes, and the last known weather is shown when offline.
- **`calendar.sh`** – month calendar: week start (Monday/Sunday), highlight style for today, dimmed weekends, ISO week numbers, Austrian public holidays, language. Pass a date to show another month: `calendar.sh 2027-04-15`.
- **`sysinfo.sh`** – machine, network, memory, disk, battery, load and uptime, with many variants.

**Example Gklets** – commented out at the end of the Gklet list in `config.json`: world clock, top memory, disks, battery bar, online status (ping), computer label (name and IP in big letters, handy on lab computers), countdown, now playing (Music), a weather card from wttr.in, a sample **picture** that ships with Gklets and the **Earth** live from the NOAA weather satellite GOES-19 (public domain) – any webcam that offers a JPEG URL works the same way. Remove the `//` in front of an entry's lines to enable it.


## Writing your own Gklets

- **Try the command in Terminal first.** Gklets runs it with `zsh -c` and the `path` from the config, in your home folder.
- **Keep it quick.** Commands that take longer than `timeout` are stopped. For slow sources, cache the result (see `weather.sh`).
- **Pick a sensible `interval`.** A clock needs 1–5 seconds, a calendar 10 minutes, the weather even less often.
- **Longer logic belongs in a script** in `~/.config/gklets/scripts/` – then `command` is just its path.
- **Colors:** Gklets understands the usual terminal escape codes:
  ```bash
  printf '\e[1mbold\e[0m \e[2mdim\e[0m \e[7minverse\e[0m \e[31mred\e[0m \e[38;5;208morange\e[0m\n'
  ```
  Supported: bold (1), dim (2), italic (3), underline (4), inverse (7), 16 colors (30–37, 90–97, background 40–47, 100–107), 256 colors (38;5;n) and RGB (38;2;r;g;b).

## Remote control

```bash
swift Tools/gklets-ctl.swift edit     # toggle edit mode
swift Tools/gklets-ctl.swift reload   # reload configuration
swift Tools/gklets-ctl.swift peek     # show all Gklets
swift Tools/gklets-ctl.swift new      # open the "New Gklet" dialog
swift Tools/gklets-ctl.swift settings # open the Settings window
```
These post the distributed notifications `at.local.gklets.toggleEdit`, `at.local.gklets.reload`, `at.local.gklets.peek`, `at.local.gklets.new` and `at.local.gklets.settings`, so you can also trigger them from Shortcuts or your own keyboard shortcuts.

## Languages

The user interface is available in **English** and **German** and follows the macOS system language (System Settings → General → Language & Region; per app under "Applications").

English is the base language in the code (`L("…")` in `Sources/main.swift`); translations live in `Localization/<language>.lproj/Localizable.strings`. To add a language, copy `Localization/de.lproj` to e.g. `fr.lproj`, translate the values and add the language code to `CFBundleLocalizations` in `build.sh`. Pull requests welcome.

## Why Gklets?

- **GeekTool** was great, but it has not been maintained for years and crashes on current macOS.
- **Übersicht** is powerful, but every widget is a little web app (JSX/React) running in a web view. Gklets keeps GeekTool's simplicity: one line of shell is a widget.
- Compared with GeekTool, Gklets runs every command in the background with a timeout, never overlaps runs of the same Gklet, refreshes after sleep, repositions when displays change and only ever runs once.

## Development

- **Build:** `./build.sh` compiles `Sources/*.swift` with `swiftc` (no Xcode project needed), bundles the app outside `~/Documents` (iCloud adds attributes there that `codesign` rejects), installs it to `~/Applications` and restarts it – via launchd if *Launch at Login* is on.
- **Code signing:** `./Tools/make_signing_cert.sh` creates a self-signed certificate "Gklets Local Code Signing" in your login keychain (once). `build.sh` then signs with it, so the app keeps the same identity across builds and firewalls such as Little Snitch don't ask again after every rebuild. Without the certificate, `build.sh` signs ad hoc.
- **Release:** `./release.sh` builds `dist/Gklets-<version>.dmg`: signed with your Developer ID (hardened runtime), notarized and stapled – app and disk image – and checked with Gatekeeper. It needs a "Developer ID Application" certificate in the keychain and notarization credentials stored once with `xcrun notarytool store-credentials "gklets-notary" --apple-id <Apple ID> --team-id <Team ID>` (app-specific password). The version comes from the file `VERSION`.
- **Icon:** edit `Tools/make_icon.swift`, then run `./Tools/make_icns.sh` and `./build.sh`.
- **Test a fresh install:** `GKLETS_CONFIG_DIR=/some/empty/dir ~/Applications/Gklets.app/Contents/MacOS/Gklets` runs a separate instance against another config folder; add `-AppleLanguages '(en)'` to try another language.
- **Layout:** `Sources/main.swift` (app), `Sources/ConfigPatcher.swift` (comment-preserving config saving), `Defaults/` (example config and scripts shipped in the app), `Localization/` (UI translations), `Tools/` (icon, signing certificate, remote control), `docs/` (images).
- Documentation, code comments and script comments are maintained in English.

## License

MIT – see [LICENSE](LICENSE).
