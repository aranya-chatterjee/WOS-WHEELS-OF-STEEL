# Wheels of Steel

Your music on a turntable you can touch. Free, with no ads and no paid tier.

Wheels of Steel shows and controls music already playing in another app. It doesn't stream music itself.

- Drag the **record** to move through the song
- Drop the **needle** to play from that point, or lift it off the record to pause
- Swipe the **label** to change track
- Pick a deck, a vinyl pressing and stickers, or let the deck match the album cover

## Status

| Platform | App | Music connection |
|---|---|---|
| Android | Builds | Any app with a media session, including Spotify, Apple Music and YouTube Music, plus a home-screen widget. Not yet tested on a real device. |
| Windows | Builds | Any app Windows can control with media keys, including Spotify, Apple Music, and YouTube Music in a browser. Tested in CI against a stand-in player, not yet with the real apps. |
| macOS, iOS | Builds | Demo only for now |

## Android access

Android only lets an app see what's playing if it has "notification access". Wheels of Steel asks for it for that reason alone and has no code that reads notifications.

If the switch is greyed out after installing an APK directly, open the app's page in Android Settings, tap the menu in the corner, and choose **Allow restricted settings**.

## Development

Needs Flutter 3.50.4.

```bash
flutter test
```

```bash
flutter run
```

Each platform's music connection implements `lib/music/music_connection.dart`. Fonts are Barlow and Bagel Fat One, under the SIL Open Font License (see `assets/fonts`).
