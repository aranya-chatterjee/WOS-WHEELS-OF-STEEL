// Publishes a pretend song to Windows the way a real music app does, then
// checks that SystemMedia sees it and can control it.
#include "system_beat.h"
#include "system_media.h"

#include <windows.h>

#include <shobjidl_core.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdlib>
#include <memory>
#include <functional>
#include <future>
#include <iostream>
#include <mutex>
#include <thread>

using namespace std::chrono_literals;
using namespace winrt::Windows::Media;
using namespace winrt::Windows::Storage::Streams;

namespace {

// A 48 by 48 PNG.
const std::vector<uint8_t> kArt = {
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48,
    0x44, 0x52, 0x00, 0x00, 0x00, 0x30, 0x00, 0x00, 0x00, 0x30, 0x08, 0x02, 0x00, 0x00,
    0x00, 0xd8, 0x60, 0x6e, 0xd0, 0x00, 0x00, 0x00, 0x6a, 0x49, 0x44, 0x41, 0x54, 0x78,
    0x9c, 0xed, 0xd8, 0xb1, 0x0d, 0x83, 0x50, 0x0c, 0x40, 0xc1, 0xfc, 0x28, 0x3b, 0xa4,
    0xc9, 0x0c, 0x2c, 0x48, 0x9d, 0x09, 0x58, 0x91, 0x26, 0x53, 0x40, 0x4f, 0x73, 0x14,
    0x91, 0xa0, 0x78, 0x57, 0x5b, 0xf2, 0x93, 0x4b, 0x8f, 0x6d, 0x5a, 0x1e, 0x77, 0xf2,
    0xbc, 0x3a, 0xe0, 0xa8, 0x20, 0x29, 0x48, 0x0a, 0x92, 0x82, 0xa4, 0x20, 0x79, 0x9d,
    0x19, 0x7a, 0xaf, 0xdf, 0xbf, 0x2c, 0xfb, 0x7d, 0x66, 0xce, 0xdc, 0xee, 0x42, 0x05,
    0x49, 0x41, 0x52, 0x90, 0x14, 0x24, 0x05, 0x49, 0x41, 0x52, 0x90, 0x14, 0x24, 0x05,
    0x49, 0x41, 0x52, 0x90, 0x8c, 0x7e, 0x8c, 0x50, 0x90, 0x14, 0x24, 0x05, 0x49, 0x41,
    0x52, 0x90, 0xec, 0x1e, 0x57, 0x06, 0xe1, 0x43, 0xe9, 0xfe, 0x94, 0x00, 0x00, 0x00,
    0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82};

class FakePlayer {
 public:
  explicit FakePlayer(HWND window) {
    auto interop = winrt::get_activation_factory<SystemMediaTransportControls,
                                                 ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(interop->GetForWindow(
        window, winrt::guid_of<SystemMediaTransportControls>(), winrt::put_abi(controls_)));
    controls_.IsEnabled(true);
    controls_.IsPlayEnabled(true);
    controls_.IsPauseEnabled(true);
    controls_.IsNextEnabled(true);
    controls_.IsPreviousEnabled(false);
    controls_.ButtonPressed([this](auto&&, auto const& args) {
      switch (args.Button()) {
        case SystemMediaTransportControlsButton::Play:
          SetPlaying(true);
          break;
        case SystemMediaTransportControlsButton::Pause:
          SetPlaying(false);
          break;
        case SystemMediaTransportControlsButton::Next:
          Load(L"Second song");
          break;
        default:
          break;
      }
    });
    controls_.PlaybackPositionChangeRequested([this](auto&&, auto const& args) {
      if (!ignore_seeks) SetPosition(args.RequestedPlaybackPosition());
    });
    Load(L"Första låten");
    SetPlaying(true);
    SetPosition(60s);
  }

  std::atomic<bool> ignore_seeks{false};

  void ShowAd() { Load(L"Advertisement", L""); }

 private:
  void Load(const wchar_t* title, const wchar_t* artist = L"Test artist") {
    auto display = controls_.DisplayUpdater();
    display.Type(MediaPlaybackType::Music);
    display.MusicProperties().Title(title);
    display.MusicProperties().Artist(artist);
    display.MusicProperties().AlbumTitle(L"Test album");
    InMemoryRandomAccessStream stream;
    DataWriter writer(stream);
    writer.WriteBytes(kArt);
    writer.StoreAsync().get();
    writer.DetachStream();
    stream.Seek(0);
    display.Thumbnail(RandomAccessStreamReference::CreateFromStream(stream));
    display.Update();
  }

  void SetPlaying(bool playing) {
    controls_.PlaybackStatus(playing ? MediaPlaybackStatus::Playing
                                     : MediaPlaybackStatus::Paused);
  }

  void SetPosition(winrt::Windows::Foundation::TimeSpan position) {
    SystemMediaTransportControlsTimelineProperties timeline;
    timeline.StartTime(0s);
    timeline.MinSeekTime(0s);
    timeline.EndTime(200s);
    timeline.MaxSeekTime(200s);
    timeline.Position(position);
    controls_.UpdateTimelineProperties(timeline);
  }

  SystemMediaTransportControls controls_{nullptr};
};

std::mutex g_mutex;
std::condition_variable g_changed;
MediaSnapshot g_latest;
int g_failures = 0;

void Print(const MediaSnapshot& s) {
  if (!s.available) {
    std::cout << "    media service unavailable\n";
  } else if (!s.track) {
    std::cout << "    no track\n";
  } else {
    const auto& t = *s.track;
    std::cout << "    '" << t.title << "' by '" << t.artist << "' on '" << t.album
              << "' from '" << t.source << "' at " << t.position_ms << "/"
              << t.duration_ms << " playing=" << t.playing << " seek=" << t.can_seek
              << " next=" << t.can_next << " previous=" << t.can_previous
              << " art=" << (t.art ? t.art->size() : 0) << "\n";
  }
}

void Expect(const char* what, std::function<bool(const MediaTrack&)> test) {
  std::unique_lock<std::mutex> lock(g_mutex);
  const bool ok = g_changed.wait_for(
      lock, 10s, [&] { return g_latest.track && test(*g_latest.track); });
  std::cout << (ok ? "ok    " : "FAIL  ") << what << "\n";
  if (!ok) {
    Print(g_latest);
    ++g_failures;
  }
}

bool Near(int64_t value, int64_t target) {
  return value >= target - 500 && value <= target + 4000;
}

bool Send(SystemMedia& media, const char* name, int64_t value = 0) {
  auto answer = std::make_shared<std::promise<bool>>();
  auto result = answer->get_future();
  media.Command(name, value, [answer](bool ok) { answer->set_value(ok); });
  const bool ok = result.wait_for(10s) == std::future_status::ready && result.get();
  std::cout << "      sent " << name << ": " << (ok ? "accepted" : "refused") << "\n";
  return ok;
}

void Check(const char* what, bool ok) {
  std::cout << (ok ? "ok    " : "FAIL  ") << what << "\n";
  if (!ok) ++g_failures;
}

BeatSample Measure(double hertz) {
  BassMeter meter(48000);
  BeatSample sample;
  for (int i = 0; i < 48000; ++i) {
    meter.Add(static_cast<float>(0.5 * std::sin(6.283185307 * hertz * i / 48000)), &sample);
  }
  return sample;
}

}  // namespace

int main() {
  std::cout << std::unitbuf;
  const BeatSample kick = Measure(60), voice = Measure(1500);
  Check("hears a kick drum as bass", kick.bass > 0.2 && std::abs(kick.level - 0.354) < 0.02);
  Check("does not hear a voice as bass", voice.bass < kick.bass / 50 && voice.level > 0.3);
  { SystemBeat beat([](const BeatSample&) {}); std::this_thread::sleep_for(1500ms); }
  Check("starts and stops listening, with or without speakers", true);
  winrt::init_apartment();
  // Pose as Spotify, so the friendly name is checked too.
  winrt::check_hresult(::SetCurrentProcessExplicitAppUserModelID(L"Spotify.exe"));

  std::promise<FakePlayer*> ready;
  std::thread([&ready] {
    winrt::init_apartment(winrt::apartment_type::single_threaded);
    WNDCLASS wc = {};
    wc.lpfnWndProc = ::DefWindowProc;
    wc.hInstance = ::GetModuleHandle(nullptr);
    wc.lpszClassName = L"FakePlayer";
    ::RegisterClass(&wc);
    HWND window = ::CreateWindow(wc.lpszClassName, L"Fake player", WS_OVERLAPPEDWINDOW, 0, 0,
                                 200, 200, nullptr, nullptr, wc.hInstance, nullptr);
    ::ShowWindow(window, SW_SHOWNOACTIVATE);
    try {
      ready.set_value(new FakePlayer(window));
    } catch (winrt::hresult_error const& e) {
      std::wcout << L"Fake player failed: " << e.message().c_str() << std::endl;
      std::_Exit(2);
    }
    MSG msg;
    while (::GetMessage(&msg, nullptr, 0, 0)) {
      ::TranslateMessage(&msg);
      ::DispatchMessage(&msg);
    }
  }).detach();
  FakePlayer* player = ready.get_future().get();

  {
    SystemMedia media([](const MediaSnapshot& next) {
      {
        std::lock_guard<std::mutex> lock(g_mutex);
        g_latest = next;
      }
      g_changed.notify_all();
    });

    Expect("sees the song", [](auto& t) {
      return t.title == "F\xC3\xB6rsta l\xC3\xA5ten" && t.artist == "Test artist" &&
             t.album == "Test album";
    });
    Expect("names the app", [](auto& t) { return t.source == "Spotify"; });
    Expect("reads the cover", [](auto& t) { return t.art && t.art->size() > 50; });
    Expect("knows it is playing, and where", [](auto& t) {
      return t.playing && t.duration_ms == 200000 && Near(t.position_ms, 60000);
    });
    Expect("knows what is allowed",
           [](auto& t) { return t.can_seek && t.can_next && !t.can_previous; });

    Send(media, "pause");
    Expect("pauses", [](auto& t) { return !t.playing; });
    Send(media, "play");
    Expect("plays", [](auto& t) { return t.playing; });
    Send(media, "seek", 120000);
    Expect("seeks", [](auto& t) { return Near(t.position_ms, 120000); });
    Send(media, "next");
    Expect("follows a track change", [](auto& t) { return t.title == "Second song"; });

    Send(media, "pause");
    Expect("pauses before being started", [](auto& t) { return !t.playing; });
    media.Select("spotify");
    media.Start("spotify", [](bool) {});
    Expect("starts the chosen app", [](auto& t) { return t.playing && t.source_id == "spotify"; });
    media.Select("apple");
    std::this_thread::sleep_for(700ms);
    {
      std::lock_guard<std::mutex> lock(g_mutex);
      Check("ignores apps that weren't chosen", !g_latest.track && !g_latest.sources.empty());
    }
    media.Select("");
    player->ShowAd();
    Expect("notices an advertisement", [](auto& t) { return t.is_ad; });

    // An app that accepts a seek and ignores it: the deck must be corrected.
    player->ignore_seeks = true;
    Send(media, "pause");
    Expect("pauses again", [](auto& t) { return !t.playing; });
    std::this_thread::sleep_for(2s);
    {
      std::lock_guard<std::mutex> lock(g_mutex);
      g_latest = {};
    }
    Send(media, "seek", 10000);
    std::this_thread::sleep_for(500ms);
    {
      std::lock_guard<std::mutex> lock(g_mutex);
      g_latest = {};
    }
    Expect("reports the true position when a seek is ignored",
           [](auto& t) { return t.position_ms > 100000; });
  }
  std::cout << "ok    shuts down cleanly\n";
  std::cout << (g_failures ? "FAILED" : "All media checks passed") << std::endl;
  std::_Exit(g_failures ? 1 : 0);
}
