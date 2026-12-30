import Cocoa
import FlutterMacOS

/// Connects the Dart side to `SystemMedia`. Speaks the same small protocol as
/// Android and Windows.
final class MediaChannel: NSObject, FlutterStreamHandler {
  private var media: SystemMedia?
  private var sink: FlutterEventSink?

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterEventChannel(name: "wheels_of_steel/now_playing", binaryMessenger: messenger)
      .setStreamHandler(self)
    FlutterMethodChannel(name: "wheels_of_steel/commands", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    media = SystemMedia(host: MacMediaHost()) { [weak self] in self?.send($0) }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    media = nil
    sink = nil
    return nil
  }

  private func send(_ snapshot: MediaSnapshot) {
    var event: [String: Any] = [
      "access": snapshot.access,
      "sources": snapshot.sources.map { ["id": $0.bundle, "name": $0.name] },
      "upNext": snapshot.upNext.map { ["id": $0.id, "title": $0.title, "artist": $0.artist] },
    ]
    if let t = snapshot.track {
      var track: [String: Any] = [
        "title": t.title,
        "artist": t.artist,
        "album": t.album,
        "source": t.source,
        "position": Int(t.position * 1000),
        "duration": Int(t.duration * 1000),
        "playing": t.playing,
        "speed": 1.0,
        "ad": t.isAd,
        "id": t.id,
        "sourceId": t.sourceID,
        "canReplay": !t.id.isEmpty,
        "canSeek": t.duration > 0,
        "canSkipNext": true,
        "canSkipPrevious": true,
      ]
      if let art = t.art { track["art"] = FlutterStandardTypedData(bytes: art) }
      event["track"] = track
    }
    sink?(event)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard let media = media else {
      result(FlutterError(code: "not_ready", message: nil, details: nil))
      return
    }
    let answer = { (ok: Bool) in
      result(ok ? nil : FlutterError(code: "refused", message: nil, details: nil))
    }
    switch call.method {
    case "select":
      media.select(call.arguments as? String)
      result(nil)
    case "start":
      media.start(call.arguments as? String ?? "", done: answer)
    case "playUpNext":
      media.playUpNext(call.arguments as? String ?? "", done: answer)
    case "playAgain":
      let item = call.arguments as? [String: Any] ?? [:]
      media.playAgain(
        item["id"] as? String ?? "", in: item["source"] as? String ?? "", done: answer)
    case "requestAccess":
      media.requestAccess { denied in
        // macOS only asks once. After a no, the switch lives in Settings.
        if denied,
          let settings = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
        {
          NSWorkspace.shared.open(settings)
        }
        result(nil)
      }
    case "play", "pause", "next", "previous", "seek":
      media.command(call.method, value: call.arguments as? Int ?? 0, done: answer)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
