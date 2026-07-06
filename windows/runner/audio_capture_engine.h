#ifndef RUNNER_AUDIO_CAPTURE_ENGINE_H_
#define RUNNER_AUDIO_CAPTURE_ENGINE_H_

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace soundbridge {

class AudioCaptureEngine {
 public:
  struct Config {
    int sample_rate = 48000;
    int channels = 2;
    int bytes_per_sample = 2;
    int frame_duration_ms = 20;
  };

  using FrameCallback = std::function<void(const std::vector<uint8_t>&)>;

  AudioCaptureEngine();
  ~AudioCaptureEngine();

  AudioCaptureEngine(const AudioCaptureEngine&) = delete;
  AudioCaptureEngine& operator=(const AudioCaptureEngine&) = delete;

  bool Start(FrameCallback callback, std::string* error_message);
  void Stop();

  bool is_running() const { return running_; }
  const Config& config() const { return config_; }

 private:
  void CaptureLoop(FrameCallback callback);
  void SetStartupResult(bool success, std::string error_message = {});

  Config config_;
  std::atomic<bool> running_{false};
  std::thread capture_thread_;
  std::mutex startup_mutex_;
  std::condition_variable startup_cv_;
  bool startup_completed_ = false;
  bool startup_succeeded_ = false;
  std::string startup_error_;
};

}  // namespace soundbridge

#endif  // RUNNER_AUDIO_CAPTURE_ENGINE_H_
