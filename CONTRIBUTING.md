# Contributing

Bug reports, device tests, new decks and code are all welcome.

## The most useful thing right now

Try the app with real music on a real device and open an issue saying what worked. Please include your device, its system version, and the music app you used.

## How it fits together

| Where | What |
|---|---|
| `lib/deck/` | The turntable: geometry, gestures, painting and styles |
| `lib/glow/`, `shaders/` | The light around the screen, and finding the beat |
| `lib/music/` | What is playing, and the connections that report it |
| `android/.../MediaBridge.kt` | Android's media sessions |
| `windows/runner/system_media.cpp` | Windows' media sessions |
| `BeatMeter.kt`, `system_beat.cpp` | Measuring how loud the device's output is |
| `macos/Runner/SystemMedia.swift` | Spotify and Music on a Mac, through AppleScript |
| `macos/media_test/` | Checks the Mac connection against stand-in players |
| `extension/` | The browser extension for YouTube Music |
| `lib/music/browser_server.dart` | The app's side of that conversation |
| `extension_test/` | Runs the extension in a browser, on a stand-in for YouTube Music |
| `windows/media_test/` | Checks the Windows connection against a stand-in player |

The turntable only talks to the `MusicConnection` interface in `lib/music/music_connection.dart`. Supporting a new platform means writing one of those, not touching the deck.

## Adding a deck or vinyl

Add a line to `finishes` or `vinyls` in `lib/deck/deck_style.dart`. A test checks that text stays readable on every deck. Please draw your own designs, and don't copy another app's.

## Before you open a pull request

```bash
dart format -l 100 lib test
```

```bash
flutter analyze
```

```bash
flutter test
```

GitHub then builds the app for all four platforms.

## Ground rules for features

- Everything stays free, with no ads.
- Listening data stays on the device.
- Use official ways to reach music services. No unofficial APIs, and no downloading or ripping.

## Making a release

For an early test version, open **Actions > Test release** and choose **Run workflow**. It publishes the Android and Windows builds of that branch once their tests pass.

Push a tag such as `v0.1.0`. GitHub builds everything and prepares a draft release, which a maintainer checks and publishes.

Android updates only install over an older version signed with the same key. Before the first public release, create a key with the alias `release`, keep a backup somewhere safe, and save it in the repository secrets `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD`. Never commit it.
