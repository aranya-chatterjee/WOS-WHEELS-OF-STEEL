import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var mediaChannel: MediaChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    mediaChannel = MediaChannel(messenger: flutterViewController.engine.binaryMessenger)
    title = "Wheels of Steel"

    super.awakeFromNib()
  }
}
