# ClickTracker

A macOS menu bar app that shows every key you press on a floating overlay, and
keeps a running tally of how often each key was pressed.

- **Floating overlay** - an always-on-top panel that shows keys as you press
  them, over any app and any full-screen space. The panel itself is invisible:
  only the keys float on the desktop, each carrying its own shadow so it stays
  legible on any background. Move the pointer over it and its translucent frame,
  border and resize grip fade in. It starts docked to the right edge of the
  screen; drag its body to move it and its bottom-right corner to resize it, and
  it comes back the same size and place next launch.
  Keys flow into whatever shape you give it - a narrow panel becomes a single
  column, a wide one a single row - filling from the bottom so the key you just
  pressed is always the one you can see. When the panel runs out of room the
  oldest rows drop out whole, so a key is either fully readable or not shown at
  all. Repeated presses collapse into one chip (`L ×3`), and shortcuts show as
  one chip (`⇧⌘S`).
- **Typing effects** - the panel answers back. Keys land with an overshoot and a
  flash and the stack gives under them; typing fast builds a glow in the theme
  colour that goes out when you stop; keys breaking up on their way out dissolve
  into the fade at the top; a delete pulls a ring of specks into itself; and a
  mouse click opens a portal - a ring of orange sparks that turns as it widens.
  Three settings under *Typing Effects*: off, subtle, or full.
- **Vim commands** - in an editor a command is a sequence, not a chord, and no
  menu knows anything about it. So the keys of the apps you name are read as
  Vim instead: `ciw` shows as `change inner word`, `3dd` as `delete 3 lines`,
  `⌃wv` as `split window vertically`. Nothing is said until a command is
  actually complete - `d` is a verb waiting for an object, not a command - and
  a key it does not recognise is left unnamed rather than guessed at, because
  your own mappings are not knowable from outside.
- **Clicks on screen** - the overlay can say *that* you clicked, but not where,
  and for an audience that cannot see your hands, where is most of the answer.
  So a ring opens on the desktop itself at the pointer, widening and turning as
  it goes out. The right button opens a wider, slower one, and a click holding
  modifiers is labelled with them - a ⇧-click and a click leave the same mark on
  screen and mean entirely different things. The layer covering each display is
  click-through, and is only on screen while a ring is actually in flight.
- **Named shortcuts** - a chord tells an audience which keys moved; the name
  tells them what you did. So `⇧⌘S` is labelled `Save As…`, read out of the
  menus of whatever app you pressed it in. The chip lands as the chord and the
  name arrives a beat later, because reading another app's menus is far slower
  than showing a key press should be. A shortcut the app does not bind stays as
  the chord it already was.
- **Key statistics** - a ranked breakdown of every key pressed this session,
  with a running total and CSV export.
- **Replay** - a virtual keyboard showing where the presses landed. Every key
  carries a heat tint from its session total, and playing the session back
  lights each key as the playhead reaches it. Idle stretches are capped at a
  second, so a coffee break replays as a short pause rather than a dead minute.
  Scrub, restart, or run it at 0.5× to 4×. Six colours to pick from - blue,
  teal, green, amber, magenta, graphite - chosen from the swatches in the
  window and remembered across launches.

No dock icon, no runtime dependencies, no data leaves the machine - counts live
in memory and are gone when the app quits.

## Passwords

Anything typed into a password field shows as `x` and is recorded as `x`. Three
things trigger it:

- **Secure input.** Every process entering a password switches this on
  system-wide - `NSSecureTextField` does it for free, and so do the login
  window, Keychain and password managers. The flag is read fresh for every key
  rather than cached, because a password field can take focus between two
  keystrokes.
- **A terminal prompt.** A `sudo` password is typed into a plain window and
  switches nothing on, so the terminals are asked directly. A program collecting
  a password puts one into canonical mode with echo off - the kernel gathers the
  line, and nothing is drawn back - and no shell prompt or full-screen program
  does that, because they all read a key at a time. `sudo`, `su`, `ssh`,
  `passwd`, `git`, anything built on `getpass(3)`, and `read -s` in bash and zsh
  all land in it. Fish's `read -s` does not, nor does a password typed over ssh
  into a machine whose line discipline is on the other end.
- **The never-track list.** Apps you name under *Never Track* in the menu, for
  everything the first two cannot see.

The terminals are only read when the app you are typing at has a shell running
somewhere inside it, so a prompt left waiting behind a browser costs that
browser nothing. Once it does, every terminal on the machine counts rather than
only the ones started in that window: a multiplexer's panes hang off a server
process that is nobody's child, and nothing outside can tie a pane back to the
window drawing it. That withholds a little more than strictly necessary, which
is the direction worth being wrong in.

Withholding happens at capture, before a keystroke exists, so a password is
absent from the tally, the replay and the CSV export as well as from the
overlay. Modifiers are dropped rather than masked while withholding, since a run
of `⇧` chips would map out where the capitals fall. Mouse clicks keep being
counted: where you clicked is not what you typed.

The count is kept - eight characters read as `x ×8` - so the totals stay honest.
That does put the length of what you typed on your screen.

The effects are held to the same line. A withheld key reaches the overlay as a
plain `x` with its key code and its modifiers already stripped, so it animates
exactly the way a typed `x` does - nothing about the animation can tell them
apart. That is why the effects are chosen from the overlay label rather than
from the key: an implosion reserved for delete would say where the corrections
in a password fell just as plainly as the keys would. The one effect that is
keyed to something specific is the portal, and it is keyed to a mouse click,
which is never withheld in the first place.

## Build and install

```sh
make install      # build, bundle and copy to /Applications
open /Applications/ClickTracker.app
```

Or run it straight out of the working tree:

```sh
make run          # build, bundle to dist/, launch
make help         # every target and variable
```

Requires macOS 14 or later and the Swift toolchain that ships with Xcode or the
Command Line Tools.

## Accessibility permission

macOS only lets trusted apps observe keystrokes. On first launch the app asks
for it and shows a window explaining what to do - enable **ClickTracker** under
*System Settings › Privacy & Security › Accessibility*. Tracking starts the
moment you flip the switch; no relaunch needed, and revoking it is noticed just
as quickly.

Without the permission the app is filtered rather than silenced: mouse clicks
and modifier keys still arrive, only the letters are withheld. So it says so
rather than leaving you to guess - the menu bar icon carries a warning badge,
the menu reads *Keyboard access off - only clicks tracked*, and the overlay
shows the same thing and stops hiding itself. Click the overlay's warning to
open the settings pane.

Because the app is signed ad-hoc, its signature changes on every rebuild and
macOS may stop trusting the previous grant. If tracking goes quiet after a
rebuild:

```sh
make reset-permission   # forget the old grant
make settings           # open the settings pane and re-enable it
```

## Menu

| Item | What it does |
| --- | --- |
| Key Statistics… | Opens the per-key breakdown |
| Replay… | Opens the virtual keyboard and plays the session back through it |
| Show Overlay | Toggles the floating panel |
| Click Through Overlay | Lets clicks pass through to the app underneath. The panel can then no longer be dragged, resized, or revealed by hovering - it stops receiving mouse events entirely |
| Hide Overlay When Idle | Removes the panel entirely between keystrokes instead of leaving it sitting there empty |
| Typing Effects | How much the panel reacts to being typed at: `Off`, `Subtle` or `Full`. `Full` adds sparks as each key lands |
| Name Shortcuts | Labels a shortcut chip with what it does, read from the frontmost app's menus. Withheld input is never named: a masked press carries no chord to look up |
| Vim Keys | Apps whose keys are read as Vim commands instead of being looked up in a menu. A list rather than a detector: Neovim under tmux or over ssh cannot be found from outside, and the same bindings turn up in VS Code, Zed and IntelliJ |
| Show Clicks on Screen | Opens a ring on the desktop where each click lands. Independent of *Typing Effects* and of the panel: it is the only place the app says where you clicked, so it is worth having with the panel switched off |
| Never Track | Apps whose typing is never recorded, shown as `x` instead |
| Reset Counts | Starts a new session |
| Launch at Login | Registers the app with the login item service |

## What counts as a press

- One physical press is one count. Holding a key down to auto-repeat does not
  inflate the tally.
- Left and right mouse clicks are counted alongside the keys, and are drawn as
  an actual mouse below the replay keyboard, its two buttons taking heat and
  flashing the same way keys do. On the overlay they show as `🌀` and `🔮`
  rather than as words, since a word among `⌘`, `⇧` and `⏎` reads as something
  having gone wrong; the statistics window and the CSV still spell out
  `Left Click` and `Right Click`. A ⌘-click reads as one action (`⌘🌀`), the
  same way a keyboard shortcut does.
- Modifiers are counted as their own keys, and the left and right keys of a pair
  are tracked separately (`Left Shift` vs `Right Shift`).
- `⌘S` counts as two presses - one for `Left Command`, one for `S` - because
  that is what your fingers did.
- Caps lock counts once per toggle.

## Layout

```
Sources/ClickTracker/
  main.swift              process entry point
  AppDelegate.swift       wiring, Accessibility permission lifecycle
  Input/                  global event monitors, and reading other apps' menus
    KeyMonitor            system-wide keyboard and mouse observation
    KeyLayout             what a key types unmodified, from the live layout
    PasswordPrompt        terminals collecting a line they are not showing
    ProcessTable          every process and the terminal it reads from
    MenuBarScanner        another app's menus, off the main thread and to a clock
    ShortcutIndex         chord to action name, and the walk that builds it
    ShortcutResolver      caches per app, names a chip once the scan returns
    VimNamer              one reader per app, and which apps are read as Vim
  Model/                  key naming, session tallies, preferences
    TrustState            polls the Accessibility grant, both ways
    MaskPolicy            secure input, terminal prompts, never-track list
    BlockableApps         the choices offered in the never-track menu
    Chord                 a press and a menu's key equivalent, in one form
    ClickEvent            a click, with the one thing a keystroke has no room for
    EffectIntensity       off, subtle or full, as one number
    StrokeAccent          how hard a key lands, read off the overlay label
    TypingRhythm          the combo meter, decaying against the clock
    VimReader             Vim's modes and grammar, as a state machine
    VimVocabulary         what each Vim key is called
  UI/                     overlay panel, statistics window, menu bar
    OverlayController     the translucent panel: placement, resize, idle timing
    OverlayView           chip flow layout that fills any panel shape
    ResizeGripView        corner grab handle, in absolute screen coordinates
    ChipFlow              overlay row packing, and which rows fit
    ClickRippleController one click-through window per display, shown on demand
    ClickRipples          the rings one display has in flight, and the modifiers
    ClickRippleView       full-screen canvas: rings, and the modifier label
    ScreenPlacement       desktop point to canvas point, across displays
    TypingEffects         what the panel does beyond showing the key
    ParticleField         closed-form specks, and the bursts that throw them
    ParticleCanvas        one canvas, one clock, stopped when nothing is aloft
    ParticleDrawing       how a speck is drawn, shared by both canvases
    KeyboardLayout        US ANSI board described by virtual key code
    KeyboardTheme         the six colours the replay board can be drawn in
    VirtualKeyboardView   the drawn keyboard and mouse, heat tint and flashes
    ReplayEngine          compressed playback clock and playhead lookup
    SilentKeyWindow       suppresses the alert beep on unhandled key presses
Tests/ClickTrackerTests   222 tests: replay timing, board geometry, chip
                          packing, settings persistence, trust transitions,
                          key naming, masking decisions, terminal line
                          settings, particle motion, burst shapes, combo
                          heat, ring geometry, and the screen-to-canvas
                          conversion across displays, chord matching, menu
                          indexing, and Vim's grammar
scripts/                  one-time signing certificate setup
Resources/Info.plist      app bundle metadata (LSUIElement, bundle id)
```
