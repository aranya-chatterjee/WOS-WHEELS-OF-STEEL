import AppKit

/// What a music app says it is doing.
struct MediaTrack: Equatable {
  var title = ""
  var artist = ""
  var album = ""
  var source = ""
  var art: Data?
  /// Seconds.
  var position = 0.0
  var duration = 0.0
  var playing = false
  var isAd = false
  /// What the app needs to play this again.
  var id = ""
  var sourceID = ""
}

struct QueuedTrack: Equatable {
  var id: String
  var title: String
  var artist: String
}

struct MediaSnapshot {
  /// False while the user still has to allow us to talk to a music app.
  var access = true
  var track: MediaTrack?
  /// Installed music apps.
  var sources: [ScriptedApp] = []
  var upNext: [QueuedTrack] = []
}

enum AutomationAccess {
  case allowed, notAsked, denied, notRunning
}

/// The outside world, so tests can stand in for it.
protocol MediaHost: AnyObject {
  func isInstalled(_ bundle: String) -> Bool
  func isRunning(_ bundle: String) -> Bool
  /// Opens the app without bringing it to the front.
  func open(_ bundle: String)
  /// May block for as long as the user takes to answer when `ask` is true.
  func access(to bundle: String, ask: Bool) -> AutomationAccess
  /// Runs AppleScript and returns what it printed, or nil if it failed.
  func run(_ script: String) -> String?
  func download(_ url: URL) -> Data?
}

/// A music app that can be controlled with AppleScript.
struct ScriptedApp {
  let name: String
  let bundle: String
  /// Broadcast by the app to every process whenever playback changes.
  let notification: String
  /// The app gives track lengths in thousandths of a second.
  let milliseconds: Bool
  /// Prints the web address of the current cover, or saves it to `path`.
  let artScript: (_ path: String) -> String
  /// How the app names the current track, for playing it again.
  let idProperty: String
  let playAgain: (_ id: String) -> String?
  /// Prints the coming tracks, for the apps that can say.
  let queueScript: String?

  static let separator = "\u{1F}"

  /// Prints state, position, duration, title, artist and album. Each part is
  /// allowed to fail alone: Music can't describe every streamed song.
  var stateScript: String {
    """
    tell application id "\(bundle)"
      set out to player state as text
      set gap to character id 31
      set p to 0
      set d to 0
      set n to ""
      set a to ""
      set b to ""
      set u to ""
      try
        set p to player position
      end try
      try
        set d to duration of current track
      end try
      try
        set n to name of current track
      end try
      try
        set a to artist of current track
      end try
      try
        set b to album of current track
      end try
      try
        set u to \(idProperty) of current track
      end try
      return out & gap & p & gap & d & gap & n & gap & a & gap & b & gap & u
    end tell
    """
  }

  func command(_ words: String) -> String {
    "tell application id \"\(bundle)\" to \(words)"
  }

  static let spotify = ScriptedApp(
    name: "Spotify",
    bundle: "com.spotify.client",
    notification: "com.spotify.client.PlaybackStateChanged",
    milliseconds: true,
    artScript: { _ in
      "tell application id \"com.spotify.client\" to return artwork url of current track"
    },
    idProperty: "spotify url",
    playAgain: { id in
      guard id.range(of: "^spotify:[a-z]+:[A-Za-z0-9]+$", options: .regularExpression) != nil else {
        return nil
      }
      return "play track \"\(id)\""
    },
    queueScript: nil)

  static let music = ScriptedApp(
    name: "Apple Music",
    bundle: "com.apple.Music",
    notification: "com.apple.Music.playerInfo",
    milliseconds: false,
    artScript: { path in
      """
      tell application id "com.apple.Music"
        set coverData to raw data of artwork 1 of current track
      end tell
      set handle to open for access (POSIX file "\(path)") with write permission
      set eof of handle to 0
      write coverData to handle
      close access handle
      return "saved"
      """
    },
    idProperty: "persistent ID",
    playAgain: { id in
      guard id.range(of: "^[0-9A-F]+$", options: .regularExpression) != nil else { return nil }
      return "play (first track of library playlist 1 whose persistent ID is \"\(id)\")"
    },
    // With shuffle on, the playlist's order says nothing about what comes next.
    queueScript: """
      tell application id "com.apple.Music"
        set gap to character id 31
        set out to ""
        if shuffle enabled then return out
        set here to index of current track
        set total to count of tracks of current playlist
        set finish to here + 10
        if finish > total then set finish to total
        repeat with i from here + 1 to finish
          set t to track i of current playlist
          set out to out & i & gap & (name of t) & gap & (artist of t) & linefeed
        end repeat
        return out
      end tell
      """)
}

/// Follows and controls Spotify and Apple Music on this Mac.
///
/// macOS no longer lets apps see what is playing in general, so this talks to
/// each player directly. Scripts run on a private queue because an app can take
/// its time to answer. `onChange` is called on the main thread.
final class SystemMedia {
  private struct Player {
    let app: ScriptedApp
    var track: MediaTrack?
    var broadcast: [AnyHashable: Any] = [:]
    var artKey: String?
    var art: Data?
    var artTries = 0
    var upNext: [QueuedTrack] = []
  }

  private let host: MediaHost
  private let onChange: (MediaSnapshot) -> Void
  private let queue = DispatchQueue(label: "wheels-of-steel.media")
  private var players: [Player]
  private var current: String?
  private var selected: String?
  private var observers: [(NotificationCenter, NSObjectProtocol)] = []
  private var timer: DispatchSourceTimer?

  init(
    apps: [ScriptedApp] = [.spotify, .music], host: MediaHost,
    onChange: @escaping (MediaSnapshot) -> Void
  ) {
    self.host = host
    self.onChange = onChange
    players = apps.map { Player(app: $0) }

    let broadcasts = DistributedNotificationCenter.default()
    for (index, app) in apps.enumerated() {
      let token = broadcasts.addObserver(
        forName: Notification.Name(app.notification), object: nil, queue: .main
      ) { [weak self] note in
        guard let self = self else { return }
        let info = note.userInfo ?? [:]
        self.queue.async {
          self.players[index].broadcast = info
          self.refresh()
        }
      }
      observers.append((broadcasts, token))
    }
    let workspace = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
    ] {
      let token = workspace.addObserver(forName: name, object: nil, queue: .main) {
        [weak self] note in
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard let self = self, apps.contains(where: { $0.bundle == app?.bundleIdentifier }) else {
          return
        }
        self.refreshSoon(after: 0.5)
      }
      observers.append((workspace, token))
    }

    // Neither app announces a jump within a song, so look now and then too.
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now(), repeating: 4, leeway: .milliseconds(500))
    timer.setEventHandler { [weak self] in self?.refresh() }
    timer.resume()
    self.timer = timer
  }

  deinit {
    timer?.cancel()
    for (center, token) in observers { center.removeObserver(token) }
  }

  func refreshSoon(after seconds: Double) {
    queue.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.refresh() }
  }

  /// Asks macOS to let us control each running player. Returns true, on the main
  /// thread, if the user has said no before and must change it in Settings.
  func requestAccess(_ done: @escaping (_ denied: Bool) -> Void) {
    queue.async { [self] in
      let answers = players.filter { host.isRunning($0.app.bundle) }
        .map { host.access(to: $0.app.bundle, ask: true) }
      refresh()
      let denied = answers.contains(.denied) && !answers.contains(.allowed)
      DispatchQueue.main.async { done(denied) }
    }
  }

  /// Only follow this app from now on, or any app if nil.
  func select(_ bundle: String?) {
    queue.async { [self] in
      selected = bundle
      refresh()
    }
  }

  /// Opens the app in the background if need be, asks to control it, and plays.
  func start(_ bundle: String, done: @escaping (Bool) -> Void) {
    queue.async { [self] in
      var ok = false
      if let app = players.first(where: { $0.app.bundle == bundle })?.app, host.isInstalled(bundle) {
        if !host.isRunning(bundle) { host.open(bundle) }
        for _ in 0..<60 where !host.isRunning(bundle) { Thread.sleep(forTimeInterval: 0.25) }
        if host.access(to: bundle, ask: true) == .allowed {
          // A freshly opened player can need a moment before it listens.
          for attempt in 0..<8 where !ok {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.75) }
            ok =
              host.run(app.command("play")) != nil
              && host.run(app.stateScript)?.hasPrefix("playing") == true
          }
        }
      }
      refresh()
      DispatchQueue.main.async { done(ok) }
    }
  }

  func playUpNext(_ id: String, done: @escaping (Bool) -> Void) {
    queue.async { [self] in
      var ok = false
      if let index = Int(id), let app = players.first(where: { $0.app.bundle == current })?.app {
        ok = host.run(app.command("play track \(index) of current playlist")) != nil
      }
      refreshSoon(after: 0.4)
      DispatchQueue.main.async { done(ok) }
    }
  }

  func playAgain(_ id: String, in bundle: String, done: @escaping (Bool) -> Void) {
    queue.async { [self] in
      var ok = false
      if let app = players.first(where: { $0.app.bundle == bundle })?.app,
        let words = app.playAgain(id), host.isRunning(bundle)
      {
        ok = host.run(app.command(words)) != nil
      }
      refreshSoon(after: 0.4)
      DispatchQueue.main.async { done(ok) }
    }
  }

  /// `name` is play, pause, next, previous or seek; `value` is milliseconds.
  func command(_ name: String, value: Int, done: @escaping (Bool) -> Void) {
    queue.async { [self] in
      var ok = false
      if let app = players.first(where: { $0.app.bundle == current })?.app {
        let words: String?
        switch name {
        case "play": words = "play"
        case "pause": words = "pause"
        case "next": words = "next track"
        case "previous": words = "previous track"
        case "seek":
          let ms = max(0, value)
          words = "set player position to \(ms / 1000).\(String(format: "%03d", ms % 1000))"
        default: words = nil
        }
        if let words = words { ok = host.run(app.command(words)) != nil }
      }
      // Look again shortly, so the deck shows what really happened.
      refreshSoon(after: 0.4)
      DispatchQueue.main.async { done(ok) }
    }
  }

  // Everything below runs on `queue`.

  private func refresh() {
    var waiting = false
    var reachable = false
    for i in players.indices {
      let bundle = players[i].app.bundle
      guard host.isRunning(bundle), selected == nil || selected == bundle else {
        players[i].track = nil
        players[i].broadcast = [:]
        continue
      }
      switch host.access(to: bundle, ask: false) {
      case .allowed:
        reachable = true
        read(&players[i])
      case .notAsked, .denied:
        waiting = true
        players[i].track = nil
      case .notRunning:
        players[i].track = nil
      }
    }

    // Playing beats paused; otherwise stay with what is already on the deck.
    let candidates = players.filter { $0.track != nil }
    let best =
      candidates.first { $0.track!.playing && $0.app.bundle == current }
      ?? candidates.first { $0.track!.playing }
      ?? candidates.first { $0.app.bundle == current }
      ?? candidates.first
    if let best = best { current = best.app.bundle }
    let snapshot = MediaSnapshot(
      access: reachable || !waiting, track: best?.track,
      sources: players.map { $0.app }.filter { host.isInstalled($0.bundle) },
      upNext: best?.upNext ?? [])
    DispatchQueue.main.async { [weak self] in self?.onChange(snapshot) }
  }

  private func read(_ player: inout Player) {
    guard let line = host.run(player.app.stateScript) else {
      return  // The app is busy. Keep what we had.
    }
    let parts = line.trimmingCharacters(in: .newlines)
      .components(separatedBy: ScriptedApp.separator)
    guard parts.count == 7, parts[0] != "stopped" else {
      player.track = nil
      return
    }
    var track = MediaTrack()
    track.source = player.app.name
    track.playing = parts[0] == "playing"
    track.position = Self.number(parts[1])
    track.duration = Self.number(parts[2]) / (player.app.milliseconds ? 1000 : 1)
    track.title = parts[3]
    track.artist = parts[4]
    track.album = parts[5]
    track.id = parts[6]
    track.sourceID = player.app.bundle
    track.isAd = track.id.hasPrefix("spotify:ad:")

    // Music can't always describe a streamed song when asked, but it does
    // announce every song it starts.
    if track.title.isEmpty, let name = player.broadcast["Name"] as? String {
      track.title = name
      track.artist = player.broadcast["Artist"] as? String ?? ""
      track.album = player.broadcast["Album"] as? String ?? ""
      if track.duration == 0, let total = player.broadcast["Total Time"] as? NSNumber {
        track.duration = total.doubleValue / 1000
      }
    }
    guard !track.title.isEmpty || !track.artist.isEmpty else {
      player.track = nil
      return
    }

    let key = [track.title, track.artist, track.album].joined(separator: ScriptedApp.separator)
    if key != player.artKey {
      player.artKey = key
      player.art = nil
      player.artTries = 0
      player.upNext = loadQueue(player.app)
    }
    // Covers can turn up a moment after the song.
    if player.art == nil && player.artTries < 3 {
      player.artTries += 1
      player.art = loadArt(player.app)
    }
    track.art = player.art
    player.track = track
  }

  private func loadQueue(_ app: ScriptedApp) -> [QueuedTrack] {
    guard let script = app.queueScript, let answer = host.run(script) else { return [] }
    return answer.components(separatedBy: .newlines).compactMap { line in
      let parts = line.components(separatedBy: ScriptedApp.separator)
      return parts.count == 3 ? QueuedTrack(id: parts[0], title: parts[1], artist: parts[2]) : nil
    }
  }

  private func loadArt(_ app: ScriptedApp) -> Data? {
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent("wheels-of-steel-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: file) }
    guard let answer = host.run(app.artScript(file.path)) else { return nil }
    if let data = try? Data(contentsOf: file), !data.isEmpty { return data }
    guard let url = URL(string: answer.trimmingCharacters(in: .whitespacesAndNewlines)),
      Self.isSpotifyImage(url)
    else { return nil }
    return host.download(url)
  }

  /// Only ever fetch covers from Spotify's own image servers.
  static func isSpotifyImage(_ url: URL) -> Bool {
    guard url.scheme == "https", let name = url.host else { return false }
    return name.hasSuffix(".scdn.co") || name.hasSuffix(".spotifycdn.com")
  }

  /// AppleScript prints numbers the way the user's region does: 1.5 or 1,5.
  static func number(_ text: String) -> Double {
    Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
  }
}
