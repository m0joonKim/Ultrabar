<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

# Ultrabar

Control Bose QuietComfort Ultra headphones from the Mac menu bar: modes,
noise cancelling, equalizer and settings, next to your Mac's volume and what's
playing.

[README in Korean](README.ko.md)

<table align="center">
  <tr>
    <td valign="top">
      <img src="docs/menubar.png" width="360" alt=""><br>
      <img src="docs/setting.png" width="360" alt="">
    </td>
    <td valign="top"><img src="docs/full.png" width="320" alt=""></td>
  </tr>
</table>

> Ultrabar is an independent project. It isn't made, endorsed or supported by
> Bose. "Bose" and "QuietComfort" are trademarks of Bose Corporation.

## Features

### In the panel

Click the headphones in the menu bar.

**Header**: the headphones' name, the mode in use and the battery.

**Modes**
- One button per mode: Bose's own Quiet, Aware and Immersion, and the modes
  you made. Click one to switch to it.
- Click the mode in use again to open or close its settings.
- **New** lists the names Bose's app offers (Commute, Workout, Focus, …).
  Pick one and the new mode starts from the settings of the mode in use, is
  switched to, and opens its settings.

**Mode Settings**, for the mode in use
- **Name**, from Bose's list, so Bose's app shows the same name.
- **Noise cancelling**, from 0 (most outside sound) to 10 (most cancelling).
- **Immersive Audio**: off, still or motion.
- **Wind Block**. Turning it on makes the headphones cancel the most.
- **On the headphones' button**: whether the button on the headphones cycles
  to this mode.
- **Delete Mode…**, confirmed in place.
- Bose's own modes show the same controls, dimmed: they can't be changed.

**Equalizer**: bass, mid and treble from −10 to 10, heard and shown as you
drag; the four presets of Bose's app (Bass Boost, Bass Reducer, Treble Boost,
Treble Reducer); and **Reset**.

**Headphone Settings**
- Connect to two devices at once (multipoint)
- Pause when taken off
- Answer calls when put on
- Voice prompts
- Hear yourself on calls: off, low, medium or high
- What the shortcut button does

**Devices**: the devices paired with the headphones, which are connected, and
a button to connect or disconnect each.

**Sound**: the Mac's output volume, and the device it plays on, which a click
on its name changes, as in Control Center.

**Now playing**
- A card for every app with something to play, such as a video in Chrome or
  Safari, or music in Spotify, with its artwork and its own play, pause, next
  and previous.
- Cards keep their places as apps play and pause. A card goes away when its
  app quits or, for a browser, when its tab closes.
- The player for the music app chosen in Settings stays in the panel even
  when nothing is playing, and can open the app.

Changes made in Bose's phone app show up while the panel is open: the mode in
use within a second, and the equalizer and settings while their sections are
open. Sections fold when the panel closes.

### In Settings

Open with **Settings…** at the bottom of the panel.

- **Open at login**
- **Battery in menu bar**
  - **Percentage**: the headphones icon and the battery, such as 🎧 80%.
  - **Icon color**: the icon alone, yellow from 49% and red from 20%.
  - **Off**: the icon alone; the battery shows in the panel.
- **Show player for**: Music, Spotify or none.
- **Headphones**: rename them (up to 30 bytes), and see the model and firmware.

### On the command line

`ultractl` does the same from a terminal, for scripts and Shortcuts: see
[Command line](#command-line).

## Supported headphones

| Model | |
|---|---|
| QuietComfort Ultra Headphones | Tested |
| QuietComfort Ultra Headphones (2nd Gen) | Should work, untested |
| QuietComfort Ultra Earbuds, 1st and 2nd Gen | Should work, untested |

If you try one of the untested models, please open an issue saying how it
went.

### Tested on

| | |
|---|---|
| Mac | MacBook Pro 14-inch (M3 Pro, 2023) |
| macOS | 26.4.1 Tahoe |
| Headphones | QuietComfort Ultra Headphones (1st Gen), product `0x4066`, firmware 1.6.7 |
| Phone | iPhone 17 with Bose's app, for changes made on the phone |
| Apps | Chrome, Safari, Spotify |
| Swift | 6.3 (Command Line Tools 26.4) |

The app is built for macOS 14 and later and for Intel Macs, but hasn't been
tried on those yet.

## Install

Requires macOS 14 Sonoma or later, on Apple silicon or Intel.

### Download

1. Download `Ultrabar-<version>.zip` from
   [Releases](../../releases) and move `Ultrabar.app` to Applications.
2. Open it. The app isn't notarized by Apple yet, so macOS blocks it the first
   time and offers to move it to the Trash: click **Done**, then open
   **System Settings › Privacy & Security** and click **Open Anyway**.

   If there's no **Open Anyway**, or macOS says the app is damaged, clear the
   mark macOS puts on downloads, then open it again:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Ultrabar.app
   ```
3. Allow Bluetooth when asked. The headphones must be connected to the Mac.

### Or build it yourself

An app built on your own Mac opens without the warning above. You need the
Command Line Tools (`xcode-select --install`) or Xcode, with Swift 6 or later.

```sh
git clone https://github.com/m0joonKim/Ultrabar.git
cd Ultrabar
UNIVERSAL=0 scripts/build-app.sh
rm -rf /Applications/Ultrabar.app   # an older copy, if any
mv dist/Ultrabar.app /Applications/
open /Applications/Ultrabar.app
```

To update, run `git pull` and the same commands again.

macOS asks once more the first time Ultrabar controls a music app or browser.
Because the app isn't signed with a Developer ID, macOS may ask for Bluetooth
again after an update.

### Controlling videos in browsers

macOS sends play and pause only to the app that played last. To control a
video in Chrome or Safari when another app played after it, Ultrabar asks the
browser through AppleScript, which needs one browser setting:

- **Chrome** (and Edge, Brave, Vivaldi): View › Developer › Allow JavaScript
  from Apple Events
- **Safari**: Settings › Advanced › Show features for web developers, then
  Settings › Developer › Allow JavaScript from Apple Events

Without it, the card shows a **Show** button that brings the browser forward.

### Uninstall

1. Quit Ultrabar from its panel, and move it from Applications to the Trash.
2. If you like, remove its settings, and the command-line tool if you linked it:

   ```sh
   defaults delete io.github.ultrabar.Ultrabar
   sudo rm /usr/local/bin/ultractl
   ```

3. If you turned on **Open at login**, remove Ultrabar from **System Settings ›
   General › Login Items**. You can also remove it from Bluetooth and
   Automation in **Privacy & Security**.

What you changed on the headphones, such as modes and the equalizer, is kept
in the headphones and stays after Ultrabar is gone.

## Command line

`ultractl` is inside the app. To use it from a terminal:

```sh
sudo mkdir -p /usr/local/bin   # missing on a new Apple silicon Mac
sudo ln -s /Applications/Ultrabar.app/Contents/MacOS/ultractl /usr/local/bin/ultractl
ultractl status
ultractl mode next
ultractl eq 2 0 -1
ultractl eq bass-boost
ultractl help
```

The headphones take one control connection at a time, so quit the Ultrabar
app before using `ultractl`.

## Build

With Xcode or the Command Line Tools installed:

```sh
swift build
swift test
scripts/build-app.sh 1.0.0   # dist/Ultrabar.app and a zip
```

With the Command Line Tools alone, `swift test` needs to be told where
Swift Testing is:

```sh
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F -Xswiftc $F -Xlinker -F -Xlinker $F \
  -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```

`scripts/build-app.sh` builds for Apple silicon and Intel (`UNIVERSAL=0` for
this Mac only), signs with `SIGN_IDENTITY` if set, and notarizes with
`NOTARY_PROFILE` if set. `swift scripts/make-icon.swift` redraws the icon.

## How it works

- The headphones speak BMAP, Bose's protocol for its app, over Bluetooth
  RFCOMM. [docs/PROTOCOL.md](docs/PROTOCOL.md) has what this project knows
  about it. Ultrabar only talks to headphones connected to this Mac as an
  audio device, so it never pulls them away from your phone.
- Since macOS 15.4, only Apple's own programs may read what other apps are
  playing. Ultrabar reads it through the system `perl`, which loads a small
  library from the app (`Adapter/MediaRemoteAdapter.m`), the approach
  [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) found.
  This may stop working in a later macOS.

| Folder | |
|---|---|
| `Sources/BMAP` | The protocol: packets and typed values, no Bluetooth |
| `Sources/HeadphoneKit` | Finding the headphones and talking to them |
| `Sources/MacAudio` | Output devices and volume, through CoreAudio |
| `Sources/Ultrabar` | The menu bar app |
| `Sources/ultractl` | The command-line tool |
| `Adapter` | The Now Playing library loaded by `perl` |

## FAQ

**How often does it talk to the headphones?**
With the panel closed, once a minute: battery, the mode in use and the list of
modes, plus whatever the headphones report on their own. With the panel open,
the mode in use every second and the list of modes every three; while a section
is expanded, the equalizer every half second, the settings every second and the
paired devices every two. Folding the section stops its reads. The headphones
don't announce what Bose's phone app changes, so reading is the only way to
keep the panel in step. Each read is a few bytes on the Bluetooth link that's
open for audio anyway; its effect on the headphones' battery hasn't been
measured.

**How much of the Mac does it use?**
On an M3 Pro with macOS 26, with the panel closed: about 0.04 s of CPU a
minute, and 67 MB of memory, plus 4 MB for the `perl` helper below.

**What does it collect, and which permissions does it need?**
Nothing leaves your Mac: the app has no network code, no analytics and no
account. It asks for Bluetooth, to talk to the headphones, and for Automation
only if you use the music app or browser controls. It doesn't need
Accessibility or Screen Recording. It keeps its settings, your equalizer
presets and the last headphones' address (to find them again faster) on this
Mac.

**Why is `perl` running?**
Since macOS 15.4, only Apple's own programs can read what's playing. Ultrabar
runs the system's `/usr/bin/perl`, which loads a small library from the app
(`Adapter/MediaRemoteAdapter.m`). It runs only while Ultrabar does.

**Can I use it alongside Bose's app?**
Yes: what you change on the phone shows in the panel within about a second.
`ultractl` can't run while the app does, though, since the headphones take one
control connection at a time.

**Is it safe for the headphones?**
It sends the same commands Bose's app does ([docs/PROTOCOL.md](docs/PROTOCOL.md))
and never touches the firmware. The protocol was worked out from the outside,
so a firmware update could change how something works.

## Feedback

Found a bug, have a question or an idea, or tried it with other headphones?
Please open an [issue](https://github.com/m0joonKim/Ultrabar/issues).

## Made with Claude Code

Ultrabar was written with [Claude Code](https://claude.com/claude-code),
using Anthropic's Claude Opus 5.5 model, and tested on real headphones.

## Credits

Ultrabar builds on the protocol work of
[bosectl](https://github.com/aaronsb/bosectl),
[based-connect](https://github.com/Denton-L/based-connect) and
[sound-connect](https://github.com/aecca/sound-connect), and on
[mediaremote-adapter](https://github.com/ungive/mediaremote-adapter).
See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## License

[MIT](LICENSE). Use at your own risk: changing settings through an
unofficial protocol could, in principle, leave the headphones in a state
that needs a reset.
