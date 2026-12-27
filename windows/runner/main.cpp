#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <ole2.h>

#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {
bool HandToRunning(const wchar_t* command_line) {
  static HANDLE mutex = CreateMutexW(nullptr, FALSE, L"Local\\TiqotiqoRunning");
  if (mutex == nullptr || GetLastError() != ERROR_ALREADY_EXISTS) return false;
  if (wcsstr(command_line, L"--background") != nullptr) return true;
  HWND running = nullptr;
  for (int i = 0; i < 50 && running == nullptr; i++) {
    running = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Tiqotiqo");
    if (running == nullptr) Sleep(100);
  }
  if (running == nullptr) return true;
  DWORD process = 0;
  GetWindowThreadProcessId(running, &process);
  AllowSetForegroundWindow(process);
  PostMessageW(running, RegisterWindowMessageW(kShowMessage), wcsstr(command_line, L"--capture") != nullptr ? 1 : 0, 0);
  return true;
}
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  const std::wstring args = command_line;
  if (GetEnvironmentVariableW(L"TIQO_HIDDEN", nullptr, 0) == 0 && args.find(L"--data=") == std::wstring::npos &&
      HandToRunning(command_line)) {
    return EXIT_SUCCESS;
  }

  ::OleInitialize(nullptr);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1360, 860);
  if (GetEnvironmentVariableW(L"TIQO_HIDDEN", nullptr, 0) > 0) {
    size = Win32Window::Size(1500, 950);
  }
  if (!window.Create(L"Tiqotiqo", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::OleUninitialize();
  return EXIT_SUCCESS;
}
