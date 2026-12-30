import AppKit

/// Talks to the real music apps.
final class MacMediaHost: MediaHost {
  func isInstalled(_ bundle: String) -> Bool {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) != nil
  }

  func open(_ bundle: String) {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return }
    let quietly = NSWorkspace.OpenConfiguration()
    quietly.activates = false
    quietly.hides = true
    NSWorkspace.shared.openApplication(at: url, configuration: quietly)
  }

  func isRunning(_ bundle: String) -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty
  }

  func access(to bundle: String, ask: Bool) -> AutomationAccess {
    let target = NSAppleEventDescriptor(bundleIdentifier: bundle)
    guard let address = target.aeDesc else { return .notRunning }
    let status = AEDeterminePermissionToAutomateTarget(
      address, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask)
    switch Int(status) {
    case Int(noErr): return .allowed
    case Int(errAEEventNotPermitted): return .denied
    case Int(errAEEventWouldRequireUserConsent): return .notAsked
    default: return .notRunning
    }
  }

  /// Uses the system's osascript tool, so a player that hangs can be given up on.
  func run(_ script: String) -> String? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", script]
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let giveUp = DispatchWorkItem { process.terminate() }
    DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: giveUp)
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    giveUp.cancel()
    guard process.terminationStatus == 0 else { return nil }
    return String(data: data, encoding: .utf8)
  }

  func download(_ url: URL) -> Data? {
    var request = URLRequest(url: url)
    request.timeoutInterval = 6
    var result: Data?
    let finished = DispatchSemaphore(value: 0)
    URLSession.shared.dataTask(with: request) { data, response, _ in
      if (response as? HTTPURLResponse)?.statusCode == 200 { result = data }
      finished.signal()
    }.resume()
    _ = finished.wait(timeout: .now() + 8)
    return result
  }
}
