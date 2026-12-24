#include <windows.h>
#include <ktmw32.h>
#include <shlobj.h>
#include <tlhelp32.h>
#include <winver.h>

#include <algorithm>
#include <array>
#include <cstdio>
#include <map>
#include <set>
#include <string>
#include <vector>

namespace {
using std::wstring;
using std::to_wstring;
constexpr wchar_t kHelper[] = L"SealPlayerUpdater.exe";
constexpr wchar_t kPlayer[] = L"SealPlayer.exe";
constexpr wchar_t kPrefix[] = L".seal-update-";
constexpr DWORD kSharing = FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE;
constexpr DWORD kExitMs = 30000;
constexpr DWORD kStartupMs = 45000;
constexpr DWORD kRetryMs = 8000;

struct Handle {
  HANDLE value;
  explicit Handle(HANDLE h = nullptr) : value(h) {}
  Handle(const Handle&) = delete;
  Handle& operator=(const Handle&) = delete;
  Handle(Handle&& h) noexcept : value(h.value) { h.value = nullptr; }
  ~Handle() { if (*this) CloseHandle(value); }
  explicit operator bool() const { return value && value != INVALID_HANDLE_VALUE; }
};

struct Failure {
  const char* step;
  DWORD code;
};

void require(bool ok, const char* step, DWORD code = ERROR_INVALID_DATA) {
  if (!ok) throw Failure{step, code};
}

void checked(BOOL ok, const char* step) {
  if (!ok) throw Failure{step, GetLastError()};
}

Handle opened(HANDLE h, const char* step) {
  Handle result(h);
  checked(static_cast<bool>(result), step);
  return result;
}

// Only fixed step names and numeric errors go into the staging directory.
Handle logFile;
void logStep(const char* step, DWORD code = 0) {
  if (!logFile) return;
  char line[128];
  const int length = sprintf_s(line, "%s %lu\r\n", step, code);
  DWORD written;
  WriteFile(logFile.value, line, length, &written, nullptr);
  FlushFileBuffers(logFile.value);
}

wstring join(const wstring& dir, const wstring& name) {
  require(!dir.empty(), "empty_path");
  return dir + (dir.back() == L'\\' ? L"" : L"\\") + name;
}

wstring parent(const wstring& path) {
  return path.substr(0, std::max<size_t>(3, path.rfind(L'\\')));
}

bool equal(const wstring& a, const wstring& b) {
  return CompareStringOrdinal(a.c_str(), -1, b.c_str(), -1, TRUE) == CSTR_EQUAL;
}

bool inside(const wstring& path, const wstring& base) {
  return equal(path, base) || (path.size() > base.size() && path[base.size()] == L'\\' &&
                              equal(path.substr(0, base.size()), base));
}

bool stageName(const wstring& name) {
  constexpr size_t start = std::size(kPrefix) - 1;
  return name.size() == start + 32 && name.compare(0, start, kPrefix) == 0 &&
         name.find_first_not_of(L"0123456789abcdef", start) == wstring::npos;
}

ULONGLONG number(const wstring& s, ULONGLONG limit) {
  require(!s.empty() && (s.size() == 1 || s.front() != '0'), "invalid_number");
  ULONGLONG value = 0;
  for (wchar_t c : s) {
    require(c >= '0' && c <= '9' && value <= (limit - (c - '0')) / 10, "invalid_number");
    value = value * 10 + (c - '0');
  }
  return value;
}

Handle openPath(const wstring& path, DWORD access = FILE_READ_ATTRIBUTES,
                DWORD sharing = kSharing) {
  require(path.size() < MAX_PATH, "path_length");
  return opened(CreateFileW(path.c_str(), access, sharing, nullptr, OPEN_EXISTING,
                            FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT,
                            nullptr), "open");
}

BY_HANDLE_FILE_INFORMATION info(HANDLE h) {
  BY_HANDLE_FILE_INFORMATION i{};
  checked(GetFileInformationByHandle(h, &i), "file_info");
  return i;
}

wstring id(HANDLE h) {
  const auto i = info(h);
  return to_wstring(i.dwVolumeSerialNumber) + L"-" + to_wstring(i.nFileIndexHigh) +
         L"-" + to_wstring(i.nFileIndexLow);
}

void plain(HANDLE h, bool dir) {
  const auto i = info(h);
  require(!(i.dwFileAttributes & (FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_READONLY |
                                  FILE_ATTRIBUTE_SYSTEM | FILE_ATTRIBUTE_OFFLINE)) &&
          !!(i.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) == dir &&
          (dir || i.nNumberOfLinks == 1), "unsafe_entry");
}

void canonical(HANDLE h, const wstring& path) {
  wchar_t finalPath[MAX_PATH + 4];
  DWORD n = GetFinalPathNameByHandleW(h, finalPath, std::size(finalPath), 0);
  require(n && n < std::size(finalPath) && equal(finalPath, L"\\\\?\\" + path), "path_alias");
}

void validateRoot(const wstring& root) {
  require(root.size() > 3 && root.size() < MAX_PATH && root[1] == ':' && root[2] == '\\' &&
          root.back() != '\\' && root.find_first_of(L"/:*?\"<>|", 2) == wstring::npos,
          "invalid_root");
  wstring volume = root.substr(0, 3);
  UINT drive = GetDriveTypeW(volume.c_str());
  require(drive == DRIVE_FIXED || drive == DRIVE_REMOVABLE, "nonlocal_volume");
  DWORD flags;
  wchar_t fs[MAX_PATH];
  checked(GetVolumeInformationW(volume.c_str(), nullptr, 0, nullptr, nullptr, &flags,
                                fs, MAX_PATH), "volume");
  require(equal(fs, L"NTFS") && (flags & FILE_SUPPORTS_TRANSACTIONS) &&
          !(flags & FILE_READ_ONLY_VOLUME), "transactions_unavailable");
  for (size_t start = 3; start < root.size();) {
    size_t end = root.find(L'\\', start);
    wstring name = root.substr(start, end - start);
    require(!name.empty() && name.back() != '.' && name.back() != ' ' &&
            !equal(name.substr(0, std::size(kPrefix) - 1), kPrefix) && !equal(name, L"$Recycle.Bin") &&
            !equal(name, L"System Volume Information"), "unsafe_component");
    auto dir = openPath(root.substr(0, end));
    const DWORD attrs = info(dir.value).dwFileAttributes;
    require((attrs & FILE_ATTRIBUTE_DIRECTORY) && !(attrs & FILE_ATTRIBUTE_REPARSE_POINT),
            "unsafe_ancestor");
    if (end == wstring::npos) {
      canonical(dir.value, root);
      plain(dir.value, true);
      break;
    }
    start = end + 1;
  }
  for (const auto* folder : {&FOLDERID_Windows, &FOLDERID_ProgramFiles, &FOLDERID_ProgramFilesX86,
                             &FOLDERID_ProgramData, &FOLDERID_Profile, &FOLDERID_UserProfiles,
                             &FOLDERID_Public, &FOLDERID_Desktop, &FOLDERID_Documents,
                             &FOLDERID_Downloads, &FOLDERID_LocalAppData, &FOLDERID_RoamingAppData,
                             &FOLDERID_Music, &FOLDERID_Videos, &FOLDERID_Pictures}) {
    PWSTR value = nullptr;
    HRESULT hr = SHGetKnownFolderPath(*folder, KF_FLAG_DONT_VERIFY, nullptr, &value);
    require(SUCCEEDED(hr), "known_folder");
    wstring special(value);
    CoTaskMemFree(value);
    bool system = folder == &FOLDERID_Windows || folder == &FOLDERID_ProgramFiles ||
                  folder == &FOLDERID_ProgramFilesX86 || folder == &FOLDERID_ProgramData;
    require(!inside(special, root) && !(system && inside(root, special)) &&
            !(folder == &FOLDERID_UserProfiles && equal(parent(root), special)), "protected_root");
  }
}

std::string readFile(const wstring& path, DWORD limit) {
  auto file = openPath(path, GENERIC_READ, FILE_SHARE_READ);
  plain(file.value, false);
  auto i = info(file.value);
  require(!i.nFileSizeHigh && i.nFileSizeLow <= limit, "size");
  std::string bytes(i.nFileSizeLow, '\0');
  DWORD count;
  checked(ReadFile(file.value, bytes.data(), i.nFileSizeLow, &count, nullptr), "read");
  require(count == i.nFileSizeLow, "short_read");
  return bytes;
}

void createFile(const wstring& path, const std::string& bytes = {}) {
  auto file = opened(CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW,
                                 FILE_ATTRIBUTE_NORMAL, nullptr), "create");
  if (bytes.empty()) return;
  DWORD count;
  checked(WriteFile(file.value, bytes.data(), static_cast<DWORD>(bytes.size()), &count, nullptr),
          "write");
  require(count == bytes.size(), "short_write");
  checked(FlushFileBuffers(file.value), "flush");
}

struct Search {
  HANDLE handle;
  ~Search() { if (handle != INVALID_HANDLE_VALUE) FindClose(handle); }
};

template<class Visit>
void list(const wstring& dir, const wstring& pattern, Visit visit) {
  WIN32_FIND_DATAW item;
  Search search{FindFirstFileW(join(dir, pattern).c_str(), &item)};
  if (search.handle == INVALID_HANDLE_VALUE && GetLastError() == ERROR_FILE_NOT_FOUND) return;
  checked(search.handle != INVALID_HANDLE_VALUE, "list");
  do {
    wstring name = item.cFileName;
    if (name != L"." && name != L"..") visit(name);
  } while (FindNextFileW(search.handle, &item));
  checked(GetLastError() == ERROR_NO_MORE_FILES, "enumeration");
}

// The reviewed allowlist is a build input. Never use a downloaded manifest
// as authority for walking or deleting files.
struct Manifest {
  std::string bytes;
  std::map<wstring, bool> entries;
  Manifest() {
    HRSRC resource = FindResourceW(nullptr, MAKEINTRESOURCEW(101), RT_RCDATA);
    checked(resource != nullptr, "manifest_resource");
    auto data = static_cast<const char*>(LockResource(LoadResource(nullptr, resource)));
    checked(data != nullptr, "manifest_data");
    bytes.assign(data, SizeofResource(nullptr, resource));
    for (size_t pos = 0; pos < bytes.size();) {
      auto end = bytes.find('\n', pos);
      auto line = bytes.substr(pos, end - pos);
      if (!line.empty() && line.back() == '\r') line.pop_back();
      wstring name(line.begin(), line.end());
      require(!name.empty() && name.front() != '/' && name.find(L"..") == wstring::npos &&
              name.find_first_of(L"\\:") == wstring::npos, "manifest_path");
      std::replace(name.begin(), name.end(), L'/', L'\\');
      require(entries.emplace(name, false).second, "manifest_duplicate");
      for (size_t i = name.rfind(L'\\'); i != wstring::npos; i = name.rfind(L'\\')) {
        name.resize(i);
        require(entries.emplace(name, true).first->second, "manifest_collision");
      }
      if (end == std::string::npos) break;
      pos = end + 1;
    }
  }
};

const Manifest& manifest() {
  static const Manifest value;
  return value;
}

void verifyTree(const wstring& dir, const wstring& sub, size_t& count, bool exclusive) {
  list(dir, L"*", [&](const wstring& name) {
    wstring rel = sub + name;
    auto it = manifest().entries.find(rel);
    require(it != manifest().entries.end(), "unexpected_entry");
    ++count;
    const auto path = join(dir, name);
    bool isDir = it->second;
    auto h = openPath(path, exclusive ? GENERIC_READ | DELETE : FILE_READ_ATTRIBUTES,
                      exclusive && !isDir ? 0 : kSharing);
    plain(h.value, isDir);
    if (isDir) {
      verifyTree(path, rel + L"\\", count, exclusive);
    } else {
      const auto i = info(h.value);
      require(i.nFileSizeHigh || i.nFileSizeLow, "empty_file");
    }
  });
}

using Version = std::array<WORD, 3>;
Version version(const wstring& path, const wchar_t* name) {
  DWORD unused;
  DWORD size = GetFileVersionInfoSizeW(path.c_str(), &unused);
  require(size && size <= 1024 * 1024, "version_size");
  std::vector<BYTE> data(size);
  checked(GetFileVersionInfoW(path.c_str(), 0, size, data.data()), "version_resource");
  VS_FIXEDFILEINFO* vi;
  UINT length;
  require(VerQueryValueW(data.data(), L"\\", reinterpret_cast<void**>(&vi), &length) &&
          length >= sizeof(*vi) && vi->dwSignature == VS_FFI_SIGNATURE && vi->dwFileType == VFT_APP,
          "version_header");
  wchar_t* original;
  require(VerQueryValueW(data.data(), L"\\StringFileInfo\\040904e4\\OriginalFilename",
                         reinterpret_cast<void**>(&original), &length) &&
          length == wcslen(name) + 1 && std::equal(name, name + length, original), "product_name");
  if (name == kHelper) {
    require(vi->dwProductVersionMS == 0x10000 && vi->dwProductVersionLS == 0 &&
            vi->dwFileVersionMS == 0x10000 && vi->dwFileVersionLS == 0, "protocol");
  }
  return {HIWORD(vi->dwProductVersionMS), LOWORD(vi->dwProductVersionMS),
          HIWORD(vi->dwProductVersionLS)};
}

wstring versionText(const Version& v) {
  return to_wstring(v[0]) + L"." + to_wstring(v[1]) + L"." + to_wstring(v[2]);
}

Version payload(const wstring& dir, bool exclusive = false) {
  auto root = openPath(dir);
  plain(root.value, true);
  canonical(root.value, dir);
  size_t count = 0;
  verifyTree(dir, L"", count, exclusive);
  require(count == manifest().entries.size(), "missing_entry");
  const auto mode = readFile(join(dir, L"install-mode.txt"), 10);
  require(mode == "portable" || mode == "portable\n" || mode == "portable\r\n", "install_mode");
  require(readFile(join(dir, L"release-files.txt"), 65536) == manifest().bytes, "manifest");
  version(join(dir, kHelper), kHelper);
  return version(join(dir, kPlayer), kPlayer);
}

// Deny changes to the extracted files while the old player shuts down.
// TxF needs every descendant handle closed to rename a directory.
std::vector<Handle> pinFiles(const wstring& dir) {
  std::vector<Handle> handles;
  for (const auto& [name, isDir] : manifest().entries) {
    if (isDir) continue;
    handles.emplace_back(openPath(join(dir, name), GENERIC_READ, FILE_SHARE_READ));
    plain(handles.back().value, false);
  }
  return handles;
}

Handle transaction() {
  return opened(CreateTransaction(nullptr, nullptr, 0, 0, 0, 10000, nullptr), "transaction");
}

void move(HANDLE tx, const wstring& from, const wstring& to, const char* step) {
  checked(MoveFileTransactedW(from.c_str(), to.c_str(), nullptr, nullptr, 0, tx), step);
}

void checkSpaceAndAccess(const wstring& root, ULONGLONG bytes) {
  auto base = parent(root);
  // Both staging subtrees must fit before Dart starts extracting the ZIP.
  for (const auto& entry : manifest().entries) {
    require(join(base, wstring(kPrefix) + wstring(32, L'0') + L"\\backup\\" + entry.first).size()
                < MAX_PATH, "staging_length");
  }
  // The live player can hold its working directory without FILE_SHARE_DELETE.
  // Evaluate DELETE against its DACL without attempting to displace it.
  openPath(root, FILE_LIST_DIRECTORY | FILE_ADD_FILE | FILE_ADD_SUBDIRECTORY);
  constexpr DWORD parts = OWNER_SECURITY_INFORMATION | GROUP_SECURITY_INFORMATION |
                          DACL_SECURITY_INFORMATION;
  DWORD size = 0;
  GetFileSecurityW(root.c_str(), parts, nullptr, 0, &size);
  checked(size != 0, "root_acl_size");
  std::vector<BYTE> descriptor(size);
  checked(GetFileSecurityW(root.c_str(), parts, descriptor.data(), size, &size), "root_acl");
  Handle token, impersonation;
  checked(OpenProcessToken(GetCurrentProcess(), TOKEN_DUPLICATE | TOKEN_QUERY, &token.value), "token");
  checked(DuplicateToken(token.value, SecurityImpersonation, &impersonation.value), "duplicate_token");
  GENERIC_MAPPING mapping{FILE_GENERIC_READ, FILE_GENERIC_WRITE, FILE_GENERIC_EXECUTE, FILE_ALL_ACCESS};
  PRIVILEGE_SET privileges{};
  size = sizeof(privileges);
  DWORD granted;
  BOOL allowed;
  checked(AccessCheck(descriptor.data(), impersonation.value, DELETE, &mapping, &privileges,
                      &size, &granted, &allowed), "access");
  require(allowed, "root_acl", ERROR_ACCESS_DENIED);
  openPath(base, FILE_ADD_SUBDIRECTORY);
  ULARGE_INTEGER available;
  checked(GetDiskFreeSpaceExW(base.c_str(), &available, nullptr, nullptr), "disk");
  constexpr ULONGLONG reserve = 16 * 1024 * 1024;
  require(available.QuadPart >= reserve && available.QuadPart - reserve >= bytes,
          "space", ERROR_DISK_FULL);
  // Match the real swap: some NTFS volumes reject renaming a directory
  // created in the same transaction, but accept an existing directory.
  GUID guid{};
  wchar_t suffix[39];
  const HRESULT result = CoCreateGuid(&guid);
  require(SUCCEEDED(result), "probe_guid", static_cast<DWORD>(result));
  require(StringFromGUID2(guid, suffix, std::size(suffix)) != 0, "probe_name");
  const auto probe = join(base, wstring(L".seal-probe-") + suffix);
  const auto moved = probe + L"-moved";
  checked(CreateDirectoryW(probe.c_str(), nullptr), "probe_create");
  auto original = openPath(probe);

  // A DELETE handle conflicts with TxF. Keep only the identity handle open
  // during the rename, then dispose of the same empty directory by handle.
  auto cleanup = [&] {
    auto dir = openPath(probe, FILE_READ_ATTRIBUTES | DELETE, FILE_SHARE_READ | FILE_SHARE_WRITE);
    plain(dir.value, true);
    canonical(dir.value, probe);
    require(id(dir.value) == id(original.value), "probe_replaced");
    FILE_DISPOSITION_INFO disposition{TRUE};
    checked(SetFileInformationByHandle(dir.value, FileDispositionInfo, &disposition,
                                       sizeof(disposition)), "probe_cleanup");
  };
  try {
    plain(original.value, true);
    canonical(original.value, probe);
    auto tx = transaction();
    try {
      move(tx.value, probe, moved, "probe_rename");
    } catch (...) {
      RollbackTransaction(tx.value);
      throw;
    }
    checked(RollbackTransaction(tx.value), "probe_rollback");
  } catch (...) {
    try {
      cleanup();
    } catch (Failure error) {
      logStep(error.step, error.code);
    }
    throw;
  }
  cleanup();
}

wstring processPath(HANDLE process) {
  wchar_t path[MAX_PATH];
  DWORD size = MAX_PATH;
  checked(QueryFullProcessImageNameW(process, 0, path, &size), "process_image");
  return path;
}

Handle processAt(DWORD pid, const wstring& path) {
  auto process = opened(OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid),
                        "open_process");
  require(equal(processPath(process.value), path) && WaitForSingleObject(process.value, 0) == WAIT_TIMEOUT,
          "wrong_process");
  return process;
}

ULONGLONG processStamp(HANDLE process) {
  FILETIME created, exited, kernel, user;
  checked(GetProcessTimes(process, &created, &exited, &kernel, &user), "process_times");
  return (static_cast<ULONGLONG>(created.dwHighDateTime) << 32) | created.dwLowDateTime;
}

std::map<DWORD, DWORD> processes() {
  auto snapshot = opened(CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0), "snapshot");
  PROCESSENTRY32W entry{};
  entry.dwSize = sizeof(entry);
  checked(Process32FirstW(snapshot.value, &entry), "process_list");
  std::map<DWORD, DWORD> parents;
  do {
    parents[entry.th32ProcessID] = entry.th32ParentProcessID;
  } while (Process32NextW(snapshot.value, &entry));
  checked(GetLastError() == ERROR_NO_MORE_FILES, "process_list");
  return parents;
}

// Keep handles so a child that outlives its direct parent is still observed.
struct Players {
  std::map<DWORD, Handle> running;
  void capture() {
    auto parents = processes();
    bool added;
    do {
      added = false;
      for (auto [pid, owner] : parents) {
        if (!running.count(owner) || running.count(pid) || pid == GetCurrentProcessId()) continue;
        Handle process(OpenProcess(SYNCHRONIZE, FALSE, pid));
        if (!process) {
          checked(GetLastError() == ERROR_INVALID_PARAMETER, "open_child");
          continue;
        }
        running.emplace(pid, std::move(process));
        added = true;
      }
    } while (added);
  }

  void wait(HANDLE guard) {
    const auto deadline = GetTickCount64() + kExitMs;
    while (true) {
      require(WaitForSingleObject(guard, 0) == WAIT_TIMEOUT, "guard_exited");
      capture();
      auto it = std::find_if(running.begin(), running.end(), [](const auto& pair) {
        return WaitForSingleObject(pair.second.value, 0) != WAIT_OBJECT_0;
      });
      if (it == running.end()) return;
      require(GetTickCount64() < deadline, "exit_timeout", WAIT_TIMEOUT);
      WaitForSingleObject(it->second.value, 100);
    }
  }
};

struct Paths {
  wstring root;
  wstring stage;
  wstring fresh = join(stage, L"new");
  wstring backup = join(stage, L"backup");
  wstring ready = join(stage, L"ready");
  wstring success = join(stage, L"success");
  wstring log = join(stage, L"update.log");
  wstring helper = join(stage, kHelper);
  wstring player = join(root, kPlayer);
};

void stageContents(const Paths& p, std::set<wstring> expected) {
  list(p.stage, L"*", [&](const wstring& name) {
    require(expected.erase(name) == 1, "stage_contents");
    auto h = openPath(join(p.stage, name));
    plain(h.value, name == L"new" || name == L"backup");
  });
  require(expected.empty(), "stage_missing");
}

Handle lockDirectory(const wstring& dir, DWORD access) {
  auto h = openPath(dir, FILE_LIST_DIRECTORY | FILE_ADD_SUBDIRECTORY | access,
                    FILE_SHARE_READ | FILE_SHARE_WRITE);
  canonical(h.value, dir);
  return h;
}

Handle lockUpdate(const wstring& base) {
  const auto key = L"Local\\SealPlayer.Update." + id(openPath(base).value);
  HANDLE mutex = CreateMutexW(nullptr, FALSE, key.c_str());
  DWORD error = GetLastError();
  auto h = opened(mutex, "update_mutex");
  require(error != ERROR_ALREADY_EXISTS, "update_busy");
  return h;
}

void openLog(const Paths& p, DWORD disposition) {
  auto file = opened(CreateFileW(p.log.c_str(), FILE_APPEND_DATA, kSharing, nullptr,
                                 disposition, FILE_FLAG_OPEN_REPARSE_POINT, nullptr), "log");
  plain(file.value, false);
  std::swap(logFile.value, file.value);
}

wstring eventName(DWORD pid, const wchar_t* type) {
  return L"Local\\SealPlayer.Update." + wstring(type) + L"." + to_wstring(pid);
}

Handle signalEvent(DWORD pid, const wchar_t* name) {
  auto h = CreateEventW(nullptr, TRUE, FALSE, eventName(pid, name).c_str());
  DWORD error = GetLastError();
  auto event = opened(h, "event");
  require(error != ERROR_ALREADY_EXISTS, "duplicate_event");
  return event;
}

wstring quote(const wstring& value) { return L"\"" + value + L"\""; }

Handle launch(const wstring& exe, const wstring& args = {}) {
  STARTUPINFOW si{};
  si.cb = sizeof(si);
  PROCESS_INFORMATION pi{};
  auto command = quote(exe) + args;
  checked(CreateProcessW(exe.c_str(), command.data(), nullptr, nullptr, FALSE, 0, nullptr,
                         parent(exe).c_str(), &si, &pi), "launch");
  CloseHandle(pi.hThread);
  return Handle(pi.hProcess);
}

// Assign the tentative process to the kill-on-close job at creation. A killed
// updater cannot leave a suspended or hung new player blocking restoration.
struct Trial {
  Handle job = opened(CreateJobObjectW(nullptr, nullptr), "job");
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
  STARTUPINFOEXW si{};
  std::vector<BYTE> attributes;

  Trial() {
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    checked(SetInformationJobObject(job.value, JobObjectExtendedLimitInformation, &limits,
                                    sizeof(limits)), "job_limits");
    SIZE_T size = 0;
    InitializeProcThreadAttributeList(nullptr, 1, 0, &size);
    attributes.resize(size);
    si.StartupInfo.cb = sizeof(si);
    si.lpAttributeList = reinterpret_cast<PPROC_THREAD_ATTRIBUTE_LIST>(attributes.data());
    checked(InitializeProcThreadAttributeList(si.lpAttributeList, 1, 0, &size), "job_list");
  }
  ~Trial() { DeleteProcThreadAttributeList(si.lpAttributeList); }

  ULONGLONG start(const Paths& p, HANDLE guard) {
    checked(UpdateProcThreadAttribute(si.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_JOB_LIST,
                                      &job.value, sizeof(HANDLE), nullptr, nullptr), "job_assign");
    PROCESS_INFORMATION pi{};
    auto command = quote(p.player);
    checked(CreateProcessW(p.player.c_str(), command.data(), nullptr, nullptr, FALSE,
                           EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED, nullptr,
                           p.root.c_str(), &si.StartupInfo, &pi), "launch_new");
    Handle process(pi.hProcess), thread(pi.hThread);
    auto frame = signalEvent(pi.dwProcessId, L"Frame");
    checked(ResumeThread(thread.value) != MAXDWORD, "resume_new");
    logStep("trial");
    HANDLE wait[] = {process.value, guard, frame.value};
    DWORD result = WaitForMultipleObjects(3, wait, FALSE, kStartupMs);
    require(result == WAIT_OBJECT_0 + 2, "startup_failed",
            result == WAIT_OBJECT_0 ? ERROR_PROCESS_ABORTED : result);
    const auto stamp = processStamp(process.value);
    limits.BasicLimitInformation.LimitFlags = 0;
    checked(SetInformationJobObject(job.value, JobObjectExtendedLimitInformation, &limits,
                                    sizeof(limits)), "job_release");
    return stamp;
  }
};

struct Swap {
  const Paths& paths;
  wstring oldId;
  wstring newId;
  Version oldVersion;
  Version newVersion;

  Swap(const Paths& p, const wstring& target) : paths(p),
      oldId(id(openPath(p.root).value)), newId(id(openPath(p.fresh).value)),
      oldVersion(payload(p.root)), newVersion(payload(p.fresh)) {
    require(oldVersion < newVersion && versionText(newVersion) == target, "target_version");
  }

  // TxF commits both renames or neither. No replace-existing or copy fallback.
  // An interrupted transaction is undone by Windows, even if both helpers die.
  void exchange(bool reverse, HANDLE guard = nullptr) const {
    const auto& p = paths;
    const auto& source = reverse ? p.backup : p.fresh;
    const auto& destination = reverse ? p.fresh : p.backup;
    auto deadline = GetTickCount64() + kRetryMs;
    while (true) {
      try {
        require(id(openPath(p.root).value) == (reverse ? newId : oldId) &&
                id(openPath(source).value) == (reverse ? oldId : newId), "changed_directory");
        require(payload(p.root, true) == (reverse ? newVersion : oldVersion) &&
                payload(source, true) == (reverse ? oldVersion : newVersion), "changed_version");
        auto tx = transaction();
        move(tx.value, p.root, destination, "rename_out");
        move(tx.value, source, p.root, "rename_in");
        require(!guard || WaitForSingleObject(guard, 0) == WAIT_TIMEOUT, "guard_exited");
        checked(CommitTransaction(tx.value), "commit");
        logStep(reverse ? "restored" : "swapped");
        return;
      } catch (Failure error) {
        if (GetTickCount64() >= deadline || (error.code != ERROR_SHARING_VIOLATION &&
            error.code != ERROR_LOCK_VIOLATION && error.code != ERROR_ACCESS_DENIED &&
            error.code != ERROR_TRANSACTIONAL_CONFLICT)) throw;
        Sleep(150);
      }
    }
  }

  void restore(HANDLE player) const {
    const auto& p = paths;
    if (WaitForSingleObject(player, 0) != WAIT_OBJECT_0) return;
    if (id(openPath(p.root).value) == newId) exchange(true);
    require(id(openPath(p.root).value) == oldId && payload(p.root) == oldVersion, "recovery_blocked");
    launch(p.player);
    logStep("relaunched");
  }
};

std::string receipt(const Paths& p, const wstring& stamp) {
  auto s = id(openPath(p.stage).value) + L"/" + id(openPath(p.root).value) + L"/" +
           id(openPath(p.backup).value) + L"/" + stamp;
  std::string bytes;
  for (auto c : s) bytes.push_back(static_cast<char>(c));
  return bytes;
}

void cleanup(const Paths& p, ULONGLONG stamp, const Version& current) {
  auto stage = openPath(p.stage);
  plain(stage.value, true);
  canonical(stage.value, p.stage);
  stageContents(p, {kHelper, L"ready", L"success", L"backup", L"update.log"});
  auto record = readFile(p.success, 256);
  auto prefix = receipt(p, L"");
  require(record.compare(0, prefix.size(), prefix) == 0, "receipt");
  auto first = number(wstring(record.begin() + prefix.size(), record.end()), MAXULONGLONG);
  if (!first || first >= stamp) return;
  readFile(p.ready, 0);
  require(payload(p.backup, true) < current, "backup_version");
  require(readFile(p.helper, 4 * 1024 * 1024) == readFile(join(p.backup, kHelper), 4 * 1024 * 1024),
          "backup_helper");
  auto tx = transaction();
  // Delete only the compiled allowlist. A late lock or unexpected file aborts
  // the transaction, retaining the complete backup for a later startup.
  const auto& entries = manifest().entries;
  for (auto it = entries.rbegin(); it != entries.rend(); ++it) {
    const auto path = join(p.backup, it->first);
    if (it->second) checked(RemoveDirectoryTransactedW(path.c_str(), tx.value), "clean_dir");
    else checked(DeleteFileTransactedW(path.c_str(), tx.value), "clean_file");
  }
  checked(RemoveDirectoryTransactedW(p.backup.c_str(), tx.value), "clean_backup");
  for (const auto& file : {p.helper, p.ready, p.success, p.log}) {
    checked(DeleteFileTransactedW(file.c_str(), tx.value), "clean_marker");
  }
  checked(RemoveDirectoryTransactedW(p.stage.c_str(), tx.value), "clean_stage");
  checked(CommitTransaction(tx.value), "clean_commit");
}

void started(const wstring& root, DWORD pid) {
  auto player = processAt(pid, join(root, kPlayer));
  auto current = payload(root);
  Handle frame(OpenEventW(EVENT_MODIFY_STATE, FALSE, eventName(pid, L"Frame").c_str()));
  if (frame) {
    checked(SetEvent(frame.value), "first_frame");
    return;
  }
  auto lock = lockUpdate(parent(root));
  auto stamp = processStamp(player.value);
  list(parent(root), wstring(kPrefix) + L"*", [&](const wstring& name) {
    if (!stageName(name)) return;
    Paths p{root, join(parent(root), name)};
    try {
      cleanup(p, stamp, current);
    } catch (Failure) {
      // Staging folders can belong to a different copy, a failed update, or
      // a still-locked backup. Never remove an unrecognized or partial tree.
    }
  });
}

void watch(const Paths& p, DWORD updaterPid, DWORD playerPid, const wstring& target) {
  require(processes().at(GetCurrentProcessId()) == updaterPid, "watch_parent");
  auto updater = processAt(updaterPid, p.helper);
  auto player = processAt(playerPid, p.player);
  auto armed = opened(OpenEventW(EVENT_MODIFY_STATE, FALSE, eventName(updaterPid, L"Armed").c_str()),
                      "watch_armed");
  auto done = opened(OpenEventW(SYNCHRONIZE, FALSE, eventName(updaterPid, L"Done").c_str()),
                     "watch_done");
  auto lock = opened(OpenMutexW(SYNCHRONIZE, FALSE,
      (L"Local\\SealPlayer.Update." + id(openPath(parent(p.root)).value)).c_str()), "watch_lock");
  openLog(p, OPEN_EXISTING);
  Swap swap(p, target);
  checked(SetEvent(armed.value), "watch_signal");
  HANDLE wait[] = {done.value, updater.value};
  DWORD result = WaitForMultipleObjects(2, wait, FALSE, kExitMs + kStartupMs + 4 * kRetryMs + 15000);
  if (result == WAIT_OBJECT_0) return;
  if (result == WAIT_TIMEOUT) {
    logStep("watch_timeout");
    auto hung = opened(OpenProcess(PROCESS_TERMINATE, FALSE, updaterPid), "hung_parent");
    checked(TerminateProcess(hung.value, WAIT_TIMEOUT), "stop_parent");
    require(WaitForSingleObject(updater.value, kRetryMs) == WAIT_OBJECT_0, "parent_exit");
  } else {
    require(result == WAIT_OBJECT_0 + 1, "watch_wait");
  }
  if (GetFileAttributesW(p.ready.c_str()) == INVALID_FILE_ATTRIBUTES) return;
  logStep("watch_recover");
  WaitForSingleObject(player.value, kExitMs);
  swap.restore(player.value);
}

void apply(const Paths& p, DWORD pid, const wstring& target) {
  auto lock = lockUpdate(parent(p.root));
  stageContents(p, {kHelper, L"new"});
  openLog(p, CREATE_NEW);
  checkSpaceAndAccess(p.root, 0);
  openPath(p.fresh, DELETE | FILE_LIST_DIRECTORY | FILE_ADD_FILE | FILE_ADD_SUBDIRECTORY);
  require(readFile(p.helper, 4 * 1024 * 1024) == readFile(join(p.root, kHelper), 4 * 1024 * 1024),
          "helper_copy");
  Swap swap(p, target);
  auto pinned = pinFiles(p.fresh);
  Players players;
  auto& player = players.running.emplace(pid, processAt(pid, p.player)).first->second;
  players.capture();
  const DWORD self = GetCurrentProcessId();
  auto armed = signalEvent(self, L"Armed");
  auto done = signalEvent(self, L"Done");
  auto guard = launch(p.helper, L" --watch " + to_wstring(self) + L" " + to_wstring(pid) +
                      L" " + quote(p.root) + L" " + target);
  HANDLE wait[] = {guard.value, armed.value};
  require(WaitForMultipleObjects(2, wait, FALSE, 10000) == WAIT_OBJECT_0 + 1, "guard_start");
  createFile(p.ready);
  logStep("ready");
  try {
    players.wait(guard.value);
    stageContents(p, {kHelper, L"new", L"ready", L"update.log"});
    Trial trial;
    pinned.clear();
    swap.exchange(false, guard.value);
    auto stamp = trial.start(p, guard.value);
    // The first frame has arrived and the player's job is released. A late
    // receipt failure must retain the backup and leave the working player up.
    checked(SetEvent(done.value), "complete");
    try {
      createFile(p.success, receipt(p, to_wstring(stamp)));
    } catch (Failure error) {
      logStep("backup_retained", error.code);
    }
    logStep("started");
  } catch (Failure error) {
    try {
      swap.restore(player.value);
    } catch (...) {
      logStep(error.step, error.code);
      logStep("recovery_blocked");
      throw;
    }
    checked(SetEvent(done.value), "complete");
    throw;
  }
}

int run(int argc, wchar_t** argv) {
  require(argc >= 2, "arguments");
  const wstring command = argv[1];
  const wstring exe = processPath(GetCurrentProcess());
  if (argc == 4 && (command == L"--check" || command == L"--started")) {
    wstring root = argv[2];
    require(equal(exe, join(root, kHelper)), "helper_location");
    validateRoot(root);
    if (command == L"--started") {
      started(root, static_cast<DWORD>(number(argv[3], MAXDWORD)));
    } else {
      payload(root);
      checkSpaceAndAccess(root, number(argv[3], MAXULONGLONG));
    }
    return 0;
  }
  const bool guard = command == L"--watch";
  require((guard && argc == 6) || (command == L"--apply" && argc == 8), "arguments");
  const wstring root = argv[guard ? 4 : 3];
  validateRoot(root);
  const Paths p{root, parent(exe)};
  require(equal(exe, p.helper) && equal(parent(root), parent(p.stage)) &&
          stageName(p.stage.substr(p.stage.rfind(L'\\') + 1)), "stage_path");
  auto base = lockDirectory(parent(root), 0);
  auto stage = lockDirectory(p.stage, FILE_ADD_FILE);
  plain(stage.value, true);
  auto pid = static_cast<DWORD>(number(argv[2], MAXDWORD));
  if (guard) {
    watch(p, pid, static_cast<DWORD>(number(argv[3], MAXDWORD)), argv[5]);
  } else {
    require(p.fresh == argv[4] && p.backup == argv[5] && wstring(argv[7]) == kPlayer, "arguments");
    apply(p, pid, argv[6]);
  }
  return 0;
}
}  // namespace

int wmain(int argc, wchar_t** argv) {
  SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
  SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32);
  try {
    return run(argc, argv);
  } catch (Failure error) {
    logStep(error.step, error.code);
    fprintf(stderr, "%s %lu\n", error.step, error.code);
    return error.code ? static_cast<int>(error.code) : 1;
  } catch (...) {
    logStep("internal_error");
    return 1;
  }
}
