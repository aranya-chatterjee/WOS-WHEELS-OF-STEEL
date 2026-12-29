#include "system_beat.h"

#include <windows.h>

#include <audioclient.h>
#include <mmdeviceapi.h>
#include <winrt/base.h>

#include <chrono>
#include <cmath>
#include <cstdint>
#include <memory>
#include <string>

namespace {

using namespace std::chrono_literals;

// Sound arrives in whatever layout the device uses: nearly always float.
enum class Layout { kFloat, kInt16, kUnknown };

Layout LayoutOf(const WAVEFORMATEX& format) {
  WORD tag = format.wFormatTag;
  if (tag == WAVE_FORMAT_EXTENSIBLE) {
    // The first field of the sub-format is the plain format tag.
    tag = static_cast<WORD>(
        reinterpret_cast<const WAVEFORMATEXTENSIBLE&>(format).SubFormat.Data1);
  }
  if (tag == WAVE_FORMAT_IEEE_FLOAT && format.wBitsPerSample == 32) return Layout::kFloat;
  if (tag == WAVE_FORMAT_PCM && format.wBitsPerSample == 16) return Layout::kInt16;
  return Layout::kUnknown;
}

struct CoTaskMem {
  template <typename T>
  void operator()(T* p) const {
    ::CoTaskMemFree(p);
  }
};

std::wstring IdOf(IMMDevice* device) {
  LPWSTR raw = nullptr;
  winrt::check_hresult(device->GetId(&raw));
  std::unique_ptr<wchar_t, CoTaskMem> id(raw);
  return id.get();
}

}  // namespace

BassMeter::BassMeter(double sample_rate)
    : rate_(sample_rate),
      smoothing_(1 - std::exp(-2 * 3.14159265358979 * 150 / sample_rate)),
      slice_(static_cast<int>(sample_rate / 50)) {}

bool BassMeter::Add(float sample, BeatSample* out) {
  // Three gentle low-pass filters in a row leave little above the bass.
  double value = sample;
  for (double& low : low_) {
    low += (value - low) * smoothing_;
    value = low;
  }
  bass_sum_ += value * value;
  level_sum_ += static_cast<double>(sample) * sample;
  if (++count_ < slice_) return false;
  out->seconds = count_ / rate_;
  out->bass = std::sqrt(bass_sum_ / count_);
  out->level = std::sqrt(level_sum_ / count_);
  bass_sum_ = level_sum_ = 0;
  count_ = 0;
  return true;
}

SystemBeat::SystemBeat(std::function<void(const BeatSample&)> on_sample)
    : on_sample_(std::move(on_sample)), thread_([this] { Run(); }) {}

SystemBeat::~SystemBeat() {
  stop_ = true;
  thread_.join();
}

void SystemBeat::Run() {
  winrt::init_apartment();
  while (!stop_) {
    try {
      Listen();
    } catch (winrt::hresult_error const&) {
      // No speakers, or they were unplugged. Try again in a moment.
    }
    for (int i = 0; i < 10 && !stop_; ++i) std::this_thread::sleep_for(100ms);
  }
  winrt::uninit_apartment();
}

void SystemBeat::Listen() {
  auto devices = winrt::create_instance<IMMDeviceEnumerator>(__uuidof(MMDeviceEnumerator));
  winrt::com_ptr<IMMDevice> device;
  winrt::check_hresult(
      devices->GetDefaultAudioEndpoint(eRender, eMultimedia, device.put()));
  const std::wstring id = IdOf(device.get());

  winrt::com_ptr<IAudioClient> client;
  winrt::check_hresult(device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr,
                                        client.put_void()));
  WAVEFORMATEX* raw_format = nullptr;
  winrt::check_hresult(client->GetMixFormat(&raw_format));
  std::unique_ptr<WAVEFORMATEX, CoTaskMem> format(raw_format);
  const Layout layout = LayoutOf(*format);
  if (layout == Layout::kUnknown) winrt::throw_hresult(AUDCLNT_E_UNSUPPORTED_FORMAT);

  constexpr REFERENCE_TIME kBuffer = 2000000;  // 200 ms, in 100 ns units.
  winrt::check_hresult(client->Initialize(AUDCLNT_SHAREMODE_SHARED,
                                          AUDCLNT_STREAMFLAGS_LOOPBACK, kBuffer, 0,
                                          format.get(), nullptr));
  winrt::com_ptr<IAudioCaptureClient> capture;
  winrt::check_hresult(client->GetService(__uuidof(IAudioCaptureClient), capture.put_void()));
  winrt::check_hresult(client->Start());

  BassMeter meter(format->nSamplesPerSec);
  const int channels = format->nChannels;
  auto checked = std::chrono::steady_clock::now();
  while (!stop_) {
    std::this_thread::sleep_for(8ms);
    UINT32 waiting = 0;
    winrt::check_hresult(capture->GetNextPacketSize(&waiting));
    while (waiting > 0) {
      BYTE* data = nullptr;
      UINT32 frames = 0;
      DWORD flags = 0;
      winrt::check_hresult(capture->GetBuffer(&data, &frames, &flags, nullptr, nullptr));
      const bool silent = (flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0;
      for (UINT32 i = 0; i < frames; ++i) {
        float mixed = 0;
        for (int c = 0; !silent && c < channels; ++c) {
          const size_t at = static_cast<size_t>(i) * channels + c;
          mixed += layout == Layout::kFloat
                       ? reinterpret_cast<const float*>(data)[at]
                       : reinterpret_cast<const int16_t*>(data)[at] / 32768.0f;
        }
        BeatSample sample;
        if (meter.Add(mixed / channels, &sample)) on_sample_(sample);
      }
      winrt::check_hresult(capture->ReleaseBuffer(frames));
      winrt::check_hresult(capture->GetNextPacketSize(&waiting));
    }
    // Follow the music when headphones are plugged in.
    if (std::chrono::steady_clock::now() - checked > 2s) {
      checked = std::chrono::steady_clock::now();
      winrt::com_ptr<IMMDevice> now;
      winrt::check_hresult(devices->GetDefaultAudioEndpoint(eRender, eMultimedia, now.put()));
      if (IdOf(now.get()) != id) return;
    }
  }
}
