<p align="center"><img src="docs/icon.png" width="128" alt=""></p>
<h1 align="center">Wheels of Steel</h1>
<p align="center">Your music on a turntable you can touch.<br>Free and open source. No ads, no paid tier.</p>

![Four decks, each coloured by its album cover](docs/screenshots.jpg)

## Download

| | | |
|---|---|---|
| **Android** | **[Download the APK](https://github.com/aranya-chatterjee/WOS-WHEELS-OF-STEEL/releases/latest/download/wheels-of-steel-android.apk)** | Connects to your music |
| **Windows** | **[Download the zip](https://github.com/aranya-chatterjee/WOS-WHEELS-OF-STEEL/releases/latest/download/wheels-of-steel-windows.zip)** | Connects to your music |
| **macOS** | **[Download the zip](https://github.com/aranya-chatterjee/WOS-WHEELS-OF-STEEL/releases/latest/download/wheels-of-steel-macos.zip)** | Connects to your music |
| **iPhone and iPad** | [Build it yourself](#build-it) | Demo only for now |

These always point to the newest version. If a link says "Not Found", that version hasn't been published yet: see [all releases](../../releases). Then follow the [install steps](#install).

## What it does

Play a song in your usual music app and it lands on the deck, pulled out of its album sleeve, with the whole screen lit by the cover.

- **Pick your music app** and it starts playing, right from the deck
- **See what's next** fanned out like a hand of cards, whenever you tap the queue button
- **Turn the record** to move through the song
- **Lift the needle** to pause, and drop it to play from there
- **Swipe the label** to change track
- **Watch it glow** in the cover's colours, on the beat of the music
- **Take a coffee break** when the music app plays an advertisement
- **Make it yours** with nine decks, ten vinyl pressings and stickers

Wheels of Steel shows and controls music that is already playing in another app. It doesn't stream or download music.

## Where it works

This is an early version. "Untested" means it is built but nobody has confirmed it with the real music apps yet. If you try it, please [open an issue](../../issues) and say how it went.

| | Spotify | Apple Music | YouTube Music |
|---|---|---|---|
| **Android** | Untested | Untested | Untested |
| **Windows** | Untested | Untested | Untested, in a browser |
| **macOS** | Untested | Untested | Untested, with the browser extension |
| **iOS** | Planned, with limits | Planned | Planned, with limits |

iOS runs in demo mode for now. On Android and Windows, most other players should work too, because the app uses the system's own media controls.

## Install

Get the app from [Download](#download) first. It isn't registered with Apple or Microsoft, so your system may warn you the first time.

**Android:** open the APK and allow the install. In the app, tap **Allow access** and switch on Wheels of Steel. If the switch is greyed out, open the app's page in Android Settings, tap the corner menu and choose **Allow restricted settings**.

**Windows:** unzip the folder and open `wheels_of_steel.exe`. If Windows warns you, choose **More info**, then **Run anyway**.

**macOS:** unzip and open the app. If macOS blocks it, go to **System Settings > Privacy & Security** and choose **Open Anyway**. Open Spotify or Music, tap **Allow access**, and say yes when your Mac asks.

**iOS:** there is no download, because Apple doesn't allow it without a paid account. You can build it yourself with Xcode and a free Apple ID.

## YouTube Music on a computer

Windows and macOS don't tell other apps what plays next, so there is a small extension for Chrome, Edge and Brave that does. On a Mac it also makes YouTube Music work at all.

1. Play YouTube Music in your browser, and tap **See what plays next** in Wheels of Steel.
2. Tap **Save the extension**. A folder opens.
3. In your browser, go to `chrome://extensions`, turn on **Developer mode**, choose **Load unpacked** and pick that folder.
4. Reload YouTube Music.

The extension only runs on YouTube Music, and only talks to Wheels of Steel on the same computer. Its code is in [`extension`](extension).

## Privacy

There are no accounts, analytics or servers, and nothing about your listening is sent to us or anyone else. Some music apps give a web address for a cover instead of the picture. The app then downloads it from that address, usually the music service's own servers.

Android only lets an app see what's playing if it has "notification access". Wheels of Steel asks for it for that reason alone and has no code that reads notifications. See [`MediaAccessService.kt`](android/app/src/main/kotlin/app/wheelsofsteel/wheels_of_steel/MediaAccessService.kt).

The glow can follow the beat of whatever is playing. To do that the app measures how loud the device's own output is, many times a second, and keeps nothing. On Android this needs the "record audio" permission, which the app only asks for if you turn it on. It never opens the microphone. The glow never flashes more than three times a second, and stays still if your device is set to reduce motion.

## Build it

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4.

```bash
flutter run
```

New here? [CONTRIBUTING.md](CONTRIBUTING.md) explains how the code is laid out and what needs doing.

## Licence and credits

The code is under the [MIT licence](LICENSE).

Fonts are Barlow and Bagel Fat One, under the SIL Open Font License (see `assets/fonts`). The demo records and their covers are made up and drawn in code.

Wheels of Steel is not affiliated with Spotify, Apple, Google or YouTube.
