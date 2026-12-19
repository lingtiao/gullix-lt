#include <windows.h>
#include <shellapi.h>

#include <cstddef>
#include <filesystem>
#include <fstream>
#include <string>
#include <system_error>

namespace {

bool StartsWithIgnoreCase(const std::string& text, const char* prefix) {
  const std::size_t length = std::char_traits<char>::length(prefix);
  if (text.size() < length) return false;
  for (std::size_t index = 0; index < length; ++index) {
    unsigned char left = static_cast<unsigned char>(text[index]);
    const unsigned char right = static_cast<unsigned char>(prefix[index]);
    if (left >= 'A' && left <= 'Z') {
      left = static_cast<unsigned char>(left - 'A' + 'a');
    }
    if (left != right) return false;
  }
  return true;
}

std::string ReadAccountServiceUrl(const std::filesystem::path& data_directory) {
  const auto path = data_directory / L"config" / L"account-service-url";
  const HANDLE file =
      CreateFileW(path.c_str(), GENERIC_READ,
                  FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                  nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) return {};
  char buffer[2050];
  DWORD read = 0;
  // Read one extra byte so an oversized URL is rejected rather than truncated.
  const BOOL ok = ReadFile(file, buffer, 2049, &read, nullptr);
  CloseHandle(file);
  if (!ok || read == 0) return {};
  std::string text(buffer, static_cast<std::size_t>(read));
  const auto is_space = [](unsigned char c) {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
  };
  std::size_t begin = 0;
  std::size_t end = text.size();
  while (begin < end && is_space(static_cast<unsigned char>(text[begin]))) {
    ++begin;
  }
  while (end > begin && is_space(static_cast<unsigned char>(text[end - 1]))) {
    --end;
  }
  text = text.substr(begin, end - begin);
  if (text.empty() || text.size() > 2048) return {};
  for (const char raw : text) {
    const unsigned char c = static_cast<unsigned char>(raw);
    if (c <= 0x20 || c == 0x7f) return {};
  }
  std::size_t scheme = 0;
  if (StartsWithIgnoreCase(text, "https://")) {
    scheme = 8;
  } else if (StartsWithIgnoreCase(text, "http://")) {
    scheme = 7;
  } else {
    return {};
  }
  if (text.size() <= scheme || text[scheme] == '/') return {};
  return text;
}

void ApplyAccountServiceUrl(const std::filesystem::path& data_directory) {
  const std::string url = ReadAccountServiceUrl(data_directory);
  if (url.empty()) return;
  const int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                         url.data(),
                                         static_cast<int>(url.size()), nullptr, 0);
  if (length <= 0) return;
  std::wstring wide(static_cast<std::size_t>(length), L'\0');
  if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, url.data(),
                          static_cast<int>(url.size()), wide.data(),
                          length) <= 0) {
    return;
  }
  SetEnvironmentVariableW(L"GULLIX_PORTAL_URL", wide.c_str());
}

}  // namespace

int APIENTRY wWinMain(HINSTANCE, HINSTANCE, wchar_t*, int) {
  int argument_count = 0;
  LPWSTR* arguments = CommandLineToArgvW(GetCommandLineW(), &argument_count);
  if (!arguments) return 2;
  std::wstring data_directory;
  if (argument_count >= 2 && arguments[1] != nullptr) {
    data_directory = arguments[1];
  }
  LocalFree(arguments);
  if (data_directory.empty()) return 2;

  std::wstring executable(32768, L'\0');
  const DWORD length = GetModuleFileNameW(
      nullptr, executable.data(), static_cast<DWORD>(executable.size()));
  if (length == 0 || length >= executable.size()) return 1;
  executable.resize(length);

  const auto directory = std::filesystem::path(executable).parent_path();
  const auto core = directory / L"runtime" / L"gullix-core.exe";
  std::error_code error;
  if (!std::filesystem::exists(core, error) || error) return 1;

  // The GUI mirrors its custom account service address into the data
  // directory. When absent or invalid, inherit the user environment/default.
  ApplyAccountServiceUrl(std::filesystem::path(data_directory));

  std::wstring command = L"\"" + core.wstring() + L"\" --data-dir \"" +
                         data_directory + L"\" --no-pause";
  std::wstring mutable_command = command;
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process{};
  if (!CreateProcessW(core.c_str(), mutable_command.data(), nullptr, nullptr,
                      FALSE, CREATE_NO_WINDOW | CREATE_NEW_PROCESS_GROUP,
                      nullptr, data_directory.c_str(), &startup, &process)) {
    return 1;
  }
  CloseHandle(process.hThread);

  const auto run_directory =
      std::filesystem::path(data_directory) / L"run";
  std::filesystem::create_directories(run_directory, error);
  std::ofstream marker(run_directory / L"core-autostart.pid",
                       std::ios::binary | std::ios::trunc);
  if (marker.is_open()) {
    marker << process.dwProcessId;
  }
  marker.close();
  CloseHandle(process.hProcess);
  return 0;
}
