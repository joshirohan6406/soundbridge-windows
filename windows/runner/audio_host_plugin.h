#ifndef RUNNER_AUDIO_HOST_PLUGIN_H_
#define RUNNER_AUDIO_HOST_PLUGIN_H_

#include <flutter/event_channel.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>
#include <flutter_messenger.h>
#include <flutter_plugin_registrar.h>

#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "audio_capture_engine.h"

namespace soundbridge {

class AudioHostPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(FlutterDesktopPluginRegistrarRef registrar);

  AudioHostPlugin();
  ~AudioHostPlugin() override;

  AudioHostPlugin(const AudioHostPlugin&) = delete;
  AudioHostPlugin& operator=(const AudioHostPlugin&) = delete;

 private:
  using EncodableValue = flutter::EncodableValue;
  using MethodCall = flutter::MethodCall<EncodableValue>;
  using MethodResult = flutter::MethodResult<EncodableValue>;

  void HandleMethodCall(const MethodCall& call,
                        std::unique_ptr<MethodResult> result);
  bool StartCapture(std::string* error_message);
  void StopCapture();
  void PublishFrame(const std::vector<uint8_t>& frame);

  AudioCaptureEngine capture_engine_;
  std::mutex stream_state_mutex_;
  bool is_listening_ = false;
  FlutterDesktopMessengerRef messenger_ = nullptr;
};

}  // namespace soundbridge

#endif  // RUNNER_AUDIO_HOST_PLUGIN_H_
