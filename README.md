# Ting Ext

Extensions for [Ting](https://github.com/bobuk-io/ting) that cannot be built as Ting
[micro-apps](https://github.com/bobuk-io/ting/blob/main/docs/micro-apps/FORMAT.md) yet: a macOS menu bar app
that hosts them, built on BobukKit. Ting opens them through `ting-ext://` links (see [Links](#links)).

| Extension | What it does |
|---|---|
| Translate | DeepL between English, Polish and Russian while you type; layout fix, spelling, dictionary, learn CSV |
| Calendar | Read-only Day / Week / Month / Year views of macOS Calendar, travel time, join meeting links |
| Confetti | A fullscreen confetti burst over every screen, no panel |

Translate and Calendar are panels, each opened by its own hotkey. The panel is keyboard-first: the footer lists the keys
that work at the moment (a click on a hint does the same), and the gear (⌘K) holds the rest, Settings (⌘,)
and Quit.

## Translate

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/translate-dark.png">
  <img src="docs/images/translate-light.png" width="900" alt="Translate: word typed, its Polish and Russian rows, and the Polish dictionary entry">
</picture>

A text field that translates between English, Polish and Russian through DeepL while you type; one row per
target language. On each pause in typing, before anything leaves the Mac:

1. **Wrong keyboard layout.** "ghbdtn" becomes "привет": words the spell checker does not know are typed
   again on the other enabled layouts, same keys, and the first known word wins.
2. **Source language.** Cyrillic is Russian, Polish letters are Polish, otherwise Apple's NaturalLanguage
   picks between English and Polish.
3. **Spelling.** The macOS spell checker corrects the text; the panel shows what changed.
4. **DeepL** translates into the other two languages. When it detects another source language, the rows
   follow it.
5. **Dictionaries and synonyms.** A single word gets its entry from the macOS dictionary of its language,
   shown in the details pane, and up to six synonyms from the English thesaurus (translated by DeepL for
   Polish and Russian).

| Key | Action |
|---|---|
| ↑ ↓ | Select a row |
| ↩ / ⌘↩ | Copy / paste the selected row (swapped by a setting) |
| ⌥↩ | Translate what you typed, without the layout fix or the correction |
| ⇥ | Put the layout fix or the correction into the field |
| ⌘L | Add the entry to `learn.csv` (an Anki list), or remove it |
| ⌘O | Look the word or phrase up in Dictionary.app |
| ⌘D, ⌘↑ ⌘↓ | Show or hide the details pane (also a setting), scroll it |
| Esc, ⌘W | Close |

`"engine": "mock"` in `config.json` translates offline from a small word table, for tests.

## Calendar

A read-only view of the calendars in macOS Calendar (EventKit), meant to be read and navigated without the
mouse.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/day-dark.png">
  <img src="docs/images/day-light.png" width="400" alt="Calendar Day view">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/week-dark.png">
  <img src="docs/images/week-light.png" width="400" alt="Calendar Week view">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/month-dark.png">
  <img src="docs/images/month-light.png" width="400" alt="Calendar Month view with the day pane">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/year-dark.png">
  <img src="docs/images/year-light.png" width="400" alt="Calendar Year view">
</picture>

- **Day**: a list of events, a week back and a week ahead of the selected day, with travel time, location,
  RSVP and the meeting link. ↩ joins the selected meeting.
- **Week**: seven columns of hours with an all-day row (A shows all of it). Travel time is drawn before
  each event.
- **Month**: six weeks of event chips; an all-day event over several days is one bar across them. It scrolls by week, so 31 December is followed by the next week, not
  by a jump to January; the first day of a month reads "1 Jan" (or "1 Jan 2027") in bold. The title names
  the month shown whole, otherwise every month with at least a week in view.
- **Year**: twelve small months, three rows. It scrolls by quarter (⌥↑ ⌥↓), with the neighbouring
  months' days faded in each month.
- Month and Year have a day pane: space shows it, ⇥ or ↩ moves into it.

Today is tinted in the accent colour; the selected day is filled, the same way whether or not it is today.

| Key | Action |
|---|---|
| ← → | Day |
| ↑ ↓ | Event; week in Month and Year |
| ⌘← ⌘→ | The view's own period: day, week, month or year |
| ⌥← ⌥→, ⇧← ⇧→ | Month, year |
| T, ⌘T | Today |
| D W M Y, ⌘1-⌘4 | Day, Week, Month, Year view |
| ↩ | Join the meeting; in Month and Year, go into the day pane |
| ⌘O | Open the event in Calendar, or open Outlook (a setting) |
| H | Hide events: they stay in place, in one colour with only their times, for sharing the screen |

Meeting links are found in the URL, location and notes (Meet, Zoom, Teams, Webex, Jitsi, Whereby, Slack, TrueConf and the hosts
listed in `meetingHosts`).

## Confetti

`ting-ext://confetti` fires two cannons from the bottom corners of every screen, on every Space and over
full-screen apps; clicks go through and nothing takes focus. The pieces pop, slow down in the air, flutter
and fall off the screen, which ends the burst. There is no panel: bind the link to a key in Ting.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/confetti-dark.png">
  <img src="docs/images/confetti-light.png" width="440" alt="Confetti: paper and dots in the Rainbow palette, fluttering down">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/confetti-halloween-dark.png">
  <img src="docs/images/confetti-halloween-light.png" width="440" alt="Confetti: the Halloween emoji set, pumpkins, ghosts, bats and spiders">
</picture>

Settings › Confetti tunes it; each change saves and fires a preview, so you see it at once.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/confetti-settings-dark.png">
  <img src="docs/images/confetti-settings-light.png" width="600" alt="Confetti settings: Burst sliders, then Shape and Palette with Edit Sets and Edit Palettes">
</picture>

- **Burst**: pieces per cannon, spread (the cannon's cone: narrow shoots a jet, wide a fan), gravity
  (less floats longer) and size. Reset puts the four back.
- **Pieces**: a drawn shape (mixed paper and dots, paper, dots, streamers, stars, hearts) in a palette, or
  an emoji set. Emoji sets take a skin tone for people and hands (🎅, 👍); faces like 🥳 have none.
- **Sets**: emoji sets start as Party, Halloween, Christmas, Valentine's, New Year, Easter, St Patrick's,
  Lunar New Year and Diwali; palettes as Rainbow, Black & white, Gold and Pastel. They are yours to change:
  Edit Sets… and Edit Palettes… open a table to rename, refill, add (+ copies the selected row) or remove
  (−) them, and Restore Defaults brings the originals back.

The `confetti` section of `config.json`:

| Key | Default | Meaning |
|---|---|---|
| `pieces` | `300` | Pieces from each cannon, 50–1000 |
| `spread` | `46` | The cannon's cone in degrees, 10–120 |
| `gravity` | `650` | Pull in pt/s², 100–2000 |
| `size` | `1` | Piece size multiplier, 0.5–3 |
| `shape` | `"mixed"` | `mixed`, `paper`, `dots`, `streamers`, `stars`, `hearts`, or `emoji` |
| `emojiSet` | `"Party"` | The set `emoji` throws, by name |
| `skinTone` | `"none"` | `none`, `light`, `mediumLight`, `medium`, `mediumDark`, `dark` |
| `palette` | `"Rainbow"` | The palette drawn shapes use, by name |
| `emojiSets` | the nine above | `[{"name": "Party", "emoji": "🎉🥳🎈"}, …]` |
| `palettes` | the four above | `[{"name": "Gold", "colors": ["#FFD700", "#DAA520", …]}, …]` |

Numbers out of range take the nearest bound; anything unreadable takes the default. An empty or missing
`emojiSets` or `palettes` is the defaults, so there is always something to pick.

## Build

```sh
swift build -c release   # .build/release/TingExt
swift test               # TranslateCore, CalendarCore, AppCore
```

Calendar needs a signed app bundle: macOS asks for Calendar access only from an app with
`NSCalendarsFullAccessUsageDescription`. App icon: `Assets/AppIcon.png`; `Scripts/icon.sh` turns it into an `.icns`.

## Links

For hotkey tools, Shortcuts or `open` in a terminal:

| Link | Does |
|---|---|
| `ting-ext://translate` | Show Translate |
| `ting-ext://translate?text=słowo` | Show it with the text filled in |
| `ting-ext://calendar` | Show Calendar |
| `ting-ext://calendar?view=week` | Show it in `day`, `week`, `month` or `year` view |
| `ting-ext://confetti` | Fire the confetti |
| `ting-ext://<id>/toggle` | Open or close the panel, so the same key closes it again |
| `ting-ext://settings`, `ting-ext://settings/calendar` | Settings, at a page |

## Layout

```
Sources/
  TranslateCore/   translation pipeline: layout fix, language guess, spelling, DeepL
  CalendarCore/    dates, windows, keys, meeting links, settings
  AppCore/         config.json model: look + sections
  TingExt/
    App/           menu bar, Settings window, shared theme, PlaygroundExtension protocol
    Translate/     panel, model, services, settings page
    Calendar/      panel, Day / Week / Month / Year views, settings page
    Confetti/      fullscreen burst, settings page
Vendor/BobukKit    0.17.3
```

## Adding an extension

1. Put pure logic in a new `Sources/<Name>Core` target, UI in `Sources/TingExt/<Name>/`.
2. Implement `PlaygroundExtension` (id, title, SF Symbol, hotkey, `toggle`/`show`, `settingsView`).
   Register its hotkey with `AppHotkeys.set(_:id:action:)` using a unique id.
3. Add it to `extensions` in `App/AppDelegate.swift`. It shows up in the menu and in Settings.

## Files

`~/.config/ting-ext/config.json` (mode 600: it holds the DeepL key), one section per extension:

```json
{
  "appearance": "system",
  "theme": { "light": { "preset": "github", "panel": "#ffffff", "accent": "#0969da" }, "dark": { … } },
  "translate": { "deepLKey": "…", "hotkeyEnabled": true, "hotkey": "option+cmd+t", "learnEnabled": true, … },
  "calendar": { "calendars": null, "meetingHosts": [], "hotkeyEnabled": false, "hotkey": "option+cmd+c" },
  "confetti": { "pieces": 300, "spread": 46, "gravity": 650, "size": 1, "shape": "mixed", "palette": "Rainbow", … }
}
```

- `appearance` and `theme` drive the whole app; Settings › General writes them back.
- `translate`: the DeepL key, hotkey, ↩ action, learn list, dictionaries, synonyms, details;
  `"engine": "mock"` translates offline.
- `calendar`: `calendars` null = all calendars; `meetingHosts`; the hotkey.
- `confetti`: the burst, shape and sets; see [Confetti](#confetti).
- `learn.csv` (Translate's Anki list) sits next to it.
- `TING_EXT_CONFIG` points to another file. Debug builds with `TING_MOCK_CALENDAR=1` show mock events.
- Panel text size and panel positions: UserDefaults (`by.alay.ting-ext`).

The file is watched: hand edits apply at once.
