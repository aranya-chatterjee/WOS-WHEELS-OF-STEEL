#include "system_media.h"

#include <windows.h>

#include <shellapi.h>
#include <shlwapi.h>

#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Storage.Streams.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <deque>
#include <mutex>
#include <thread>
#include <utility>

namespace {

using namespace std::chrono_literals;
using namespace winrt::Windows::Media::Control;
using winrt::Windows::Foundation::AsyncStatus;
using winrt::Windows::Foundation::TimeSpan;
using winrt::Windows::Storage::Streams::DataReader;
using Session = GlobalSystemMediaTransportControlsSession;
using Manager = GlobalSystemMediaTransportControlsSessionManager;
using Status = GlobalSystemMediaTransportControlsSessionPlaybackStatus;

constexpr uint64_t kMaxArtBytes = 8 * 1024 * 1024;

// Waits for an app to answer, but never forever: a frozen player must not
// freeze us. Throws on timeout or failure.
template <typename Operation>
auto Finish(Operation const& operation) {
  if (operation.wait_for(2s) != AsyncStatus::Completed) {
    operation.Cancel();
    throw winrt::hresult_error(HRESULT_FROM_WIN32(ERROR_TIMEOUT));
  }
  return operation.GetResults();
}

int64_t Milliseconds(TimeSpan span) {
  return std::chrono::duration_cast<std::chrono::milliseconds>(span).count();
}

bool Contains(const std::wstring& text, const wchar_t* part) {
  return text.find(part) != std::wstring::npos;
}

struct App {
  std::string id;  // Empty for apps we don't know how to start.
  std::wstring name;
  bool dedicated;  // A music app, rather than a browser or video player.
};

App IdentifyApp(const winrt::hstring& id) {
  std::wstring lower(id);
  std::transform(lower.begin(), lower.end(), lower.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(towlower(c)); });
  if (Contains(lower, L"spotify")) return {"spotify", L"Spotify", true};
  if (Contains(lower, L"applemusic")) return {"apple", L"Apple Music", true};
  // YouTube Music installed as an app from Chrome or Edge.
  if (Contains(lower, L"cinhimbnkkaeohfgghhklpknlkffjgod") ||
      Contains(lower, L"music.youtube")) {
    return {"youtube", L"YouTube Music", true};
  }
  if (Contains(lower, L"msedge")) return {"browser", L"Edge", false};
  if (Contains(lower, L"chrome")) return {"browser", L"Chrome", false};
  if (Contains(lower, L"firefox") || lower == L"308046b0af4a39cb") {
    return {"browser", L"Firefox", false};
  }
  if (Contains(lower, L"brave")) return {"browser", L"Brave", false};
  if (Contains(lower, L"opera")) return {"browser", L"Opera", false};
  try {
    auto info = winrt::Windows::ApplicationModel::AppInfo::GetFromAppUserModelId(id);
    std::wstring name(info.DisplayInfo().DisplayName());
    if (!name.empty()) return {"", name, false};
  } catch (winrt::hresult_error const&) {
    // Not a Store app, or an older Windows 10.
  }
  std::wstring name(id);
  if (lower.size() > 4 && lower.compare(lower.size() - 4, 4, L".exe") == 0) {
    name.resize(name.size() - 4);
  }
  return {"", name.empty() ? L"another app" : name, false};
}

struct Launcher {
  const char* id;
  const char* name;
  const wchar_t* address;
};

// Apple Music has no web address of its own, so it is opened by its app id.
constexpr Launcher kLaunchers[] = {
    {"spotify", "Spotify", L"spotify:"},
    {"apple", "Apple Music",
     L"shell:AppsFolder\\AppleInc.AppleMusicWin_nzyj5cx40ttqa!App"},
    {"youtube", "YouTube Music", L"https://music.youtube.com"},
};

bool IsInstalled(const Launcher& app) {
  const std::string id = app.id;
  if (id == "spotify") {
    DWORD size = 0;
    return ::AssocQueryStringW(ASSOCF_IS_PROTOCOL, ASSOCSTR_COMMAND, L"spotify", nullptr,
                               nullptr, &size) == S_FALSE;
  }
  if (id == "apple") {
    try {
      return winrt::Windows::ApplicationModel::AppInfo::GetFromAppUserModelId(
                 L"AppleInc.AppleMusicWin_nzyj5cx40ttqa!App") != nullptr;
    } catch (winrt::hresult_error const&) {
      return false;
    }
  }
  return true;  // Only needs a browser.
}

std::vector<MediaSource> InstalledSources() {
  std::vector<MediaSource> found;
  for (const Launcher& app : kLaunchers) {
    if (IsInstalled(app)) found.push_back({app.id, app.name});
  }
  return found;
}

// YouTube Music usually runs in a browser, which is all Windows can tell us.
bool Matches(const App& app, const std::string& source) {
  return source.empty() || app.id == source ||
         (source == "youtube" && app.id == "browser");
}

std::shared_ptr<const std::vector<uint8_t>> ReadArt(
    GlobalSystemMediaTransportControlsSessionMediaProperties const& media) {
  try {
    auto thumbnail = media.Thumbnail();
    if (!thumbnail) return nullptr;
    auto stream = Finish(thumbnail.OpenReadAsync());
    const uint64_t size = stream.Size();
    if (size == 0 || size > kMaxArtBytes) return nullptr;
    DataReader reader(stream);
    const uint32_t loaded = Finish(reader.LoadAsync(static_cast<uint32_t>(size)));
    auto bytes = std::make_shared<std::vector<uint8_t>>(loaded);
    reader.ReadBytes(*bytes);
    return bytes;
  } catch (winrt::hresult_error const&) {
    return nullptr;  // The deck shows its printed label instead.
  }
}

struct Request {
  std::string name;
  int64_t value;
  std::function<void(bool)> done;
};

// Shared with Windows' event handlers, which can still be running on their own
// threads while the worker shuts down.
struct Signals {
  std::mutex mutex;
  std::condition_variable wake;
  bool stop = false;
  bool sessions_changed = true;
  std::string selected;
  std::string starting;  // Press play once this app turns up.
  std::chrono::steady_clock::time_point give_up;
  // When to press the keyboard's play key instead, for players that stay
  // unknown to Windows until they have played something. Zero once done.
  std::chrono::steady_clock::time_point nudge;
  bool changed = false;
  std::deque<Request> requests;

  void Raise(bool Signals::*flag) {
    {
      std::lock_guard<std::mutex> lock(mutex);
      this->*flag = true;
    }
    wake.notify_one();
  }
};

struct Player {
  Session session{nullptr};
  winrt::hstring id;
  App app;
  std::shared_ptr<std::atomic<bool>> media_changed =
      std::make_shared<std::atomic<bool>>(true);
  Session::MediaPropertiesChanged_revoker on_media;
  Session::PlaybackInfoChanged_revoker on_playback;
  Session::TimelinePropertiesChanged_revoker on_timeline;

  // Last known details, refreshed only when the app says they changed.
  std::wstring title, artist, album;
  std::shared_ptr<const std::vector<uint8_t>> art;
  int art_retries = 0;
  bool playing = false;
};

}  // namespace

class SystemMedia::Worker {
 public:
  explicit Worker(std::function<void(const MediaSnapshot&)> on_change)
      : on_change_(std::move(on_change)), thread_([this] { Run(); }) {}

  ~Worker() {
    signals_->Raise(&Signals::stop);
    thread_.join();
  }

  void Select(std::string source) {
    {
      std::lock_guard<std::mutex> lock(signals_->mutex);
      signals_->selected = std::move(source);
      signals_->starting.clear();
      signals_->changed = true;
    }
    signals_->wake.notify_one();
  }

  void WaitFor(std::string source) {
    {
      std::lock_guard<std::mutex> lock(signals_->mutex);
      signals_->starting = std::move(source);
      signals_->give_up = std::chrono::steady_clock::now() + 25s;
      signals_->nudge = std::chrono::steady_clock::now() + 7s;
      signals_->changed = true;
    }
    signals_->wake.notify_one();
  }

  void Add(Request request) {
    {
      std::lock_guard<std::mutex> lock(signals_->mutex);
      signals_->requests.push_back(std::move(request));
    }
    signals_->wake.notify_one();
  }

 private:
  void Run() {
    winrt::init_apartment();
    try {
      manager_ = Finish(Manager::RequestAsync());
      on_sessions_ = manager_.SessionsChanged(
          winrt::auto_revoke, [signals = signals_](auto&&, auto&&) {
            signals->Raise(&Signals::sessions_changed);
          });
    } catch (winrt::hresult_error const&) {
      manager_ = nullptr;
      MediaSnapshot none;
      none.available = false;
      on_change_(none);
    }
    Loop();
    players_.clear();
    on_sessions_.revoke();
    manager_ = nullptr;
    winrt::uninit_apartment();
  }

  void Loop() {
    sources_ = InstalledSources();
    for (;;) {
      std::deque<Request> requests;
      bool sessions = false;
      {
        std::unique_lock<std::mutex> lock(signals_->mutex);
        auto ready = [this] {
          return signals_->stop || signals_->sessions_changed ||
                 signals_->changed || !signals_->requests.empty();
        };
        if (recheck_) {
          if (!signals_->wake.wait_until(lock, *recheck_, ready)) recheck_.reset();
        } else {
          signals_->wake.wait(lock, ready);
        }
        if (signals_->stop) return;
        sessions = std::exchange(signals_->sessions_changed, false);
        signals_->changed = false;
        requests.swap(signals_->requests);
        selected_ = signals_->selected;
        if (std::chrono::steady_clock::now() > signals_->give_up) signals_->starting.clear();
        starting_ = signals_->starting;
        nudge_ = signals_->nudge;
      }
      if (sessions) FindPlayers();
      if (!starting_.empty()) {
        PressPlay();
        Nudge();
      }
      for (auto& request : requests) {
        request.done(Perform(request.name, request.value));
      }
      if (manager_) Publish();
    }
  }

  void FindPlayers() {
    current_ = nullptr;
    players_.clear();
    if (!manager_) return;
    try {
      for (auto const& session : manager_.GetSessions()) {
        auto player = std::make_unique<Player>();
        player->session = session;
        player->id = session.SourceAppUserModelId();
        player->app = IdentifyApp(player->id);
        auto changed = [signals = signals_](auto&&, auto&&) {
          signals->Raise(&Signals::changed);
        };
        player->on_media = session.MediaPropertiesChanged(
            winrt::auto_revoke,
            [signals = signals_, flag = player->media_changed](auto&&, auto&&) {
              *flag = true;
              signals->Raise(&Signals::changed);
            });
        player->on_playback = session.PlaybackInfoChanged(winrt::auto_revoke, changed);
        player->on_timeline =
            session.TimelinePropertiesChanged(winrt::auto_revoke, changed);
        players_.push_back(std::move(player));
      }
    } catch (winrt::hresult_error const&) {
      // An app closed while we were looking. Windows reports the new list.
    }
  }

  // Plays the app we are starting, once it has something to play.
  void PressPlay() {
    for (auto const& player : players_) {
      if (!Matches(player->app, starting_)) continue;
      try {
        const auto info = player->session.GetPlaybackInfo();
        if (info.PlaybackStatus() != Status::Playing) {
          if (!info.Controls().IsPlayEnabled()) continue;
          Finish(player->session.TryPlayAsync());
        }
        std::lock_guard<std::mutex> lock(signals_->mutex);
        signals_->starting.clear();
        return;
      } catch (winrt::hresult_error const&) {
        // Not ready yet. We are woken again when it changes.
      }
    }
  }

  void Nudge() {
    // A web page has to be clicked first, so the key can't help there.
    if (nudge_ == std::chrono::steady_clock::time_point{} || starting_ == "youtube") return;
    if (std::chrono::steady_clock::now() < nudge_) {
      if (!recheck_ || *recheck_ > nudge_) recheck_ = nudge_;
      return;
    }
    {
      std::lock_guard<std::mutex> lock(signals_->mutex);
      signals_->nudge = {};
      if (signals_->starting.empty()) return;  // It started by itself.
    }
    // The key goes to whichever player is active, so never press it while
    // something is playing: that would pause it.
    for (auto const& player : players_) {
      if (player->playing) return;
    }
    INPUT keys[2] = {};
    keys[0].type = keys[1].type = INPUT_KEYBOARD;
    keys[0].ki.wVk = keys[1].ki.wVk = VK_MEDIA_PLAY_PAUSE;
    keys[1].ki.dwFlags = KEYEVENTF_KEYUP;
    ::SendInput(2, keys, sizeof(INPUT));
  }

  void Refresh(Player& player) {
    try {
      const auto status = player.session.GetPlaybackInfo().PlaybackStatus();
      // Apps report "changing" between songs; don't lift the needle for that.
      if (status != Status::Changing) player.playing = status == Status::Playing;
      if (!player.media_changed->exchange(false)) return;
      auto media = Finish(player.session.TryGetMediaPropertiesAsync());
      player.title = media.Title();
      player.artist = media.Artist();
      player.album = media.AlbumTitle();
      if (player.artist.empty()) player.artist = media.AlbumArtist();
      // Apple Music sends "Artist \u2014 Album" as the artist.
      const auto dash = player.artist.find(L" \u2014 ");
      if (player.app.name == L"Apple Music" && player.album.empty() &&
          dash != std::wstring::npos) {
        player.album = player.artist.substr(dash + 3);
        player.artist.resize(dash);
      }
      player.art = ReadArt(media);
      // Covers can turn up a moment after the title, without another event.
      if (player.art) {
        player.art_retries = 0;
      } else if (player.art_retries < 3) {
        ++player.art_retries;
        *player.media_changed = true;
        recheck_ = std::chrono::steady_clock::now() + 1500ms;
      } else {
        player.art_retries = 0;
      }
    } catch (winrt::hresult_error const&) {
      // Keep what we had; the app tells us when it has something new.
    }
  }

  // Playing beats paused, music apps beat browsers, and otherwise we stay with
  // whatever is already on the deck.
  void Choose() {
    Player* best = nullptr;
    int best_score = -1;
    for (auto const& player : players_) {
      Refresh(*player);
      if (!Matches(player->app, selected_)) continue;
      if (player->title.empty() && player->artist.empty()) continue;
      const int score = (player->playing ? 4 : 0) + (player->app.dedicated ? 2 : 0) +
                        (player->id == current_id_ ? 1 : 0);
      if (score > best_score) {
        best = player.get();
        best_score = score;
      }
    }
    current_ = best;
    if (best) current_id_ = best->id;
  }

  void Publish() {
    Choose();
    MediaSnapshot snapshot;
    snapshot.sources = sources_;
    if (current_) {
      try {
        snapshot.track = Describe(*current_);
      } catch (winrt::hresult_error const&) {
        // The app just closed.
      }
    }
    on_change_(snapshot);
  }

  static MediaTrack Describe(Player const& player) {
    MediaTrack track;
    track.title = winrt::to_string(player.title);
    track.artist = winrt::to_string(player.artist);
    track.album = winrt::to_string(player.album);
    track.source = winrt::to_string(player.app.name);
    track.art = player.art;
    track.playing = player.playing;
    track.source_id = player.app.id == "browser" ? "youtube" : player.app.id;
    // Windows has no flag for advertisements. Spotify gives them no artist but
    // itself, and one of these titles.
    track.is_ad = player.app.id == "spotify" &&
                  (player.artist.empty() || player.artist == L"Spotify") &&
                  (player.title == L"Advertisement" || player.title == L"Spotify" ||
                   player.title == L"Spotify Free");

    const auto info = player.session.GetPlaybackInfo();
    if (const auto rate = info.PlaybackRate(); rate && rate.Value() > 0) {
      track.speed = rate.Value();
    }
    const auto controls = info.Controls();
    track.can_seek = controls.IsPlaybackPositionEnabled();
    track.can_next = controls.IsNextEnabled();
    track.can_previous = controls.IsPreviousEnabled();

    const auto timeline = player.session.GetTimelineProperties();
    track.duration_ms = Milliseconds(timeline.EndTime() - timeline.StartTime());
    track.position_ms = Milliseconds(timeline.Position() - timeline.StartTime());
    // The position was true when the app last reported it, so bring it up to
    // date. Apps that never report one leave the time stamp at zero.
    const auto reported = timeline.LastUpdatedTime();
    if (track.playing && reported.time_since_epoch().count() > 0) {
      const auto age = Milliseconds(winrt::clock::now() - reported);
      if (age > 0) track.position_ms += static_cast<int64_t>(age * track.speed);
    }
    track.position_ms = std::max<int64_t>(track.position_ms, 0);
    if (track.duration_ms > 0) {
      track.position_ms = std::min(track.position_ms, track.duration_ms);
    }
    return track;
  }

  bool Perform(std::string const& name, int64_t value) {
    if (!current_) Choose();
    if (!current_) return false;
    // Some apps accept a command and then ignore it. Look again shortly, so
    // the deck shows what really happened.
    recheck_ = std::chrono::steady_clock::now() + 1500ms;
    try {
      auto const& session = current_->session;
      if (name == "play") return Finish(session.TryPlayAsync());
      if (name == "pause") return Finish(session.TryPauseAsync());
      if (name == "next") return Finish(session.TrySkipNextAsync());
      if (name == "previous") return Finish(session.TrySkipPreviousAsync());
      if (name == "seek") {
        const TimeSpan target =
            session.GetTimelineProperties().StartTime() + std::chrono::milliseconds(value);
        return Finish(session.TryChangePlaybackPositionAsync(target.count()));
      }
    } catch (winrt::hresult_error const&) {
      return false;
    }
    return false;
  }

  std::function<void(const MediaSnapshot&)> on_change_;
  std::shared_ptr<Signals> signals_ = std::make_shared<Signals>();
  Manager manager_{nullptr};
  Manager::SessionsChanged_revoker on_sessions_;
  std::vector<std::unique_ptr<Player>> players_;
  Player* current_ = nullptr;
  std::string selected_;
  std::string starting_;
  std::chrono::steady_clock::time_point nudge_;
  std::vector<MediaSource> sources_;
  winrt::hstring current_id_;
  std::optional<std::chrono::steady_clock::time_point> recheck_;
  std::thread thread_;  // Last, so everything above exists before it starts.
};

SystemMedia::SystemMedia(std::function<void(const MediaSnapshot&)> on_change)
    : worker_(std::make_unique<Worker>(std::move(on_change))) {}

SystemMedia::~SystemMedia() = default;

void SystemMedia::Select(std::string source) { worker_->Select(std::move(source)); }

void SystemMedia::Start(std::string source, std::function<void(bool)> done) {
  for (const Launcher& app : kLaunchers) {
    if (source != app.id) continue;
    // A player that is already open only needs to be told to play.
    worker_->Add({"play", 0, [this, source, address = app.address, done](bool ok) {
                    bool opened = ok;
                    if (!ok) {
                      worker_->WaitFor(source);
                      opened = reinterpret_cast<INT_PTR>(::ShellExecuteW(
                                   nullptr, L"open", address, nullptr, nullptr,
                                   SW_SHOWMINNOACTIVE)) > 32;
                    }
                    done(opened);
                  }});
    return;
  }
  done(false);
}

void SystemMedia::Command(std::string name, int64_t value,
                          std::function<void(bool)> done) {
  worker_->Add({std::move(name), value, std::move(done)});
}
