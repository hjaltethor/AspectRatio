# Aspect Ratio

A World of Warcraft Forever addon that reminds hunters when they forget to turn on an aspect.

## Features

- Pulsing on-screen reminder with an optional warning sound when no aspect is active
- Pick a specific aspect (or any / none) per content type: open world, city/inn, dungeon, raid, battleground/arena
- Warns about the wrong aspect when a specific one is chosen
- Optional: combat-only reminders, hide while mounted
- Click the reminder to cast your last used aspect, or the one required here (out of combat only; Hawk if you haven't used one yet). A "No Aspect" reminder shows the icon of the aspect a click would cast. Hovering the reminder shows that aspect's spell tooltip
- Movable and resizable (50%–200%) reminder icon
- Appearance options: toggle the border, its blinking and the text, and set the opacity (25%–100%)
- Advanced appearance options, behind **Show advanced options** in the Appearance section (collapsed each time the options open): text and border colors (white by default), and the text font. Choose a font (built-in WoW fonts, plus any fonts other addons register with LibSharedMedia), the text size (8–32) and the outline (none, outline or thick). If a chosen font is no longer available, the default font is used

## Usage

Type `/aspectratio` to open the options, or find **Aspect Ratio** under Options → AddOns.

| Command | Description |
| --- | --- |
| `/aspectratio` | Open options |
| `/aspectratio unlock` / `lock` | Move the reminder |
| `/aspectratio combat` | Toggle combat-only reminders |
| `/aspectratio sound` | Toggle warning sound |
| `/aspectratio mount` | Toggle hiding while mounted |
| `/aspectratio click` | Toggle click-to-cast: casts your last used aspect, or the one required here (out of combat) |
| `/aspectratio test` | Toggle test display |
| `/aspectratio scale <50-200>` | Resize the reminder (percent) |
| `/aspectratio reset` | Reset position |

## License

[MIT](LICENSE)
