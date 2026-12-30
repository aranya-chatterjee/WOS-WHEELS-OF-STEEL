#ifndef RUNNER_SYSTEM_MEDIA_H_
#define RUNNER_SYSTEM_MEDIA_H_

#include <cstdint>
#include <functional>
#include <memory>
#include <optional>
#include <string>
#include <vector>

struct MediaTrack {
  std::string title;
  std::string artist;
  std::string album;
  std::string source;
  std::shared_ptr<const std::vector<uint8_t>> art;  // Encoded image, or null.
  int64_t position_ms = 0;
  int64_t duration_ms = 0;
  double speed = 1;
  bool playing = false;
  bool is_ad = false;
  std::string source_id;
  bool can_seek = false;
  bool can_next = false;
  bool can_previous = false;
};

struct MediaSource {
  std::string id;
  std::string name;
};

struct MediaSnapshot {
  // False if this version of Windows can't share what is playing.
  bool available = true;
  std::optional<MediaTrack> track;
  std::vector<MediaSource> sources;  // Music apps we can start.
};

// Follows and controls whichever app is playing, through the same Windows
// service that powers the media keys and volume flyout.
//
// All Windows calls happen on a private thread, because some of them block
// until the music app answers. Both callbacks run on that thread.
class SystemMedia {
 public:
  explicit SystemMedia(std::function<void(const MediaSnapshot&)> on_change);
  ~SystemMedia();

  SystemMedia(const SystemMedia&) = delete;
  SystemMedia& operator=(const SystemMedia&) = delete;

  // Only follow this app from now on, or any app if |source| is empty.
  void Select(std::string source);

  // Gets the app playing, opening it if need be. Call Select first.
  void Start(std::string source, std::function<void(bool)> done);

  // |name| is play, pause, next, previous or seek; |value| is milliseconds.
  void Command(std::string name, int64_t value, std::function<void(bool)> done);

 private:
  class Worker;
  std::unique_ptr<Worker> worker_;
};

#endif  // RUNNER_SYSTEM_MEDIA_H_
