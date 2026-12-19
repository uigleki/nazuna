#ifndef RUNNER_FILE_DIALOGS_H_
#define RUNNER_FILE_DIALOGS_H_

#include <windows.h>

#include <optional>
#include <string>

// Each returns the chosen path in UTF-8, or nothing if it was canceled.
std::optional<std::string> PickFolder(HWND owner);
std::optional<std::string> OpenPlaylist(HWND owner);
std::optional<std::string> SavePlaylist(HWND owner, const std::string& name);

#endif  // RUNNER_FILE_DIALOGS_H_
