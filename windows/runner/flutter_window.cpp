#include "flutter_window.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr UINT kMediaMessage = WM_APP + 1;
constexpr UINT kBeatMessage = WM_APP + 2;

EncodableValue ToEncodable(const MediaTrack& track) {
  EncodableMap map{
      {EncodableValue("title"), EncodableValue(track.title)},
      {EncodableValue("artist"), EncodableValue(track.artist)},
      {EncodableValue("album"), EncodableValue(track.album)},
      {EncodableValue("source"), EncodableValue(track.source)},
      {EncodableValue("position"), EncodableValue(track.position_ms)},
      {EncodableValue("duration"), EncodableValue(track.duration_ms)},
      {EncodableValue("speed"), EncodableValue(track.speed)},
      {EncodableValue("playing"), EncodableValue(track.playing)},
      {EncodableValue("ad"), EncodableValue(track.is_ad)},
      {EncodableValue("sourceId"), EncodableValue(track.source_id)},
      {EncodableValue("canSeek"), EncodableValue(track.can_seek)},
      {EncodableValue("canSkipNext"), EncodableValue(track.can_next)},
      {EncodableValue("canSkipPrevious"), EncodableValue(track.can_previous)},
  };
  if (track.art) {
    map[EncodableValue("art")] = EncodableValue(*track.art);
  }
  return EncodableValue(map);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  StartMedia();
  StartBeat();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::StartMedia() {
  auto messenger = flutter_controller_->engine()->messenger();
  const HWND window = GetHandle();

  media_ = std::make_unique<SystemMedia>([this, window](const MediaSnapshot& next) {
    {
      std::lock_guard<std::mutex> lock(media_mutex_);
      snapshot_ = next;
      snapshot_changed_ = true;
    }
    ::PostMessage(window, kMediaMessage, 0, 0);
  });

  events_ = std::make_unique<flutter::EventChannel<EncodableValue>>(
      messenger, "wheels_of_steel/now_playing",
      &flutter::StandardMethodCodec::GetInstance());
  events_->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<EncodableValue>>(
          [this](const EncodableValue*,
                 std::unique_ptr<flutter::EventSink<EncodableValue>>&& sink)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            sink_ = std::move(sink);
            SendSnapshot();
            return nullptr;
          },
          [this](const EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            sink_ = nullptr;
            return nullptr;
          }));

  commands_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "wheels_of_steel/commands",
      &flutter::StandardMethodCodec::GetInstance());
  commands_->SetMethodCallHandler(
      [this, window](const flutter::MethodCall<EncodableValue>& call,
                     std::unique_ptr<MethodResult> result) {
        const std::string& name = call.method_name();
        const auto* text =
            call.arguments() ? std::get_if<std::string>(call.arguments()) : nullptr;
        if (name == "select") {
          media_->Select(text ? *text : "");
          result->Success();
          return;
        }
        if (name != "start" && name != "play" && name != "pause" && name != "next" &&
            name != "previous" && name != "seek") {
          result->NotImplemented();
          return;
        }
        int64_t value = 0;
        if (call.arguments() &&
            (std::holds_alternative<int32_t>(*call.arguments()) ||
             std::holds_alternative<int64_t>(*call.arguments()))) {
          value = call.arguments()->LongValue();
        }
        std::shared_ptr<MethodResult> shared = std::move(result);
        auto finish = [this, window, shared](bool ok) {
          {
            std::lock_guard<std::mutex> lock(media_mutex_);
            finished_.emplace_back(shared, ok);
          }
          ::PostMessage(window, kMediaMessage, 0, 0);
        };
        if (name == "start") {
          media_->Start(text ? *text : "", finish);
        } else {
          media_->Command(name, value, finish);
        }
      });
}

void FlutterWindow::DeliverMedia() {
  std::vector<std::pair<std::shared_ptr<MethodResult>, bool>> finished;
  bool changed;
  {
    std::lock_guard<std::mutex> lock(media_mutex_);
    finished.swap(finished_);
    changed = snapshot_changed_;
    snapshot_changed_ = false;
  }
  for (auto& [result, ok] : finished) {
    if (ok) {
      result->Success();
    } else {
      result->Error("refused", "The music app did not accept that.");
    }
  }
  if (changed) {
    SendSnapshot();
  }
}

void FlutterWindow::SendSnapshot() {
  if (!sink_) {
    return;
  }
  MediaSnapshot snapshot;
  {
    std::lock_guard<std::mutex> lock(media_mutex_);
    snapshot = snapshot_;
  }
  if (!snapshot.available) {
    sink_->Error("unavailable", "Windows can't share what is playing.");
    return;
  }
  EncodableMap map{{EncodableValue("access"), EncodableValue(true)}};
  flutter::EncodableList sources;
  for (const MediaSource& source : snapshot.sources) {
    sources.push_back(EncodableValue(
        EncodableMap{{EncodableValue("id"), EncodableValue(source.id)},
                     {EncodableValue("name"), EncodableValue(source.name)}}));
  }
  map[EncodableValue("sources")] = EncodableValue(sources);
  if (snapshot.track) {
    map[EncodableValue("track")] = ToEncodable(*snapshot.track);
  }
  sink_->Success(EncodableValue(map));
}

void FlutterWindow::StartBeat() {
  const HWND window = GetHandle();
  beat_events_ = std::make_unique<flutter::EventChannel<EncodableValue>>(
      flutter_controller_->engine()->messenger(), "wheels_of_steel/beat",
      &flutter::StandardMethodCodec::GetInstance());
  beat_events_->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<EncodableValue>>(
          [this, window](const EncodableValue*,
                         std::unique_ptr<flutter::EventSink<EncodableValue>>&& sink)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            beat_sink_ = std::move(sink);
            beat_ = std::make_unique<SystemBeat>([this, window](const BeatSample& sample) {
              {
                std::lock_guard<std::mutex> lock(beat_mutex_);
                beats_.push_back(sample);
              }
              ::PostMessage(window, kBeatMessage, 0, 0);
            });
            return nullptr;
          },
          [this](const EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            beat_ = nullptr;
            beat_sink_ = nullptr;
            return nullptr;
          }));
}

void FlutterWindow::DeliverBeats() {
  std::vector<BeatSample> beats;
  {
    std::lock_guard<std::mutex> lock(beat_mutex_);
    beats.swap(beats_);
  }
  for (const BeatSample& b : beats) {
    if (beat_sink_) {
      beat_sink_->Success(EncodableValue(std::vector<double>{b.seconds, b.bass, b.level}));
    }
  }
}

void FlutterWindow::OnDestroy() {
  beat_ = nullptr;
  beat_sink_ = nullptr;
  beat_events_ = nullptr;
  // Stop the media thread before anything it reports to goes away.
  media_ = nullptr;
  {
    std::lock_guard<std::mutex> lock(media_mutex_);
    finished_.clear();
  }
  sink_ = nullptr;
  events_ = nullptr;
  commands_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case kBeatMessage:
      DeliverBeats();
      return 0;
    case kMediaMessage:
      DeliverMedia();
      return 0;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
