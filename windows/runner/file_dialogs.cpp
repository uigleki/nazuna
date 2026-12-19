#include "file_dialogs.h"

#include <shobjidl.h>
#include <wrl/client.h>

#include "utils.h"

using Microsoft::WRL::ComPtr;

namespace {

constexpr COMDLG_FILTERSPEC kPlaylists[] = {{L"M3U", L"*.m3u8;*.m3u"}};

std::optional<std::string> Show(IFileDialog* dialog, HWND owner,
                                FILEOPENDIALOGOPTIONS more) {
  FILEOPENDIALOGOPTIONS options = 0;
  ComPtr<IShellItem> item;
  PWSTR path = nullptr;
  if (FAILED(dialog->GetOptions(&options)) ||
      FAILED(dialog->SetOptions(options | FOS_FORCEFILESYSTEM | more)) ||
      FAILED(dialog->Show(owner)) || FAILED(dialog->GetResult(&item)) ||
      FAILED(item->GetDisplayName(SIGDN_FILESYSPATH, &path))) {
    return std::nullopt;
  }
  std::string result = Utf8FromUtf16(path);
  ::CoTaskMemFree(path);
  return result;
}

}  // namespace

std::optional<std::string> PickFolder(HWND owner) {
  ComPtr<IFileOpenDialog> dialog;
  if (FAILED(::CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&dialog)))) {
    return std::nullopt;
  }
  return Show(dialog.Get(), owner, FOS_PICKFOLDERS);
}

std::optional<std::string> OpenPlaylist(HWND owner) {
  ComPtr<IFileOpenDialog> dialog;
  if (FAILED(::CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&dialog)))) {
    return std::nullopt;
  }
  dialog->SetFileTypes(ARRAYSIZE(kPlaylists), kPlaylists);
  return Show(dialog.Get(), owner, FOS_FILEMUSTEXIST);
}

std::optional<std::string> SavePlaylist(HWND owner, const std::string& name) {
  ComPtr<IFileSaveDialog> dialog;
  if (FAILED(::CoCreateInstance(CLSID_FileSaveDialog, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&dialog)))) {
    return std::nullopt;
  }
  dialog->SetFileTypes(ARRAYSIZE(kPlaylists), kPlaylists);
  dialog->SetDefaultExtension(L"m3u8");
  dialog->SetFileName(Utf16FromUtf8(name).c_str());
  return Show(dialog.Get(), owner, FOS_OVERWRITEPROMPT);
}
