<p align="center">
  <img src="docs/icon.png" width="128" alt="NotchPanel icon: a white speaker on a black rounded square">
</p>

<h1 align="center">NotchPanel</h1>

<p align="center">
  Per-app volume for macOS. A speaker in the notch, and a slider for every app that is playing.
</p>

<p align="center">
  <a href="https://github.com/NotchPanel/NotchPanel/releases/latest"><img alt="macOS 14.4 or later" src="https://img.shields.io/badge/macOS-14.4+-000000?style=for-the-badge&logo=apple&logoColor=white"></a>
  <img alt="Swift" src="https://img.shields.io/badge/Swift-6-F05138?style=for-the-badge&logo=swift&logoColor=white">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple_silicon-arm64-555555?style=for-the-badge&logo=apple&logoColor=white">
  <a href="https://github.com/NotchPanel/NotchPanel/pkgs/npm/notchpanel"><img alt="npm package" src="https://img.shields.io/badge/npm-@tufaylahmed%2Fnotchpanel-CB3837?style=for-the-badge&logo=npm&logoColor=white"></a>
  <a href="https://github.com/TufaylAhmed/homebrew-notchpanel"><img alt="Homebrew cask" src="https://img.shields.io/badge/homebrew-cask-FBB040?style=for-the-badge&logo=homebrew&logoColor=black"></a>
</p>

<table align="center">
  <tr>
    <td align="center" width="88">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/icons/apple-dark.svg">
        <img src="docs/icons/apple.svg" width="44" alt="Apple">
      </picture>
      <br><sub>macOS</sub>
    </td>
    <td align="center" width="88">
      <img src="docs/icons/swift.svg" width="44" alt="Swift"><br><sub>Swift</sub>
    </td>
    <td align="center" width="88">
      <img src="docs/icons/xcode.svg" width="44" alt="Xcode"><br><sub>Xcode</sub>
    </td>
    <td align="center" width="88">
      <img src="docs/icons/speaker.svg" width="44" alt="Core Audio"><br><sub>Core Audio</sub>
    </td>
    <td align="center" width="88">
      <img src="docs/icons/notch.svg" width="44" alt="Notch"><br><sub>Notch</sub>
    </td>
    <td align="center" width="88">
      <img src="docs/icons/waveform.svg" width="44" alt="Per-app volume"><br><sub>Per-app</sub>
    </td>
    <td align="center" width="88">
      <img src="docs/icons/npm.svg" width="44" alt="npm"><br><sub>npm</sub>
    </td>
    <td align="center" width="88">
      <img src="docs/icons/homebrew.svg" width="44" alt="Homebrew"><br><sub>Homebrew</sub>
    </td>
    <td align="center" width="88">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/icons/github-dark.svg">
        <img src="docs/icons/github.svg" width="44" alt="GitHub">
      </picture>
      <br><sub>GitHub</sub>
    </td>
  </tr>
</table>

macOS has a single output volume. It does not let you turn Chrome down and leave Music alone. NotchPanel adds that mixer without a driver or a kernel extension.

Leave an app at 100% and it plays as usual. Turn it down or mute it, and NotchPanel takes that app’s audio, applies the level, and plays it back. Quit NotchPanel, or let it crash, and every app is heard at full volume again. The Mac’s own volume stays the master.

Requires macOS 14.4 or later. The published build is for Apple silicon.

## <img src="docs/icons/apple-mark.svg" width="26" valign="middle" alt=""> Install

Download [NotchPanel 1.2.0](https://github.com/NotchPanel/NotchPanel/releases/latest), unzip it, and move `NotchPanel.app` into the Applications folder.

Or install it with Homebrew. The first time, Homebrew asks you to trust the tap.

```sh
brew install --cask tufaylahmed/notchpanel/notchpanel
```

Or install it from npm, then run it.

```sh
npm install -g @tufaylahmed/notchpanel
notchpanel
```

The same installer is on GitHub Packages. That registry needs a GitHub token with `read:packages`. The zip, Homebrew, and the public npm package do not.

```sh
npm install -g @tufaylahmed/notchpanel --registry https://npm.pkg.github.com
```

## <img src="docs/icons/speaker.svg" width="26" valign="middle" alt=""> Using it

The speaker hangs from the notch, tucked under the camera so only the icon shows. On a display without a notch it sits in the menu bar instead.

- Click the speaker to open the mixer. Click outside, or press Escape, to close it.
- The top slider is the Mac’s output volume.
- Each row is one app. Drag to lower it, or click the speaker on that row to mute it.
- Double-click an app’s percentage to put it back to 100%.
- Right-click the notch speaker for Open at Login and Quit.

The first time you move an app’s slider, macOS asks for **System Audio Recording**. Allow NotchPanel. Nothing is recorded or sent anywhere. The audio stays on this Mac and is only used to set that app’s level.

If the prompt does not appear, open **System Settings → Privacy & Security → Screen & System Audio Recording** and turn NotchPanel on under **System Audio Recording Only**.

This build is signed ad hoc. Each rebuild looks like a new app to macOS until it is signed with a Developer ID certificate, so the permission prompt comes back after a rebuild.

## <img src="docs/icons/swift.svg" width="26" valign="middle" alt=""> Architecture

NotchPanel is one Swift package and one menu-bar agent (`LSUIElement`). There is no helper process and no audio plugin. `AppDelegate` starts `AppController`, which owns the windows, and `MixerEngine`, which owns the app list and the taps.

```mermaid
flowchart TB
  subgraph ui [Interface]
    ear[Notch speaker]
    mixer[Glass mixer]
    status[Menu bar item]
  end

  engine[MixerEngine]
  catalog[ProcessCatalog]
  tap[AppTap]
  speakers[Mac speakers]

  ear --> engine
  mixer --> engine
  status --> engine
  engine --> catalog
  engine --> tap
  catalog --> core[Core Audio process list]
  tap --> speakers
```

### How a slider changes one app

macOS will not set another app’s volume. The public process-tap API (macOS 14.2, used here from 14.4) can listen to one process. NotchPanel uses that as a gain stage.

1. `ProcessCatalog` asks Core Audio for every process object (`kAudioHardwarePropertyProcessObjectList`) and groups them into the app you opened.
2. While an app stays at 100% and unmuted, NotchPanel does not touch it.
3. When you lower it or mute it, `AppTap` creates a private `CATapDescription` for that app’s process IDs, with `muteBehavior` set to `mutedWhenTapped`. The system stops playing that app on the speakers while the tap is being read.
4. The tap is attached to a private aggregate device whose main device is the current output. Drift compensation stays on. An IO callback copies the tap’s 32-bit float samples to the output and ramps the gain toward the slider so the level does not click.
5. At 100% again, the tap and the aggregate are destroyed. The app plays normally. If NotchPanel quits mid-tap, Core Audio tears the tap down with it, so the app is not left silent.

The callback does not allocate, lock, or log. Sliders ignore the value SwiftUI writes when a row appears. A level is applied only while the mouse button is down, or from the mute button.

Saved levels live in UserDefaults under the bundle id `app.notchpanel.NotchPanel`, keyed by the app’s bundle identifier. A row at 100% and unmuted is deleted from that store.

### Finding the app that is playing

One app is often several processes. Chrome helpers, Safari’s WebKit GPU process, and similar tools should not each get a slider.

- A process whose executable lives inside an `.app` is grouped under the outermost app bundle.
- WebKit and GPU helpers are often reparented to `launchd` and live under `/System`. For those, NotchPanel calls `responsibility_get_pid_responsible_for_pid` and adopts the result only when that process is a regular app. Safari stays Safari, not `com.apple.WebKit.GPU`.
- A standalone tool, such as a command-line player, stays its own row.
- `coreaudiod` and NotchPanel itself are never listed.

The catalog refreshes about once a second. A row lingers briefly after audio stops so the slider does not vanish between tracks.

### The notch and the mixer

Two borderless panels sit above the menu bar, on every Space.

| Piece | Role |
| --- | --- |
| `NotchEarChrome` | Draws the black bar that continues the notch to the right. The top-right corner bulges outward into the bezel. The bottom-right corner is a small inward round. The left edge stays square, under the camera. |
| `NotchEarView` | The speaker button. Dim until you hover or open the mixer. |
| `IslandView` | The open mixer. Liquid Glass (`glassEffect`) on macOS 26, with a system slider, one row per app, and a footer for login and quit. |
| `NotchLocator` | Reads the display’s auxiliary areas. No notch means a normal status item. |

The glass panel’s right edge lines up with the straight part of the bar, not the small flare at the top. Escape, a click outside, or the speaker again closes it.

### <img src="docs/icons/waveform.svg" width="22" valign="middle" alt=""> Icons

The app icon is a white speaker on a black rounded square. `Scripts/make-icon.swift` draws it, and `Scripts/build-app.sh` turns that drawing into `AppIcon.icns`.

<p align="center">
  <img src="docs/icon.png" width="96" alt="NotchPanel app icon">
</p>

The notch and the rows use SF Symbols, in white and monochrome:

| Symbol | Where |
| --- | --- |
| `speaker.wave.2.fill` | Notch, when nothing is ducked. Also the Mac volume button and an app row at full volume. |
| `speaker.wave.1.fill` | Notch, when at least one app is lowered or muted. |
| `speaker.slash.fill` | Notch when the Mac is muted. Also a muted app row. |
| `waveform` | Empty mixer, and a row whose app has no icon on disk. |

Each playing app shows its own icon, read from the app bundle. The notch speaker is drawn small and quiet (about half opacity) so it reads as part of the hardware, and brightens on hover.

## Project layout

```
Sources/NotchPanel/
  AppDelegate.swift          menu-bar agent, Quit menu
  LaunchAtLogin.swift        SMAppService
  LicenseCenter.swift        Polar key check; this copy is unlocked
  Audio/AudioObjects.swift   Core Audio property reads and the output device
  Audio/ProcessCatalog.swift process list and app grouping
  Audio/AppTap.swift         one tap and one private aggregate per ducked app
  Audio/MixerEngine.swift    app list, saved levels, system volume
  UI/AppController.swift     notch placement, panels, click-outside
  UI/IslandView.swift        glass mixer and the notch speaker
Scripts/build-app.sh         release build, icon, ad-hoc signature
Scripts/make-icon.swift      the speaker icon
bin/notchpanel.js              npm installer for the GitHub release
```

## <img src="docs/icons/xcode.svg" width="26" valign="middle" alt=""> Build

Xcode command line tools are enough. `xcodebuild` is not required.

```sh
./Scripts/build-app.sh
open dist/NotchPanel.app
```

The script builds the release binary, quits a running NotchPanel so the binary can be replaced, writes `dist/NotchPanel.app`, and signs it ad hoc.

`swift run` works for a quick check. Pass `--dump-audio` to print the catalog instead of opening the mixer.

## Privacy

The only purpose string is `NSAudioCaptureUsageDescription`. NotchPanel reads process audio in order to change its level. It does not write a file or send the audio anywhere. After a Polar organization id is set, entering a license key sends that key and the Mac’s name to Polar. Until that id is set, the app does not contact the store.

## Selling it

The app is an ordinary bundle, so it can be sold as a download.

1. Join the Apple Developer Program and create a **Developer ID Application** certificate.
2. Sign `dist/NotchPanel.app` with that certificate and notarize it with `notarytool`.
3. Ship a disk image or zip. Sell it on [Polar](https://polar.sh). Lemon Squeezy closed new signups on 16 November 2026 and stops payment processing on 31 March 2027, so a new store cannot be opened there. Polar takes the payment, issues the license key, and shows both on its dashboard. Paddle Billing can take a payment, but it does not issue license keys, so the app cannot check a Paddle purchase by itself.
4. The CausQ Polar organization already has a NotchPanel product at $9 once, with a license-key benefit limited to 3 Macs. Polar emails the key when the payment succeeds. The site runs an End of year sale (50% off the $18 compare-at) with a countdown from `site/checkout.json`; there is no coupon code. `LicenseCenter` has that organization id and benefit id. The checkout link is in `site/checkout.json`. Polar will not open the payment page until the CausQ organization finishes its details and payout account.
5. The first launch starts a 30-day trial on that Mac. Nothing is sent. After 30 days the mixer stops changing an app’s volume until a key for this organization is active. Activating a key sends the key and the Mac’s name to Polar, and the device shows on the benefit’s License Keys tab. The buyer gets the key from Polar’s customer portal after paying. While `organizationID` is empty, a key cannot be checked.

A direct sale is the usual path for an audio utility. The Mac App Store can work too: the tap API is public, and the only privacy string is the one above. Review is stricter and updates are slower.

Put the sold copy in `/Applications` if Open at Login should stick. macOS ties that setting to the app’s location.

## <img src="docs/icons/github-mark.svg" width="26" valign="middle" alt=""> License

NotchPanel is proprietary software, copyright © 2026 Tufail Ahmed Sheikh. The terms are in [LICENSE](LICENSE).

You may install and use the official builds. You may read the source. You may not redistribute the app or the source, and you may not ship a modified copy. The npm package and the Homebrew cask are installers for an official build. They are not an open-source grant.

`LicenseCenter` in the app is a separate switch for a paid key, if one is sold later. It is not this copyright license.
