# Gklets

Shell output on your Mac desktop – a lightweight, native successor to GeekTool.

Native Swift/AppKit app, no dependencies, no web views. Each *Gklet* is a small desktop widget that shows the output of a shell command (or an image) and refreshes it at an interval you choose.

## Build & install
```bash
./build.sh
```
→ `~/Applications/Gklets.app`, launched right away.

**Code signing:** run `./Tools/make_signing_cert.sh` once to create a self-signed certificate ("Gklets Local Code Signing") in your login keychain. `build.sh` then signs with it, so the app keeps the same code identity across builds and firewalls such as Little Snitch don't ask again after every rebuild. Without the certificate, `build.sh` falls back to ad-hoc signing.

To change the icon, edit `Tools/make_icon.swift`, then run `./Tools/make_icns.sh` and `./build.sh`.

## Usage
### Show all Gklets (peek)
Gklets live on the desktop, behind your windows. To glance at them:
- **click the menu bar icon**, or
- press **⌃⌥⌘N** (configurable): tap it to show them for 2 seconds, hold it to keep them visible until you let go, tap again to hide them right away.

They fade in front of a frosted, slightly darkened screen and go back to the desktop afterwards. Clicking the background ends the peek early; Gklets with an `onClick` action stay clickable while shown.

### Menu bar icon
**Right-click** (or ⌃-click / ⌥-click) the icon to open the menu. In edit mode, a normal click opens the menu as well.
- **Edit mode**: drag Gklets with the mouse, resize them at the bottom-right corner – positions are saved to `config.json` automatically.
  The **Gklet-Position** panel appears alongside: click a Gklet (orange frame), then
  - pick one of 9 positions (left/center/right × top/middle/bottom) – the Gklet stays in that corner on every screen size
  - pick the text alignment inside the Gklet (left, center, right)
  - tick **Direkt anklickbar** to keep a Gklet with a click action above the desktop icons, so a click reaches it directly (otherwise click actions work while peeking)

  When you drag a Gklet, its anchor is set automatically to the third of the screen it lands in. Drag it to another display and it remembers that display; if the display is disconnected, it shows up on the main screen.
- **Neues Gklet …** – enter a name, a command and an interval, try the command right in the dialog, then place the new Gklet with the mouse (it opens in edit mode, sized to its output)
- Enable/disable individual Gklets
- **Edit config.json …** – changes are picked up automatically within 2 seconds
- **Launch at login** – installs a LaunchAgent (also restarts Gklets if it ever crashes)

## Configuration: `~/.config/gklets/config.json`
The file is **JSON with comments (JSON5)**: `//` and `/* */` comments and trailing commas are allowed. A fresh config starts with a reference of all fields at the top. When Gklets saves changes itself (edit mode, toggling a Gklet in the menu), it patches only the affected values, so your comments and formatting stay intact. The example config ships as `Defaults/config.json`.

| Field | Meaning | Default |
|---|---|---|
| `name` | Display name in the menu | |
| `type` | `shell` or `image` | `shell` |
| `enabled` | active? | `true` |
| `command` | Shell command (zsh) | |
| `path` | Image file or URL (for `image`) | |
| `interval` | Seconds between refreshes (0 = run once) | 10 |
| `timeout` | Command is terminated after this many seconds | 10 |
| `anchor` | `topLeft`, `top`, `topRight`, `left`, `center`, `right`, `bottomLeft`, `bottom`, `bottomRight` | `topLeft` |
| `x`, `y` | Distance from the anchor edge in points (for center: offset from the screen center), excluding menu bar and Dock | required |
| `width`, `height` | Size in points | required |
| `screen` | Display index (0 = main display) | 0 |
| `onClick` | Shell command run on click, e.g. `open -b com.apple.iCal` (Calendar) or `open -a Terminal`. Without `onClick`, Gklets are click-through. | – |
| `aboveIcons` | `true` = this Gklet sits above the desktop icons, so clicks reach it directly. Overrides the global setting. | global value |
| `font` | `mono`, `system` or a font name | `mono` |
| `fontSize`, `fontWeight` | e.g. 14, `thin`/`light`/`bold` | 13, `regular` |
| `color`, `background` | `#RRGGBB` or `#RRGGBBAA` | white / transparent |
| `align` | `left`, `center`, `right` | `left` |
| `shadow`, `cornerRadius`, `padding` | Appearance | off / 0 / 0 |
| `lineStyles` | A style per output line: `[{ "fontSize": 96, "fontWeight": "thin" }, { "fontSize": 22, "color": "#FFFFFFCC" }]`. Each entry may set `font`, `fontSize`, `fontWeight`, `color` and `spaceBefore` (extra space above the line, in points); the last one repeats for further lines. | – |

Global settings:
| Field | Meaning | Default |
|---|---|---|
| `shell` | Shell used to run commands | `/bin/zsh` |
| `path` | PATH for all commands (includes Homebrew) | |
| `peekHotkey` | Global shortcut to show all Gklets, e.g. `ctrl+opt+cmd+n`, `cmd+shift+space`, `ctrl+f12`. Modifiers: `ctrl`, `opt`, `cmd`, `shift`; keys: `a`–`z`, `0`–`9`, `space`, `f1`–`f12` (US key positions). Empty string = off. | `ctrl+opt+cmd+n` |
| `peekSeconds` | How long the Gklets stay in front after a tap or click | 2 |
| `peekVeil` | Strength of the frosted background while peeking: `0` = none, `1` = full blur | 0.5 |
| `peekColor` | Tint of that background, `#RRGGBB` or `#RRGGBBAA` (AA = opacity), e.g. `#1E3A8A55` for a blue tint | `#00000033` |
| `aboveIcons` | Where Gklets rest: `false` = behind the desktop icons (you can drop icons on them; click actions work while peeking), `true` = above the icons (directly clickable, but they cover icons) | `false` |

## Bundled scripts
On first launch, Gklets copies its example scripts to `~/.config/gklets/scripts/` (existing files are never overwritten):

- **`sysinfo.sh`** – machine, network, memory, disk, battery, load and uptime. Each section lists ready-made variants as comments; remove the leading `# ` to enable one.
- **`clock.sh`** – time, date and weather, one per line; the default config styles each line via `lineStyles` (big thin clock, smaller date and weather). Variants for seconds, 12-hour clock and date formats; the date follows the system language.
- **`weather.sh`** – weather from [wttr.in](https://wttr.in) (no API key): icon, temperature, condition, wind, humidity, sunrise and sunset. Place, units and the shown fields are set at the top; results are cached for 15 minutes, and the last known weather is shown when offline.
- **`calendar.sh`** – month calendar with settings at the top: week start (Monday/Sunday), highlight style for today, dimmed weekends, ISO week numbers, Austrian public holidays, language. Pass a date to show another month: `calendar.sh 2027-04-15`.

The templates live in `Defaults/scripts/` and ship inside the app bundle.

The example config also contains **commented-out example Gklets** at the end of the list – world clock, top memory, disks, battery bar, online status (ping), computer label (name and IP in big letters, handy on school or lab computers), countdown, now playing (Music) and an image. Remove the `//` in front of an entry's lines to enable it.

## Colors in scripts (ANSI)
Gklets understands the usual terminal escape codes, e.g.:
```bash
printf '\e[1mbold\e[0m \e[2mdim\e[0m \e[7minverse\e[0m \e[31mred\e[0m \e[38;5;208morange\e[0m\n'
```
Supported: bold (1), dim (2), italic (3), underline (4), inverse (7), 16 colors (30–37, 90–97, background 40–47, 100–107), 256 colors (38;5;n) and RGB (38;2;r;g;b).

## Remote control
```bash
swift Tools/gklets-ctl.swift edit     # toggle edit mode
swift Tools/gklets-ctl.swift reload   # reload configuration
swift Tools/gklets-ctl.swift peek     # show all Gklets
swift Tools/gklets-ctl.swift new      # open the "Neues Gklet" dialog
```
These post the distributed notifications `at.local.gklets.toggleEdit`, `at.local.gklets.reload`, `at.local.gklets.peek` and `at.local.gklets.new`, so you can also trigger them from Shortcuts or a keyboard shortcut.

## Why it is more stable than GeekTool
- Commands run asynchronously in the background with a timeout – a hanging script never blocks the app
- No overlapping runs: a Gklet only starts again once the previous run has finished
- Automatic refresh after sleep and repositioning when displays change
- Only one instance runs at a time

## Languages
The user interface is available in **English** and **German** and follows the macOS system language (System Settings → General → Language & Region; per app under "Applications").

English is the base language in the code (`L("…")` in `Sources/main.swift`); translations live in `Localization/<language>.lproj/Localizable.strings`. To add a language, copy `Localization/de.lproj` to e.g. `fr.lproj`, translate the values and add the language code to `CFBundleLocalizations` in `build.sh`.

To try another language without changing the system setting:
```bash
GKLETS_CONFIG_DIR=/tmp/gklets-test ~/Applications/Gklets.app/Contents/MacOS/Gklets -AppleLanguages '(en)'
```

## Development
- `GKLETS_CONFIG_DIR=/some/empty/dir ~/Applications/Gklets.app/Contents/MacOS/Gklets` runs a separate instance against another config folder – handy for testing a fresh install.
- Documentation, code comments and script comments are maintained in English; UI texts are English in code with a German translation.

## License
MIT – see [LICENSE](LICENSE).
