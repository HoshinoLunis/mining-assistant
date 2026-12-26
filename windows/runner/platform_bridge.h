#ifndef RUNNER_PLATFORM_BRIDGE_H_
#define RUNNER_PLATFORM_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

#include <memory>

// 注册并管理 Windows 原生 MethodChannel 桥接（文件对话框、导出打开目录、启动参数导入与外链打开）。
class PlatformBridge {
 public:
  PlatformBridge(HWND window_handle, flutter::BinaryMessenger* messenger);
  ~PlatformBridge();

  PlatformBridge(const PlatformBridge&) = delete;
  PlatformBridge& operator=(const PlatformBridge&) = delete;

 private:
  void HandleFormulaMethod(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleUpdateMethod(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  HWND window_handle_;
  bool initial_import_consumed_ = false;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      formula_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      update_channel_;
};

#endif  // RUNNER_PLATFORM_BRIDGE_H_
