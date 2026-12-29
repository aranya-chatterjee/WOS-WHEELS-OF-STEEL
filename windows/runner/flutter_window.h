#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <mutex>
#include <utility>
#include <vector>

#include "system_beat.h"
#include "system_media.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  using MethodResult = flutter::MethodResult<flutter::EncodableValue>;

  // Connects the Dart side to |media_|.
  void StartMedia();

  // Hands over whatever the media thread left for us. Flutter may only be
  // called from this window's thread.
  void DeliverMedia();
  void SendSnapshot();

  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> events_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> commands_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> sink_;

  std::mutex media_mutex_;  // Guards the next three.
  MediaSnapshot snapshot_;
  bool snapshot_changed_ = false;
  std::vector<std::pair<std::shared_ptr<MethodResult>, bool>> finished_;

  std::unique_ptr<SystemMedia> media_;

  // The beat glow. |beat_| only exists while the Dart side is listening.
  void StartBeat();
  void DeliverBeats();

  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> beat_events_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> beat_sink_;
  std::mutex beat_mutex_;  // Guards |beats_|.
  std::vector<BeatSample> beats_;
  std::unique_ptr<SystemBeat> beat_;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
