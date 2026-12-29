<p align="center"><img src="docs/icon.png" width="128" alt=""></p>
<h1 align="center">Wheels of Steel</h1>
<p align="center">Your music on a turntable you can touch.<br>Free and open source. No ads, no paid tier.</p>

![Four decks, each coloured by its album cover](docs/screenshots.jpg)

Play a song in your usual music app and it lands on the deck, pulled out of its album sleeve, with the whole screen lit by the cover.

- **Turn the record** to move through the song
- **Lift the needle** to pause, and drop it to play from there
- **Swipe the label** to change track
- **Watch it glow** in the cover's colours, on the beat of the music
- **Make it yours** with nine decks, ten vinyl pressings and stickers

Wheels of Steel shows and controls music that is already playing in another app. It doesn't stream or download music.

## Where it works

This is an early version. "Untested" means it is built but nobody has confirmed it with the real music apps yet. If you try it, please [open an issue](../../issues) and say how it went.

| | Spotify | Apple Music | YouTube Music |
|---|---|---|---|
| **Android** | Untested | Untested | Untested |
| **Windows** | Untested | Untested | Untested, in a browser |
| **macOS** | Planned | Planned | Planned |
| **iOS** | Planned, with limits | Planned | Planned, with limits |

macOS and iOS run in demo mode for now. On Android and Windows, most other players should work too, because the app uses the system's own media controls.

## Install

Downloads will be on the [Releases](../../releases) page. The apps aren't registered with Apple or Microsoft, so your system may warn you the first time.

**Android:** open the APK and allow the install. In the app, tap **Allow access** and switch on Wheels of Steel. If the switch is greyed out, open the app's page in Android Settings, tap the corner menu and choose **Allow restricted settings**.

**Windows:** unzip the folder and open `wheels_of_steel.exe`. If Windows warns you, choose **More info**, then **Run anyway**.

**macOS:** unzip and open the app. If macOS blocks it, go to **System Settings > Privacy & Security** and choose **Open Anyway**.

**iOS:** there is no download, because Apple doesn't allow it without a paid account. You can build it yourself with Xcode and a free Apple ID.

## Privacy

There are no accounts, analytics or servers, and nothing about your listening leaves your device.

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
