#include <windows.h>
#include <shellapi.h>

#include <filesystem>
#include <fstream>
#include <string>
#include <system_error>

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
