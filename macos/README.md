# Ripe for macOS 🍅

**The same tomato, in your Mac's menu bar.**

This is a native port of [Ripe](../README.md) for macOS 13 Ventura and later:
a Swift menu bar app with the same timer, the same soundscape, and the same
time's-up screen. It shares the plugin's timer rules (ported from `Model.js`,
with the same tests), its translations in `i18n/`, its chime, and the format
of its settings file.

## Install

You need the Xcode Command Line Tools (`xcode-select --install`); the full
Xcode is not required.

```bash
git clone https://github.com/menelaostX99/ripe.git
cd ripe/macos
make install
```

`make install` builds `Ripe.app`, copies it to `/Applications`, and opens it.
The tomato appears in the menu bar. To have it there after every restart,
turn on **Open Ripe at login** in Settings.

The build fetches Blanket's fourteen sounds from
[its repository](https://github.com/rafaelmardojai/blanket) (release 0.8.0)
and bundles them into the app. Ripe itself never goes online.

### Without building

Every push builds the app on GitHub (the **macOS** workflow). Download
`Ripe-macOS` from the latest run's artifacts, unzip it, and move `Ripe.app`
to Applications. The app is not notarized, so macOS will refuse to open it
the first time: right-click it, choose **Open**, then **Open** again (or run
`xattr -dr com.apple.quarantine /Applications/Ripe.app`).

## Use

| On the menu bar icon | Does |
| --- | --- |
| Click | Open or close the panel |
| Right-click or Control-click | A menu: start or pause, skip, start over, sounds, Settings, About |
| Middle-click or Option-click | Skip to the other phase |

**From anywhere**, Control-Option-P (⌃⌥P) starts or pauses the timer. To
change it, open Settings (⌘, or the panel's ⋯ menu), click the shortcut, and type a new one (it needs
⌘, ⌥ or ⌃); Esc cancels and Delete removes it.

The panel keeps to a few keys; everything else is a click away:

| Key | Action |
| --- | --- |
| Space / Return | Start or pause |
| ← → | One minute less or more |
| ↑ ↓ | Five minutes more or less |
| R | Start over |
| E | Type a length in minutes, then Return |
| Esc or ⌘W | Close |
| ⌘, | Settings |
| ⌘Q | Quit Ripe |

Click a sound to mix it in and drag across it to set its level.
Scroll over the minutes, the volume, or a sound's tile to turn it up or
down. Right-click a saved mix to remove it.

On the time's-up screen: Return continues, 5 adds five minutes, S skips the
break, and Esc closes. It covers every display, waits out the keys you were
already typing, and waits for the lock screen to clear.

## Silence notifications while focusing

macOS lets no app switch Do Not Disturb (or any Focus) on by itself, so Ripe
uses two shortcuts that you make once in the **Shortcuts** app:

1. Make a new shortcut named exactly **Ripe Focus On**. Add the action
   **Set Focus**, and set it to turn **Do Not Disturb** **On** until
   **Turned Off**.
2. Make another named exactly **Ripe Focus Off**, with **Set Focus** turning
   **Do Not Disturb** **Off**.
3. Turn on **Silence notifications while focusing** in Ripe's Settings.

Ripe runs the first when a focus session starts and the second when it ends
or pauses. Unlike on Omarchy, Ripe cannot tell whether Do Not Disturb was
already on, so it will switch it off at the end of a session either way.

**Keep the screen awake while focusing** needs nothing: Ripe holds a power
assertion while you focus and lets it go when focus ends.

## From the command line, a key binding, or Shortcuts

`make cli` links a `ripe` command into `/usr/local/bin` (or
`make cli BINDIR=~/bin`). It talks to the running app:

```bash
ripe panel                  # open or close the panel
ripe toggle                 # start or pause
ripe skip
ripe reset
ripe phase break            # focus | break
ripe minutes focus 50       # the saved length
ripe extend 5               # this session only; -5 shortens
ripe mix "Rainy café"       # load a saved mix
ripe option keepAwake on    # any option, on or off
ripe sounds                 # play or stop the mix
ripe sound rain             # add or remove a sound
ripe volume 40
ripe timesup focus          # show the time's-up screen
ripe dismiss
ripe status                 # JSON
ripe quit
```

The same commands work as links, which Shortcuts, Raycast, Alfred, or a
hotkey app can open: `open -g "ripe://toggle"`, `ripe://extend/5`,
`ripe://mix/Rainy%20café`.

## Files

| Path | Holds |
| --- | --- |
| `~/Library/Application Support/Ripe/settings.json` | Lengths, options, your mix, and saved mixes (the plugin's format) |
| `~/Library/Application Support/Ripe/state.json` | The running timer, so it survives a restart |

## Remove

Quit Ripe (⌘Q in the panel, or **Quit Ripe** in its menu), turn off
**Open Ripe at login** first if you had it on, then:

```bash
rm -rf /Applications/Ripe.app ~/Library/Application\ Support/Ripe
rm -f /usr/local/bin/ripe
```

## How it differs from the Omarchy plugin

- **Theme.** Follows the system's light or dark appearance, with Ripe's own
  tomato red as the accent, instead of an Omarchy theme.
- **Language.** Follows the order of languages in System Settings.
- **Sound icons.** SF Symbols stand in for Blanket's icons.
- **Sounds.** Bundled at build time, since Blanket does not run on macOS.
  They are decoded with [stb_vorbis](https://github.com/nothings/stb)
  (public domain), because macOS cannot play Ogg Vorbis itself.
- **Do Not Disturb.** Goes through the two shortcuts above.

## Developing

```bash
make test     # the plugin's tests, then the Swift tests
make run      # build and open
```

`Sources/RipeCore` holds the timer's rules and the catalog reader, with no
AppKit, so `swift test` covers them; keep it in step with `Model.js`.
`Sources/Ripe` is the app: `RipeStore` (the timer, sounds, and session),
`SoundEngine`, `AppController` (menu bar, panel, keys, commands),
`PanelView`, and `TimesUp`. Text that has to differ on a Mac lives in
`macos/i18n/` and wins over `i18n/` in every language;
`tests/macos-strings.test.js` checks both.

## Credits

**About Ripe** (in the right-click menu) lists every recording with its
recordist, source, and licence.

The sounds are Blanket's, by [Rafael Mardojai CM](https://rafaelmardojai.com)
and its contributors, recorded by the people listed in the main README and in
`Ripe.app/Contents/Resources/Sounds/SOUNDS_LICENSING.md`. stb_vorbis is by
Sean Barrett (public domain / MIT). Ripe's own code is MIT licensed.
