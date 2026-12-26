#include "platform_bridge.h"

#include <shellapi.h>
#include <shlwapi.h>
#include <shobjidl.h>

#include <algorithm>
#include <cstdint>
#include <string>
#include <vector>

#include "utils.h"

namespace {

constexpr size_t kMaxFileBytes = 16u * 1024u * 1024u;
constexpr const char* kFormulaChannel =
    "dev.mineraltools.mining_assistant/formula_io";
constexpr const char* kUpdateChannel =
    "dev.mineraltools.mining_assistant/app_update";
constexpr const wchar_t* kFormulaExt = L".miningformula";
constexpr const wchar_t* kXlsxExt = L".xlsx";

template <typename T>
struct ComReleaser {
  void operator()(T* ptr) const noexcept {
    if (ptr != nullptr) {
      ptr->Release();
    }
  }
};

template <typename T>
using ComPtr = std::unique_ptr<T, ComReleaser<T>>;

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) {
    return L"";
  }
  const int target_length = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (target_length <= 0) {
    return L"";
  }
  std::wstring utf16(static_cast<size_t>(target_length), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                        static_cast<int>(utf8.size()), utf16.data(),
                        target_length);
  return utf16;
}

bool EndsWithIgnoreCase(const std::wstring& value, const std::wstring& suffix) {
  if (value.size() < suffix.size()) {
    return false;
  }
  const size_t offset = value.size() - suffix.size();
  return ::_wcsicmp(value.c_str() + offset, suffix.c_str()) == 0;
}

std::wstring BaseFileName(const std::wstring& path) {
  const wchar_t* name = ::PathFindFileNameW(path.c_str());
  return name != nullptr ? std::wstring(name) : path;
}

std::wstring SanitizeFileName(const std::wstring& raw,
                              const std::wstring& extension) {
  std::wstring name = BaseFileName(raw);
  // Trim whitespace.
  auto is_space = [](wchar_t ch) { return ch == L' ' || ch == L'\t' || ch == L'\r' || ch == L'\n'; };
  while (!name.empty() && is_space(name.front())) name.erase(name.begin());
  while (!name.empty() && is_space(name.back())) name.pop_back();

  if (EndsWithIgnoreCase(name, extension)) {
    name.resize(name.size() - extension.size());
  }
  for (wchar_t& ch : name) {
    if (ch < 0x20 || ch == L'/' || ch == L'\\' || ch == L':' || ch == L'*' ||
        ch == L'?' || ch == L'"' || ch == L'<' || ch == L'>' || ch == L'|') {
      ch = L'_';
    }
  }
  while (!name.empty() && (name.back() == L' ' || name.back() == L'.')) {
    name.pop_back();
  }
  while (!name.empty() && (name.front() == L' ' || name.front() == L'.')) {
    name.erase(name.begin());
  }
  if (name.size() > 56) {
    name.resize(56);
    while (!name.empty() && (name.back() == L' ' || name.back() == L'.')) {
      name.pop_back();
    }
  }
  if (name.empty()) {
    name = (extension == kXlsxExt) ? L"\u6279\u6B21\u8BD5\u9A8C\u6C47\u603B"
                                   : L"\u9009\u77FF\u81EA\u5B9A\u4E49\u516C\u5F0F";
  }
  return name + extension;
}

std::wstring AllowedExportExtension(const std::string& raw_ext_or_name) {
  const std::wstring wide = Utf16FromUtf8(raw_ext_or_name);
  if (EndsWithIgnoreCase(wide, kXlsxExt) || ::_wcsicmp(wide.c_str(), L"xlsx") == 0) {
    return kXlsxExt;
  }
  return kFormulaExt;
}

const flutter::EncodableMap* GetArgMap(
    const flutter::MethodCall<flutter::EncodableValue>& call) {
  return std::get_if<flutter::EncodableMap>(call.arguments());
}

std::string GetStringArg(const flutter::EncodableMap* map, const char* key) {
  if (map == nullptr) return "";
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return "";
  if (const auto* value = std::get_if<std::string>(&it->second)) {
    return *value;
  }
  return "";
}

const std::vector<uint8_t>* GetBytesArg(const flutter::EncodableMap* map,
                                        const char* key) {
  if (map == nullptr) return nullptr;
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return nullptr;
  return std::get_if<std::vector<uint8_t>>(&it->second);
}

bool ShowSaveDialog(HWND owner,
                    const std::wstring& suggested_name,
                    const std::wstring& extension,
                    std::wstring* out_path) {
  IFileSaveDialog* raw_dialog = nullptr;
  HRESULT hr = ::CoCreateInstance(CLSID_FileSaveDialog, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&raw_dialog));
  if (FAILED(hr) || raw_dialog == nullptr) {
    return false;
  }
  ComPtr<IFileSaveDialog> dialog(raw_dialog);

  DWORD options = 0;
  if (SUCCEEDED(dialog->GetOptions(&options))) {
    dialog->SetOptions(options | FOS_FORCEFILESYSTEM | FOS_OVERWRITEPROMPT |
                       FOS_PATHMUSTEXIST);
  }

  if (extension == kXlsxExt) {
    const COMDLG_FILTERSPEC filters[] = {
        {L"Excel \u5DE5\u4F5C\u7C3F (*.xlsx)", L"*.xlsx"},
        {L"\u6240\u6709\u6587\u4EF6 (*.*)", L"*.*"},
    };
    dialog->SetFileTypes(2, filters);
    dialog->SetDefaultExtension(L"xlsx");
  } else {
    const COMDLG_FILTERSPEC filters[] = {
        {L"\u9009\u77FF\u81EA\u5B9A\u4E49\u516C\u5F0F (*.miningformula)",
         L"*.miningformula"},
        {L"\u6240\u6709\u6587\u4EF6 (*.*)", L"*.*"},
    };
    dialog->SetFileTypes(2, filters);
    dialog->SetDefaultExtension(L"miningformula");
  }
  dialog->SetFileName(suggested_name.c_str());

  hr = dialog->Show(owner);
  if (hr == HRESULT_FROM_WIN32(ERROR_CANCELLED) || FAILED(hr)) {
    return false;
  }

  IShellItem* raw_item = nullptr;
  hr = dialog->GetResult(&raw_item);
  if (FAILED(hr) || raw_item == nullptr) {
    return false;
  }
  ComPtr<IShellItem> item(raw_item);

  PWSTR raw_path = nullptr;
  hr = item->GetDisplayName(SIGDN_FILESYSPATH, &raw_path);
  if (FAILED(hr) || raw_path == nullptr) {
    return false;
  }
  *out_path = raw_path;
  ::CoTaskMemFree(raw_path);
  return true;
}

bool ShowOpenFormulaDialog(HWND owner, std::wstring* out_path) {
  IFileOpenDialog* raw_dialog = nullptr;
  HRESULT hr = ::CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&raw_dialog));
  if (FAILED(hr) || raw_dialog == nullptr) {
    return false;
  }
  ComPtr<IFileOpenDialog> dialog(raw_dialog);

  DWORD options = 0;
  if (SUCCEEDED(dialog->GetOptions(&options))) {
    dialog->SetOptions(options | FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST |
                       FOS_PATHMUSTEXIST);
  }
  const COMDLG_FILTERSPEC filters[] = {
      {L"\u516C\u5F0F\u6587\u4EF6 (*.miningformula; *.json)",
       L"*.miningformula;*.json"},
      {L"\u6240\u6709\u6587\u4EF6 (*.*)", L"*.*"},
  };
  dialog->SetFileTypes(2, filters);

  hr = dialog->Show(owner);
  if (hr == HRESULT_FROM_WIN32(ERROR_CANCELLED) || FAILED(hr)) {
    return false;
  }

  IShellItem* raw_item = nullptr;
  hr = dialog->GetResult(&raw_item);
  if (FAILED(hr) || raw_item == nullptr) {
    return false;
  }
  ComPtr<IShellItem> item(raw_item);

  PWSTR raw_path = nullptr;
  hr = item->GetDisplayName(SIGDN_FILESYSPATH, &raw_path);
  if (FAILED(hr) || raw_path == nullptr) {
    return false;
  }
  *out_path = raw_path;
  ::CoTaskMemFree(raw_path);
  return true;
}

bool WriteAllBytes(const std::wstring& path,
                   const std::vector<uint8_t>& bytes) {
  HANDLE file = ::CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr,
                              CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return false;
  }
  size_t total_written = 0;
  bool ok = true;
  while (total_written < bytes.size()) {
    const DWORD chunk = static_cast<DWORD>(
        std::min<size_t>(bytes.size() - total_written, 1024u * 1024u));
    DWORD written = 0;
    if (!::WriteFile(file, bytes.data() + total_written, chunk, &written,
                     nullptr) ||
        written == 0) {
      ok = false;
      break;
    }
    total_written += written;
  }
  ::CloseHandle(file);
  return ok;
}

enum class ReadStatus { kOk, kIoError, kTooLarge };

ReadStatus ReadBoundedBytes(const std::wstring& path,
                            std::vector<uint8_t>* out_bytes) {
  HANDLE file = ::CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                              nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                              nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return ReadStatus::kIoError;
  }
  LARGE_INTEGER size{};
  if (!::GetFileSizeEx(file, &size) || size.QuadPart < 0) {
    ::CloseHandle(file);
    return ReadStatus::kIoError;
  }
  if (static_cast<uint64_t>(size.QuadPart) > kMaxFileBytes) {
    ::CloseHandle(file);
    return ReadStatus::kTooLarge;
  }
  out_bytes->resize(static_cast<size_t>(size.QuadPart));
  size_t total_read = 0;
  bool ok = true;
  while (total_read < out_bytes->size()) {
    const DWORD chunk = static_cast<DWORD>(
        std::min<size_t>(out_bytes->size() - total_read, 1024u * 1024u));
    DWORD read = 0;
    if (!::ReadFile(file, out_bytes->data() + total_read, chunk, &read,
                    nullptr) ||
        read == 0) {
      ok = false;
      break;
    }
    total_read += read;
  }
  ::CloseHandle(file);
  return ok ? ReadStatus::kOk : ReadStatus::kIoError;
}

void RevealInExplorer(const std::wstring& file_path) {
  const std::wstring params = L"/select,\"" + file_path + L"\"";
  ::ShellExecuteW(nullptr, L"open", L"explorer.exe", params.c_str(), nullptr,
                  SW_SHOWNORMAL);
}

flutter::EncodableValue PickedPayload(const std::wstring& path,
                                      std::vector<uint8_t> bytes) {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("status")] = flutter::EncodableValue("picked");
  map[flutter::EncodableValue("fileName")] =
      flutter::EncodableValue(Utf8FromUtf16(BaseFileName(path).c_str()));
  map[flutter::EncodableValue("bytes")] =
      flutter::EncodableValue(std::move(bytes));
  return flutter::EncodableValue(map);
}

}  // namespace

PlatformBridge::PlatformBridge(HWND window_handle,
                               flutter::BinaryMessenger* messenger)
    : window_handle_(window_handle) {
  formula_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, kFormulaChannel,
          &flutter::StandardMethodCodec::GetInstance());
  formula_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleFormulaMethod(call, std::move(result)); });

  update_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, kUpdateChannel,
          &flutter::StandardMethodCodec::GetInstance());
  update_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleUpdateMethod(call, std::move(result)); });
}

PlatformBridge::~PlatformBridge() {
  if (formula_channel_) {
    formula_channel_->SetMethodCallHandler(nullptr);
  }
  if (update_channel_) {
    update_channel_->SetMethodCallHandler(nullptr);
  }
}

void PlatformBridge::HandleFormulaMethod(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const flutter::EncodableMap* args = GetArgMap(call);

  if (method == "saveFormulaFile" || method == "saveExportFile") {
    const std::vector<uint8_t>* bytes = GetBytesArg(args, "bytes");
    if (bytes == nullptr || bytes->empty()) {
      result->Error("invalid_bytes", "没有可导出的文件内容。");
      return;
    }
    if (bytes->size() > kMaxFileBytes) {
      result->Error("file_too_large", "导出文件不能超过 16 MiB。");
      return;
    }
    const std::wstring ext = (method == "saveExportFile")
                                 ? AllowedExportExtension(GetStringArg(args, "extension"))
                                 : kFormulaExt;
    const std::wstring suggested = SanitizeFileName(
        Utf16FromUtf8(GetStringArg(args, "suggestedFileName")), ext);
    std::wstring chosen_path;
    if (!ShowSaveDialog(window_handle_, suggested, ext, &chosen_path)) {
      flutter::EncodableMap cancelled;
      cancelled[flutter::EncodableValue("status")] =
          flutter::EncodableValue("cancelled");
      result->Success(flutter::EncodableValue(cancelled));
      return;
    }
    if (!WriteAllBytes(chosen_path, *bytes)) {
      result->Error("file_io", "无法写入选定位置，请检查权限后重试。");
      return;
    }
    flutter::EncodableMap saved;
    saved[flutter::EncodableValue("status")] =
        flutter::EncodableValue("saved");
    saved[flutter::EncodableValue("fileName")] = flutter::EncodableValue(
        Utf8FromUtf16(BaseFileName(chosen_path).c_str()));
    result->Success(flutter::EncodableValue(saved));
    return;
  }

  if (method == "shareFormulaFile" || method == "shareExportFile") {
    const std::vector<uint8_t>* bytes = GetBytesArg(args, "bytes");
    if (bytes == nullptr || bytes->empty()) {
      result->Error("invalid_bytes", "没有可导出的文件内容。");
      return;
    }
    if (bytes->size() > kMaxFileBytes) {
      result->Error("file_too_large", "导出文件不能超过 16 MiB。");
      return;
    }
    const std::string raw_name = GetStringArg(args, "fileName");
    const std::wstring ext = (method == "shareExportFile")
                                 ? AllowedExportExtension(raw_name)
                                 : kFormulaExt;
    const std::wstring suggested =
        SanitizeFileName(Utf16FromUtf8(raw_name), ext);
    std::wstring chosen_path;
    if (!ShowSaveDialog(window_handle_, suggested, ext, &chosen_path)) {
      result->Success();
      return;
    }
    if (!WriteAllBytes(chosen_path, *bytes)) {
      result->Error("file_io", "无法写入选定位置，请检查权限后重试。");
      return;
    }
    RevealInExplorer(chosen_path);
    result->Success();
    return;
  }

  if (method == "pickFormulaFile") {
    std::wstring chosen_path;
    if (!ShowOpenFormulaDialog(window_handle_, &chosen_path)) {
      flutter::EncodableMap cancelled;
      cancelled[flutter::EncodableValue("status")] =
          flutter::EncodableValue("cancelled");
      result->Success(flutter::EncodableValue(cancelled));
      return;
    }
    const std::wstring file_name = BaseFileName(chosen_path);
    if (!EndsWithIgnoreCase(file_name, kFormulaExt) &&
        !EndsWithIgnoreCase(file_name, L".json")) {
      result->Error("invalid_extension",
                    "请选择 .miningformula 或 .json 公式文件。");
      return;
    }
    std::vector<uint8_t> bytes;
    const ReadStatus status = ReadBoundedBytes(chosen_path, &bytes);
    if (status == ReadStatus::kTooLarge) {
      result->Error("file_too_large", "公式文件不能超过 16 MiB。");
      return;
    }
    if (status != ReadStatus::kOk) {
      result->Error("file_io", "无法读取选定文件，请重新选择。");
      return;
    }
    result->Success(PickedPayload(chosen_path, std::move(bytes)));
    return;
  }

  if (method == "consumeInitialImportFile") {
    if (initial_import_consumed_) {
      result->Success();
      return;
    }
    initial_import_consumed_ = true;

    int argc = 0;
    LPWSTR* argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
    if (argv == nullptr) {
      result->Success();
      return;
    }
    std::wstring import_path;
    for (int i = 1; i < argc; ++i) {
      std::wstring candidate(argv[i]);
      if (EndsWithIgnoreCase(candidate, kFormulaExt)) {
        import_path = candidate;
        break;
      }
    }
    ::LocalFree(argv);

    if (import_path.empty()) {
      result->Success();
      return;
    }
    std::vector<uint8_t> bytes;
    const ReadStatus status = ReadBoundedBytes(import_path, &bytes);
    if (status == ReadStatus::kTooLarge) {
      flutter::EncodableMap error_map;
      error_map[flutter::EncodableValue("status")] =
          flutter::EncodableValue("error");
      error_map[flutter::EncodableValue("message")] =
          flutter::EncodableValue("公式文件不能超过 16 MiB。");
      result->Success(flutter::EncodableValue(error_map));
      return;
    }
    if (status != ReadStatus::kOk) {
      flutter::EncodableMap error_map;
      error_map[flutter::EncodableValue("status")] =
          flutter::EncodableValue("error");
      error_map[flutter::EncodableValue("message")] =
          flutter::EncodableValue("无法读取启动传入的公式文件。");
      result->Success(flutter::EncodableValue(error_map));
      return;
    }
    result->Success(PickedPayload(import_path, std::move(bytes)));
    return;
  }

  result->NotImplemented();
}

void PlatformBridge::HandleUpdateMethod(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "openExternalUrl") {
    const std::string raw_url = GetStringArg(GetArgMap(call), "url");
    if (raw_url.rfind("https://", 0) != 0 && raw_url.rfind("http://", 0) != 0) {
      result->Error("invalid_url", "仅支持打开 HTTP 或 HTTPS 链接。");
      return;
    }
    const std::wstring wide_url = Utf16FromUtf8(raw_url);
    const HINSTANCE ret = ::ShellExecuteW(
        window_handle_, L"open", wide_url.c_str(), nullptr, nullptr,
        SW_SHOWNORMAL);
    if (reinterpret_cast<intptr_t>(ret) <= 32) {
      result->Error("open_url_failed", "无法打开系统默认浏览器。");
      return;
    }
    result->Success();
    return;
  }

  result->NotImplemented();
}
