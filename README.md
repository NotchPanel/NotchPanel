# MacSound

MacSound is a native macOS menu that lists every app currently playing audio and gives each one its own volume slider and mute button. The Mac’s own volume stays the master. A small speaker sits in the notch (on a Mac without a notch, it sits in the menu bar instead).

macOS does not ship this. There is no system setting for per-app volume. MacSound uses the public Core Audio process-tap API (macOS 14.4 and later): when you leave an app at 100%, it plays normally; when you turn it down or mute it, MacSound takes that app’s audio, applies the level, and plays it back. Quit or crash MacSound and the app is heard at full volume again.

## Install

Download [MacSound 1.0.0](https://github.com/TufaylAhmed/MacSound/releases/latest), unzip it, and move `MacSound.app` to the Applications folder. This build is for Apple silicon and macOS 14.4 or later.

Or install the command from GitHub Packages, then run it:

```sh
npm install -g @tufaylahmed/macsound --registry https://npm.pkg.github.com
macsound
```

That registry is npm. Installing from it needs a GitHub personal access token with `read:packages`. The zip above does not.

## Run it from source

Requirements: macOS 14.4 or later, and the Xcode command line tools.

```sh
./Scripts/build-app.sh
open dist/MacSound.app
```

The speaker pill hangs from the center of the notch. Click it to open the mixer. Click outside, or press Escape, to close it. Right-click the pill to quit.

The first time you move an app’s slider, macOS asks for **System Audio Recording**. Allow MacSound. Nothing is recorded or sent anywhere; the audio stays on this Mac and is only used to set that app’s level.

If the prompt does not appear, open **System Settings → Privacy & Security → Screen & System Audio Recording** and turn MacSound on under **System Audio Recording Only**.

This build is signed ad hoc, because this Mac has no Developer ID certificate yet. Each rebuild looks like a new app to macOS, so it will ask for that permission again until you sign with a stable certificate.

## Selling it

MacSound is an ordinary app bundle. It does not install a driver or a kernel extension, so you can sell it as a download.

1. Join the Apple Developer Program and create a **Developer ID Application** certificate.
2. Sign `dist/MacSound.app` with that certificate and notarize it with `notarytool`.
3. Ship a disk image or zip, or sell it through Paddle or Lemon Squeezy.
4. Before you charge money, check a license inside `LicenseCenter.isUnlocked`. That function is the only gate. This copy always returns unlocked so you can use the app while you build.

A direct sale (outside the Mac App Store) is the usual path for audio utilities. The App Store can work too, because the tap API is public and the only privacy string required is `NSAudioCaptureUsageDescription`, but review is stricter and updates are slower.

Put the sold copy in `/Applications` if you want **Open at login** to stick. macOS ties that setting to the app’s location.

## What the mixer does

- Lists apps that are playing, and keeps a row for a few seconds after they stop so the slider does not vanish between tracks.
- Groups helper processes (Chrome, Safari, and the like) under the app you actually opened.
- Remembers each app’s level by bundle identifier.
- Master slider at the top is the Mac’s output volume.
- Double-click an app’s percentage to put it back to 100%.
