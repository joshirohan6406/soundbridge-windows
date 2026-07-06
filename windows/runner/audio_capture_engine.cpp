#include "audio_capture_engine.h"

#include <Audioclient.h>
#include <Mmdeviceapi.h>
#include <comdef.h>
#include <windows.h>
#include <wrl/client.h>

#include <algorithm>
#include <cstring>

namespace soundbridge {

namespace {

constexpr REFERENCE_TIME kRequestedBufferDuration = 20 * 10000;

std::string FormatHresultMessage(const char* step, HRESULT hr) {
  _com_error error(hr);
  _bstr_t message(error.ErrorMessage());
  return std::string(step) + ": " + static_cast<const char*>(message);
}

}  // namespace

AudioCaptureEngine::AudioCaptureEngine() = default;

AudioCaptureEngine::~AudioCaptureEngine() {
  Stop();
}

bool AudioCaptureEngine::Start(FrameCallback callback,
                               std::string* error_message) {
  if (running_) {
    return true;
  }
  if (!callback) {
    if (error_message != nullptr) {
      *error_message = "Audio capture callback is not set.";
    }
    return false;
  }

  {
    std::lock_guard<std::mutex> lock(startup_mutex_);
    startup_completed_ = false;
    startup_succeeded_ = false;
    startup_error_.clear();
  }

  running_ = true;
  capture_thread_ = std::thread([this, callback = std::move(callback)]() {
    CaptureLoop(callback);
  });

  std::unique_lock<std::mutex> lock(startup_mutex_);
  startup_cv_.wait(lock, [this]() { return startup_completed_; });
  const bool started = startup_succeeded_;
  const std::string startup_error = startup_error_;
  lock.unlock();

  if (!started) {
    running_ = false;
    if (capture_thread_.joinable()) {
      capture_thread_.join();
    }
    if (error_message != nullptr) {
      *error_message = startup_error.empty()
                           ? "Unable to start Windows audio capture."
                           : startup_error;
    }
    return false;
  }

  return true;
}

void AudioCaptureEngine::Stop() {
  if (!running_) {
    if (capture_thread_.joinable()) {
      capture_thread_.join();
    }
    return;
  }

  running_ = false;
  if (capture_thread_.joinable()) {
    capture_thread_.join();
  }
}

void AudioCaptureEngine::CaptureLoop(FrameCallback callback) {
  HRESULT hr = ::CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  const bool did_initialize_com = SUCCEEDED(hr);
  if (FAILED(hr) && hr != RPC_E_CHANGED_MODE) {
    running_ = false;
    SetStartupResult(false, FormatHresultMessage("Failed to initialize COM", hr));
    return;
  }

  Microsoft::WRL::ComPtr<IMMDeviceEnumerator> device_enumerator;
  Microsoft::WRL::ComPtr<IMMDevice> device;
  Microsoft::WRL::ComPtr<IAudioClient> audio_client;
  Microsoft::WRL::ComPtr<IAudioCaptureClient> capture_client;

  WAVEFORMATEX format = {};
  format.wFormatTag = WAVE_FORMAT_PCM;
  format.nChannels = static_cast<WORD>(config_.channels);
  format.nSamplesPerSec = config_.sample_rate;
  format.wBitsPerSample = static_cast<WORD>(config_.bytes_per_sample * 8);
  format.nBlockAlign = static_cast<WORD>(format.nChannels * config_.bytes_per_sample);
  format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign;
  format.cbSize = 0;

  std::vector<uint8_t> pending;
  const size_t target_frame_bytes =
      static_cast<size_t>(config_.sample_rate * config_.channels *
                          config_.bytes_per_sample *
                          config_.frame_duration_ms / 1000);

  auto fail_startup = [this](const char* step, HRESULT result) {
    running_ = false;
    SetStartupResult(false, FormatHresultMessage(step, result));
  };

  do {
    hr = ::CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                            IID_PPV_ARGS(&device_enumerator));
    if (FAILED(hr)) {
      fail_startup("Unable to access the Windows audio device enumerator", hr);
      break;
    }

    hr = device_enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &device);
    if (FAILED(hr)) {
      fail_startup("Unable to find the default playback device", hr);
      break;
    }

    hr = device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr,
                          reinterpret_cast<void**>(audio_client.GetAddressOf()));
    if (FAILED(hr)) {
      fail_startup("Unable to activate the loopback audio client", hr);
      break;
    }

    hr = audio_client->Initialize(
        AUDCLNT_SHAREMODE_SHARED,
        AUDCLNT_STREAMFLAGS_LOOPBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM |
            AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY,
        kRequestedBufferDuration, 0, &format, nullptr);
    if (FAILED(hr)) {
      fail_startup("Unable to initialize loopback audio capture", hr);
      break;
    }

    hr = audio_client->GetService(IID_PPV_ARGS(&capture_client));
    if (FAILED(hr)) {
      fail_startup("Unable to create the capture client", hr);
      break;
    }

    hr = audio_client->Start();
    if (FAILED(hr)) {
      fail_startup("Unable to start loopback audio capture", hr);
      break;
    }

    SetStartupResult(true);

    while (running_) {
      UINT32 packet_length = 0;
      hr = capture_client->GetNextPacketSize(&packet_length);
      if (FAILED(hr)) {
        running_ = false;
        break;
      }

      if (packet_length == 0) {
        ::Sleep(3);
        continue;
      }

      while (packet_length > 0 && running_) {
        BYTE* data = nullptr;
        UINT32 frame_count = 0;
        DWORD flags = 0;

        hr = capture_client->GetBuffer(&data, &frame_count, &flags, nullptr, nullptr);
        if (FAILED(hr)) {
          running_ = false;
          break;
        }

        const size_t buffer_bytes =
            static_cast<size_t>(frame_count) * format.nBlockAlign;
        const size_t start_offset = pending.size();
        pending.resize(start_offset + buffer_bytes);

        if ((flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0 || data == nullptr) {
          std::fill(pending.begin() + static_cast<long long>(start_offset),
                    pending.end(), static_cast<uint8_t>(0));
        } else {
          std::memcpy(pending.data() + start_offset, data, buffer_bytes);
        }

        capture_client->ReleaseBuffer(frame_count);

        while (pending.size() >= target_frame_bytes) {
          std::vector<uint8_t> frame(pending.begin(),
                                     pending.begin() + static_cast<long long>(target_frame_bytes));
          callback(frame);
          pending.erase(
              pending.begin(),
              pending.begin() + static_cast<long long>(target_frame_bytes));
        }

        hr = capture_client->GetNextPacketSize(&packet_length);
        if (FAILED(hr)) {
          running_ = false;
          break;
        }
      }
    }

    audio_client->Stop();
  } while (false);

  running_ = false;

  if (did_initialize_com) {
    ::CoUninitialize();
  }
}

void AudioCaptureEngine::SetStartupResult(bool success,
                                          std::string error_message) {
  std::lock_guard<std::mutex> lock(startup_mutex_);
  if (startup_completed_) {
    return;
  }
  startup_completed_ = true;
  startup_succeeded_ = success;
  startup_error_ = std::move(error_message);
  startup_cv_.notify_all();
}

}  // namespace soundbridge
