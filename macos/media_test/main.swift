// Checks SystemMedia against stand-in music apps, without Flutter:
//   swiftc macos/Runner/SystemMedia.swift macos/media_test/main.swift -o media_test
// "media_test --scripts DIR" instead saves every AppleScript, for osacompile.
import AppKit

final class FakeApp {
  var running = true
  var id = "spotify:track:abc123"
  var access = AutomationAccess.allowed
  var state = "playing"
  var position = "60,5"  // As printed in much of Europe.
  var duration = "200"
  var title = "Första låten"
  var knowsTrack = true
  var art: Data?
  var log: [String] = []
}

final class FakeHost: MediaHost {
  private let lock = NSLock()
  private var apps: [String: FakeApp]

  init(_ apps: [String: FakeApp]) { self.apps = apps }

  @discardableResult
  func change<T>(_ bundle: String, _ body: (FakeApp) -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body(apps[bundle]!)
  }

  func isInstalled(_ bundle: String) -> Bool { true }

  func open(_ bundle: String) { change(bundle) { $0.running = true } }

  func isRunning(_ bundle: String) -> Bool { change(bundle) { $0.running } }

  func access(to bundle: String, ask: Bool) -> AutomationAccess {
    change(bundle) {
      if ask && $0.access == .notAsked { $0.access = .allowed }
      return $0.access
    }
  }

  func run(_ script: String) -> String? {
    let bundle = script.contains("com.spotify.client") ? "com.spotify.client" : "com.apple.Music"
    return change(bundle) { app in
      if script.contains("artwork url") { return "https://i.scdn.co/image/abc\n" }
      if script.contains("raw data of artwork") {
        guard let art = app.art else { return nil }
        let path = script.components(separatedBy: "POSIX file \"")[1].components(separatedBy: "\"")[0]
        try? art.write(to: URL(fileURLWithPath: path))
        return "saved\n"
      }
      if script.contains("shuffle enabled") {
        return "4\u{1F}Coming up\u{1F}Artist\n5\u{1F}And then\u{1F}Artist\n\n"
      }
      if script.contains("character id 31") {
        let about = app.knowsTrack ? [app.title, "Artist", "Album"] : ["", "", ""]
        return ([app.state, app.position, app.duration] + about + [app.id]).joined(separator: "\u{1F}") + "\n"
      }
      let words = script.components(separatedBy: "\" to ")[1]
      app.log.append(words)
      if words == "pause" { app.state = "paused" }
      if words == "play" { app.state = "playing" }
      if words == "next track" { app.title = "Second song" }
      if words.hasPrefix("set player position to ") {
        app.position = words.replacingOccurrences(of: "set player position to ", with: "")
      }
      return "\n"
    }
  }

  func download(_ url: URL) -> Data? { Data("cover".utf8) }
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--scripts" {
  let folder = URL(fileURLWithPath: CommandLine.arguments[2])
  for app in [ScriptedApp.spotify, .music] {
    let scripts = [
      "state": app.stateScript, "art": app.artScript("/tmp/cover"),
      "play": app.command("play"), "pause": app.command("pause"),
      "next": app.command("next track"), "previous": app.command("previous track"),
      "seek": app.command("set player position to 12.050"),
      "again": app.command(app.playAgain(app.name == "Spotify" ? "spotify:track:abc" : "ABCD12")!),
      "queue": app.queueScript ?? app.command("play"),
      "upnext": app.queueScript == nil
        ? app.command("play") : app.command("play track 2 of current playlist"),
    ]
    for (name, text) in scripts {
      let file = folder.appendingPathComponent("\(app.bundle)-\(name).applescript")
      try! text.write(to: file, atomically: true, encoding: .utf8)
    }
  }
  exit(0)
}

var failures = 0
var latest: MediaSnapshot?

func wait(_ seconds: Double, until done: () -> Bool) -> Bool {
  let end = Date().addingTimeInterval(seconds)
  while Date() < end {
    if done() { return true }
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
  }
  return done()
}

func expect(_ what: String, _ test: @escaping (MediaSnapshot) -> Bool) {
  let ok = wait(10) { latest.map(test) ?? false }
  print(ok ? "ok    \(what)" : "FAIL  \(what)\n      \(String(describing: latest))")
  if !ok { failures += 1 }
}

func check(_ what: String, _ ok: Bool) {
  print("\(ok ? "ok    " : "FAIL  ")\(what)")
  if !ok { failures += 1 }
}

func send(_ media: SystemMedia, _ name: String, _ value: Int = 0) {
  var answer: Bool?
  media.command(name, value: value) { answer = $0 }
  _ = wait(5) { answer != nil }
  print("      sent \(name): \(answer == true ? "accepted" : "refused")")
}

let spotifyID = "com.spotify.client"
let musicID = "com.apple.Music"
let spotify = FakeApp()
spotify.duration = "200000"
spotify.access = .notAsked
let music = FakeApp()
music.running = false
let host = FakeHost([spotifyID: spotify, musicID: music])
var media: SystemMedia? = SystemMedia(host: host) { latest = $0 }

expect("waits for permission") { !$0.access && $0.track == nil }
var denied: Bool?
media!.requestAccess { denied = $0 }
_ = wait(5) { denied != nil }
expect("sees the song once allowed") { $0.access && $0.track?.title == "Första låten" }
expect("names the app") { $0.track?.source == "Spotify" }
expect("reads the cover") { $0.track?.art == Data("cover".utf8) }
expect("reads times in any region") {
  $0.track?.playing == true && $0.track?.position == 60.5 && $0.track?.duration == 200
}
send(media!, "pause")
expect("pauses") { $0.track?.playing == false }
send(media!, "play")
expect("plays") { $0.track?.playing == true }
send(media!, "seek", 120050)
expect("seeks") { $0.track?.position == 120.05 }
send(media!, "next")
expect("follows a track change") { $0.track?.title == "Second song" }

// Apple Music starts a streamed song it can't describe when asked.
host.change(spotifyID) { $0.state = "paused" }
host.change(musicID) {
  $0.running = true
  $0.knowsTrack = false
  $0.duration = "0"
  $0.art = Data("sleeve".utf8)
}
DistributedNotificationCenter.default().postNotificationName(
  Notification.Name("com.apple.Music.playerInfo"), object: nil,
  userInfo: ["Name": "Streamed", "Artist": "Someone", "Album": "Live", "Total Time": 180000],
  deliverImmediately: true)
expect("switches to the app that is playing, using its announcement") {
  $0.track?.source == "Apple Music" && $0.track?.title == "Streamed"
    && $0.track?.duration == 180 && $0.track?.art == Data("sleeve".utf8)
}
expect("lists what comes next") { $0.upNext.map { $0.title } == ["Coming up", "And then"] }
var done: Bool?
media!.playUpNext("5") { done = $0 }
_ = wait(5) { done != nil }
check("plays from the queue", host.change(musicID) { $0.log.last } == "play track 5 of current playlist")

// Back to Spotify only, which is playing an advertisement.
host.change(spotifyID) {
  $0.state = "playing"
  $0.id = "spotify:ad:xyz"
}
media!.select(spotifyID)
expect("follows only the chosen app, and notices the ad") {
  $0.track?.source == "Spotify" && $0.track?.isAd == true
}
done = nil
media!.playAgain("spotify:track:x\" to quit", in: spotifyID) { done = $0 }
_ = wait(5) { done != nil }
check("refuses a track address that isn't one", done == false)
media!.select(nil)
host.change(musicID) {
  $0.running = false
  $0.state = "paused"
}
expect("offers both apps") { $0.sources.count == 2 }
done = nil
media!.start(musicID) { done = $0 }
_ = wait(20) { done != nil }
check("opens an app and plays", done == true && host.isRunning(musicID))
host.change(musicID) { $0.running = false }
host.change(spotifyID) { $0.running = false }
expect("clears the deck when the apps quit") { $0.access && $0.track == nil }

let safe =
  SystemMedia.isSpotifyImage(URL(string: "https://i.scdn.co/image/a")!)
  && !SystemMedia.isSpotifyImage(URL(string: "http://i.scdn.co/image/a")!)
  && !SystemMedia.isSpotifyImage(URL(string: "https://evil-scdn.co/a")!)
print(safe ? "ok    only fetches covers from Spotify" : "FAIL  only fetches covers from Spotify")
if !safe { failures += 1 }

media = nil
print(failures == 0 ? "All media checks passed" : "FAILED")
exit(failures == 0 ? 0 : 1)
