#ifndef RUNNER_SYSTEM_BEAT_H_
#define RUNNER_SYSTEM_BEAT_H_

#include <atomic>
#include <functional>
#include <thread>

struct BeatSample {
  double seconds = 0;
  double bass = 0;
  double level = 0;
};

// Boils sound down to how loud the bass is, and how loud everything is, about
// fifty times a second.
class BassMeter {
 public:
  explicit BassMeter(double sample_rate);

  // Returns true when a slice is complete and |out| has been filled in.
  bool Add(float sample, BeatSample* out);

 private:
  double rate_;
  double smoothing_;
  int slice_;
  double low_[3] = {0, 0, 0};
  double bass_sum_ = 0;
  double level_sum_ = 0;
  int count_ = 0;
};

// Measures what the PC is playing. It listens to the speaker output, never a
// microphone, and keeps no sound. |on_sample| runs on a private thread.
class SystemBeat {
 public:
  explicit SystemBeat(std::function<void(const BeatSample&)> on_sample);
  ~SystemBeat();

  SystemBeat(const SystemBeat&) = delete;
  SystemBeat& operator=(const SystemBeat&) = delete;

 private:
  void Run();
  // Listens to the current output device until it changes, fails or we stop.
  void Listen();

  std::function<void(const BeatSample&)> on_sample_;
  std::atomic<bool> stop_{false};
  std::thread thread_;
};

#endif  // RUNNER_SYSTEM_BEAT_H_
