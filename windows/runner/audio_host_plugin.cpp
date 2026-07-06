#include "audio_host_plugin.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/plugin_registrar.h>

namespace soundbridge {

namespace {

constexpr char kMethodChannelName[] = "soundbridge/audio_host/control";
constexpr char kFrameChannelName[] = "soundbridge/audio_host/frames";

using EncodableMap = flutter::EncodableMap;
using EncodableValue = flutter::EncodableValue;

}  // namespace

// static
void AudioHostPlugin::RegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  auto* registrar_wrapper =
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar);

  auto plugin = std::make_unique<AudioHostPlugin>();
  auto* plugin_ptr = plugin.get();
  plugin_ptr->messenger_ = FlutterDesktopPluginRegistrarGetMessenger(registrar);

  auto method_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      registrar_wrapper->messenger(), kMethodChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  method_channel->SetMethodCallHandler(
      [plugin_ptr](const auto& call, auto result) {
        plugin_ptr->HandleMethodCall(call, std::move(result));
      });

  auto event_channel = std::make_unique<flutter::EventChannel<EncodableValue>>(
      registrar_wrapper->messenger(), kFrameChannelName,
      &flutter::StandardMethodCodec::GetInstance());

  event_channel->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<EncodableValue>>(
          [plugin_ptr](
              const EncodableValue*,
              std::unique_ptr<flutter::EventSink<EncodableValue>>&&)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            std::lock_guard<std::mutex> lock(plugin_ptr->stream_state_mutex_);
            plugin_ptr->is_listening_ = true;
            return nullptr;
          },
          [plugin_ptr](const EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            std::lock_guard<std::mutex> lock(plugin_ptr->stream_state_mutex_);
            plugin_ptr->is_listening_ = false;
            return nullptr;
          }));

  registrar_wrapper->AddPlugin(std::move(plugin));
}

AudioHostPlugin::AudioHostPlugin() = default;

AudioHostPlugin::~AudioHostPlugin() {
  StopCapture();
}

void AudioHostPlugin::HandleMethodCall(const MethodCall& call,
                                       std::unique_ptr<MethodResult> result) {
  if (call.method_name() == "startCapture") {
    std::string error_message;
    if (!StartCapture(&error_message)) {
      result->Error("capture_start_failed", error_message);
      return;
    }

    const auto& config = capture_engine_.config();
    result->Success(EncodableMap{
        {EncodableValue("sampleRate"), EncodableValue(config.sample_rate)},
        {EncodableValue("channels"), EncodableValue(config.channels)},
        {EncodableValue("frameDurationMs"),
         EncodableValue(config.frame_duration_ms)},
    });
    return;
  }

  if (call.method_name() == "stopCapture") {
    StopCapture();
    result->Success();
    return;
  }

  result->NotImplemented();
}

bool AudioHostPlugin::StartCapture(std::string* error_message) {
  if (capture_engine_.is_running()) {
    return true;
  }

  return capture_engine_.Start(
      [this](const std::vector<uint8_t>& frame) { PublishFrame(frame); },
      error_message);
}

void AudioHostPlugin::StopCapture() {
  capture_engine_.Stop();
  std::lock_guard<std::mutex> lock(stream_state_mutex_);
  is_listening_ = false;
}

void AudioHostPlugin::PublishFrame(const std::vector<uint8_t>& frame) {
  {
    std::lock_guard<std::mutex> lock(stream_state_mutex_);
    if (!is_listening_ || messenger_ == nullptr) {
      return;
    }
  }

  const EncodableValue event(frame);
  auto envelope =
      flutter::StandardMethodCodec::GetInstance().EncodeSuccessEnvelope(&event);

  auto messenger = FlutterDesktopMessengerLock(messenger_);
  const bool available = FlutterDesktopMessengerIsAvailable(messenger);
  if (available) {
    FlutterDesktopMessengerSend(messenger, kFrameChannelName, envelope->data(),
                                envelope->size());
  }
  FlutterDesktopMessengerUnlock(messenger);
}

}  // namespace soundbridge
