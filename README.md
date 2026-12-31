# XM6 Control

**A native macOS app for the Sony WH-1000XM6.** Control noise cancelling, ambient sound, equalizer, listening modes, and multipoint directly from your Mac. No Sony app required, no Electron, no cloud: just Swift, SwiftUI, and a direct Bluetooth connection to your headphones.

> Sony ships its Sound Connect companion app for iOS and Android, but not for macOS. This project fills that gap with a first-class Mac experience: a Liquid Glass interface, a menu bar panel, and a floating desktop widget, all speaking Sony's native headphone protocol over Bluetooth RFCOMM.

<p align="center">
  <img src="docs/screenshot.png" alt="XM6 Control showing the volume slider, ambient sound control, listening mode and equalizer" width="450">
</p>

---

## Features

| Feature | Status |
|---|---|
| Noise Cancelling / Ambient Sound / Off | ✅ with ambient level slider (0–20) and Focus on Voice |
| Listening Mode (Standard / Background Music / Cinema) | ✅ including BGM room size (My Room / Living Room / Cafe) |
| Equalizer presets (Off, Heavy, Clear, Hard, Soft, Custom) | ✅ XM6-native preset codes |
| Custom equalizer | ✅ ten band faders, written live as you drag |
| Equalizer profiles | ✅ save as many named curves as you like and switch between them, from the window or the menu bar |
| Volume | ✅ the headphones' own volume, whichever device is playing |
| Battery level + charging status | ✅ live updates |
| Equalizer curve | ✅ shows what each preset actually does |
| Reconnects by itself | ✅ when the headphones come back; steps aside if Sony's phone app takes over the controls |
| Mode on connect | ✅ optional: a fixed noise control mode, or the last one used |
| Multipoint device list with names | ✅ shows all connected devices |
| Playback source switching ("Play here") | ✅ one click |
| Speak-to-Chat (sensitivity + resume timing) | ✅ |
| Wearing detection (pause when taken off) | ✅ |
| Automatic power off | ✅ |
| Touch gestures on the Mac | ✅ optional: choose what a double tap and swiping forward or back do |
| Press and hold | ✅ Siri, Google Assistant, an action on the Mac, or nothing |
| Menu bar quick controls | ✅ full control without opening the app |
| Floating desktop widget | ✅ draggable, all-Spaces, remembers position |
| Menu-bar-only mode | ✅ optional, hides the Dock icon; on by choice, not by default |
| Open at login | ✅ one switch in Settings |
| Light and dark appearance | ✅ every surface tone resolves per system appearance |
| Adaptive layout | ✅ two columns in a wide window, one in a narrow one |

The app is **event-driven**: 0% CPU at idle, no polling, negligible battery impact. Nothing animates continuously; motion is limited to feedback on your own input and to state changes.

## Requirements

- macOS 13+ (Liquid Glass styling on macOS 26+, graceful fallback below)
- An Apple silicon or Intel Mac. The v1.0 download runs on Apple silicon only
- A Sony WH-1000XM6 paired in **System Settings → Bluetooth**

## Install

Download the DMG from [Releases](https://github.com/ruimartins23/xm6-control/releases/latest), open it, and drag **XM6 Control** onto the **Applications** shortcut. The first time you open it, macOS asks you to confirm: see [below](#the-first-open-is-blocked).

Or build the same installer yourself. This needs the Xcode Command Line Tools (`xcode-select --install`), not full Xcode:

```sh
git clone https://github.com/ruimartins23/xm6-control.git
cd xm6-control
./Scripts/make_dmg.sh
```

That produces a DMG in `dist/`. To have it start with your Mac, turn on **Open at login** in Settings (⌘,).

On first launch macOS asks for Bluetooth permission. Click **Allow**. Make sure the headphones are powered on and connected as an audio device before hitting **Try Again** if the first connection races.

### The first open is blocked

The app is signed, but not with an Apple Developer ID or notarized by Apple, so the first open of a downloaded copy is blocked with a warning that Apple can't check it. To allow it once:

- **macOS 15 and later:** try to open the app, then go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
- **macOS 13 and 14:** Control-click the app in Applications, choose **Open**, then **Open** again.

You only need to do this the first time. Building it yourself with the steps above avoids the warning entirely, since macOS only checks apps that were downloaded.

## Build & Run (development)

```sh
./Scripts/build_app.sh
open ".build/XM6 Control.app"
```

The script builds with SwiftPM, packages a double-clickable `.app`, generates the app icon, and signs the bundle. `make_dmg.sh` runs it for you, then packages a clean, strictly verified copy of the result.

Run the tests with `swift test`. They cover the protocol and the connection logic against simulated headphones, so they need no hardware.

### Window or menu bar

By default XM6 Control behaves like a normal Mac app: a Dock icon, and a window when you open it. The menu bar panel is always there too, so quick changes never need the window.

If you would rather it stay out of the way entirely, turn on **Show only in the menu bar** in Settings (⌘,). That drops the Dock icon and the app-switcher entry, and the menu bar panel becomes the whole interface. The same option lives in that panel, so unticking it brings the window and Dock icon back.

### Equalizer profiles

The headphones hold a single custom curve. Profiles live in the app instead, so you can keep as many as you want: applying one writes its curve into that slot. Shape a curve with the faders (or start from any preset), click **Save Current…**, and give it a name. The **…** button on a profile renames it, overwrites it with the current curve, or deletes it. Profiles also appear in the equalizer menu of the menu bar panel.

Three starters are included (Bass Boost, Vocal, Treble Boost). They are broad tilts shaped by band position, since the headphones don't publish each band's centre frequency; delete them if you don't want them, and they stay deleted.

### Touch gestures

The headphones send their own play, pause and skip commands, but some Macs and players ignore them. If tapping the right ear cup does nothing to your music, turn on **Handle gestures on this Mac** under **Touch Gestures**. You can then choose what a double tap, a swipe forward and a swipe back do: play/pause, next or previous track, switch between Noise Canceling and Ambient Sound, or nothing.

Leave it off if the gestures already work, or each one takes effect twice. The app has to be running and connected, and with a second device connected, media gestures only reach the Mac while the Mac is the one playing. **Press and hold** starts Siri unless you change it. To turn that off, pick **Do Nothing**, or any of the actions above if the Mac handles gestures. The headphones store whether holding starts an assistant, so this also applies to your phone.

Swiping up and down changes the volume inside the headphones and can't be reassigned.

### Avoiding permission re-prompts across rebuilds

Ad-hoc-signed apps get a new identity every build, so macOS re-asks for Bluetooth each rebuild. To fix this permanently, create a self-signed signing certificate once:

1. **Keychain Access → Certificate Assistant → Create a Certificate…**
2. Name: `XM6Dev` · Identity Type: *Self-Signed Root* · Certificate Type: **Code Signing**
3. Rebuild. The script detects `XM6Dev` automatically and uses it from then on.

### Artwork

`Sources/XM6Control/Resources/headphones.png` drives two things: the image at the top of the dashboard, and the app icon. The build script trims it to its opaque bounds and generates `AppIcon.icns` from it, so the Dock icon is the headphones themselves. A checkout without that file falls back to original vector artwork for both.

To use a photo of your own headphones instead, replace that file (a real PNG with a transparent background, not a WebP), or drop one at `~/Library/Application Support/XM6 Control/headphones.png` to change the in-app image without a rebuild.

The menu bar icon is drawn rather than taken from the photo. A menu bar image has to be a template, which keeps only its alpha, and the photo's three-quarter view collapses into a featureless blob at that size.

## Architecture

A library and an app, plus a small command line probe for developers (`XM6Probe`):

```
Sources/
├── SonyHeadphonesKit/          # Protocol + transport library (no UI)
│   ├── Protocol/
│   │   ├── SonyMessage.swift   #   Frame encode/decode, escaping, checksum
│   │   ├── FrameParser.swift   #   Streaming frame reassembly
│   │   ├── Opcodes.swift       #   Command opcode tables (both message tables)
│   │   ├── Commands.swift      #   Payload builders + validating decoders
│   │   └── HeadphonesEvent.swift # Typed events from raw payloads
│   ├── Models/                 #   AmbientSoundState, EqualizerPreset, ...
│   ├── Bluetooth/              #   IOBluetooth RFCOMM channel management
│   ├── HeadphonesController.swift # Session orchestration, ACK/sequence, state
│   └── ProtocolLog.swift       #   Optional hex-dump debug log
└── XM6Control/                 # SwiftUI app
    ├── XM6ControlApp.swift     #   Main window + menu bar extra + desktop widget
    └── Views/                  #   Dashboard cards, compact controls, widget
```

### Protocol notes

The XM6 speaks Sony's proprietary MDR protocol over RFCOMM (service UUID `956C7B26-D49A-4BA8-B03F-B17D393CB6E2`): framed messages with an alternating sequence bit, per-frame ACKs, and two independent opcode tables. The XM6 generation moved several features to new command families relative to older 1000X models: the equalizer answers a different inquired type, wearing detection moved to the SYSTEM family, and multipoint management lives on the second message table. All command layouts used here were verified against a live WH-1000XM6 (firmware 3.x) via the built-in protocol log.

Turn on **Write a protocol debug log** in Settings (⌘,) to capture a hex transcript of every frame at `~/Library/Application Support/XM6 Control/protocol.log`; **Show in Finder** next to it takes you there. That transcript is what makes adding features or supporting new firmware practical.

## Troubleshooting

| Symptom | Fix |
|---|---|
| "Couldn't find a paired WH-1000XM6" | Pair the headphones in System Settings → Bluetooth first |
| Connect fails immediately | Make sure the headphones show as *Connected* (audio) in the Bluetooth menu, then Try Again |
| Stuck on "Connecting…", or "macOS reported no Bluetooth services" | Disconnect and reconnect the headphones. See [below](#stuck-on-connecting-disconnect-and-reconnect) |
| Bluetooth permission prompt after rebuild | Expected with ad-hoc signing. See the `XM6Dev` certificate setup above |
| A card shows "state not reported" | That query wasn't answered; controls still work. Enable debug logging and open an issue with the log |
| No noise control mode is selected after connecting | The headphones give the same answer for Noise Canceling and Off when asked. Pick a mode, or set **Mode on connect** in Settings (⌘,) |
| "Another device may have taken over the controls" | The headphones accept one controlling app at a time, and Sony's phone app took over. Click **Connect** to take the controls back |
| Menu bar icon missing | The app may not be running. Launch it again |
| No Dock icon and no window | "Show only in the menu bar" is enabled. Uncheck it from the menu bar panel to get the window and Dock icon back |
| The app quits when you close its window | XM6 Control keeps running in the menu bar when its window closes. If it quits instead, a utility with an "auto quit" feature (one that closes apps when their last window closes) is quitting it. Exclude XM6 Control in that utility |

### Stuck on "Connecting…": disconnect and reconnect

Occasionally the headphones connect to macOS for **audio only**, without the rest of the Bluetooth profiles. Music plays normally, so everything looks fine, but the Sony control service isn't published, and there is nothing for the app to talk to.

You can confirm it:

```sh
system_profiler SPBluetoothDataType | grep -A6 "WH-1000XM6"
```

Look at the `Services:` line. A healthy link looks like this:

```
Services: 0x800039 < HFP AVRCP A2DP HID ACL >
```

A degraded one shows only `< A2DP ACL >`. In that state macOS reports **no service records at all** for the headphones, service discovery returns nothing, and no RFCOMM channel can be opened.

**The fix is to disconnect the headphones and reconnect them** from the Bluetooth menu, which makes macOS renegotiate the full set of profiles. If the `Services:` line still comes back short, remove the device in System Settings → Bluetooth and pair it again to force fresh service discovery.

This is a quirk of how the link is negotiated, not something the app can repair from its side: the profiles are already missing by the time it connects. What the app does do is stop waiting: it gives up after about 8 seconds, retries once, and then tells you what happened instead of spinning indefinitely.

## Acknowledgements

This project stands on the shoulders of the open-source Sony reverse-engineering community:

- [Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge), the most battle-tested implementation of the Sony MDR protocol
- [SonyHeadphonesClient](https://github.com/Plutoberth/SonyHeadphonesClient) and the [mos9527 fork](https://github.com/mos9527/SonyHeadphonesClient), whose XM6 support documented the new-generation command families

## Disclaimer

This is an independent open-source project. It is not affiliated with, endorsed by, or supported by Sony. "Sony", "WH-1000XM6", and "Sound Connect" are trademarks of Sony Group Corporation. Use at your own risk.

## License

[MIT](LICENSE)
