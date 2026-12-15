#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cstdio>
#include <cwctype>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

std::wstring SanitizeProfileId(const std::wstring& raw) {
  size_t start = 0;
  while (start < raw.size() && iswspace(raw[start])) {
    ++start;
  }
  size_t end = raw.size();
  while (end > start && iswspace(raw[end - 1])) {
    --end;
  }
  if (start == end) {
    return L"default";
  }
  const std::wstring trimmed = raw.substr(start, end - start);
  if (trimmed == L"default") {
    return L"default";
  }

  std::wstring value;
  value.reserve(trimmed.size());
  for (size_t i = 0; i < trimmed.size() && value.size() < 48; ++i) {
    const wchar_t ch = trimmed[i];
    const bool safe = (ch >= L'a' && ch <= L'z') || (ch >= L'A' && ch <= L'Z') ||
                      (ch >= L'0' && ch <= L'9') || ch == L'_' || ch == L'-';
    value.push_back(safe ? ch : L'_');
  }
  if (value.empty() || value == L"default") {
    return L"default";
  }
  return value;
}

std::wstring RequestedProfileId() {
  int argc = 0;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv == nullptr) {
    return L"default";
  }

  std::wstring requested;
  bool found = false;
  const wchar_t* prefix = L"--profile-id=";
  const size_t prefix_length = wcslen(prefix);
  for (int i = 1; i < argc; ++i) {
    if (wcsncmp(argv[i], prefix, prefix_length) == 0) {
      requested = argv[i] + prefix_length;
      found = true;
      break;
    }
    if (wcscmp(argv[i], L"--profile-id") == 0 && i + 1 < argc) {
      requested = argv[++i];
      found = true;
      break;
    }
  }
  ::LocalFree(argv);
  if (!found) {
    return L"default";
  }
  return SanitizeProfileId(requested);
}

std::wstring NewProfileId() {
  FILETIME file_time;
  ::GetSystemTimeAsFileTime(&file_time);
  ULARGE_INTEGER value;
  value.LowPart = file_time.dwLowDateTime;
  value.HighPart = file_time.dwHighDateTime;
  wchar_t buffer[32];
  swprintf_s(buffer, L"instance_%llx", value.QuadPart);
  return buffer;
}

bool AcquireProfileMutex(const std::wstring& profile, HANDLE* mutex) {
  const std::wstring name = L"Local\\NuanLinIM.profile." + profile;
  *mutex = ::CreateMutexW(nullptr, TRUE, name.c_str());
  if (*mutex == nullptr) {
    return false;
  }
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    ::CloseHandle(*mutex);
    *mutex = nullptr;
    return false;
  }
  return true;
}

void AppendQuotedArgument(std::wstring* command, const wchar_t* argument) {
  *command += L" \"";
  for (const wchar_t* cursor = argument; *cursor != L'\0'; ++cursor) {
    if (*cursor == L'"') {
      *command += L"\\\"";
    } else {
      command->push_back(*cursor);
    }
  }
  *command += L"\"";
}

struct ExistingWindowSearch {
  std::wstring self_exe_path;
  HWND found = nullptr;
};

BOOL CALLBACK FindOwnFlutterWindowProc(HWND hwnd, LPARAM lparam) {
  auto* search = reinterpret_cast<ExistingWindowSearch*>(lparam);
  wchar_t class_name[64] = {};
  if (::GetClassNameW(hwnd, class_name, 64) == 0 ||
      wcscmp(class_name, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) {
    return TRUE;
  }

  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  if (pid == 0 || pid == ::GetCurrentProcessId()) {
    return TRUE;
  }

  HANDLE proc = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (proc != nullptr) {
    wchar_t other_path[MAX_PATH] = {};
    DWORD size = MAX_PATH;
    const BOOL ok = ::QueryFullProcessImageNameW(proc, 0, other_path, &size);
    ::CloseHandle(proc);
    if (ok && _wcsicmp(other_path, search->self_exe_path.c_str()) == 0) {
      search->found = hwnd;
      return FALSE;
    }
  }
  return TRUE;
}

bool FocusExistingDefaultWindow() {
  wchar_t exe_path[MAX_PATH] = {};
  const DWORD len = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
  HWND existing = nullptr;
  if (len > 0 && len < MAX_PATH) {
    ExistingWindowSearch search;
    search.self_exe_path.assign(exe_path, len);
    ::EnumWindows(FindOwnFlutterWindowProc, reinterpret_cast<LPARAM>(&search));
    existing = search.found;
  }
  if (existing == nullptr) {
    existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"暖邻");
  }
  if (existing == nullptr) {
    return false;
  }
  ::ShowWindow(existing, SW_SHOW);
  if (::IsIconic(existing)) {
    ::ShowWindow(existing, SW_RESTORE);
  }
  ::SetForegroundWindow(existing);
  return true;
}

bool RelaunchWithNewProfile() {
  wchar_t exe_path[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) {
    return false;
  }

  const std::wstring profile = NewProfileId();
  std::wstring command = L"\"";
  command += exe_path;
  command += L"\" --profile-id=";
  command += profile;

  int argc = 0;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv != nullptr) {
    const wchar_t* prefix = L"--profile-id=";
    const size_t prefix_length = wcslen(prefix);
    for (int i = 1; i < argc; ++i) {
      if (wcsncmp(argv[i], prefix, prefix_length) == 0) {
        continue;
      }
      if (wcscmp(argv[i], L"--profile-id") == 0) {
        if (i + 1 < argc) {
          ++i;
        }
        continue;
      }
      AppendQuotedArgument(&command, argv[i]);
    }
    ::LocalFree(argv);
  }

  std::wstring directory(exe_path, length);
  const auto slash = directory.find_last_of(L"\\/");
  if (slash != std::wstring::npos) {
    directory.resize(slash);
  }

  STARTUPINFOW startup = {};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process = {};
  std::vector<wchar_t> command_buffer(command.begin(), command.end());
  command_buffer.push_back(L'\0');
  const BOOL created = ::CreateProcessW(
      exe_path, command_buffer.data(), nullptr, nullptr, FALSE, 0, nullptr,
      directory.empty() ? nullptr : directory.c_str(), &startup, &process);
  if (!created) {
    return false;
  }
  ::CloseHandle(process.hThread);
  ::CloseHandle(process.hProcess);
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  // 默认实例已在运行时（如最小化到托盘），双击图标应直接唤醒原窗口，
  // 避免静默打开空白 --profile-id 分身让用户误以为掉号并与原进程抢写配置文件。
  // 只有显式传入 --profile-id 时才启动多开实例。
  const std::wstring requested_profile = RequestedProfileId();
  HANDLE profile_mutex = nullptr;
  if (!AcquireProfileMutex(requested_profile, &profile_mutex)) {
    if (requested_profile == L"default" && FocusExistingDefaultWindow()) {
      ::CoUninitialize();
      return EXIT_SUCCESS;
    }
    const bool relaunched = RelaunchWithNewProfile();
    ::CoUninitialize();
    return relaunched ? EXIT_SUCCESS : EXIT_FAILURE;
  }

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"暖邻", origin, size)) {
    if (profile_mutex != nullptr) {
      ::CloseHandle(profile_mutex);
    }
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  if (profile_mutex != nullptr) {
    ::CloseHandle(profile_mutex);
  }
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
