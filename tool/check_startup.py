"""Observe a manual Seal Player cold start on Windows. Keep the window untouched."""
import argparse
import ctypes as native
from ctypes import wintypes as win
from pathlib import Path
import sys
import time


class MonitorInfo(native.Structure):
    _fields_ = [('size', win.DWORD), ('monitor', win.RECT),
                ('work', win.RECT), ('flags', win.DWORD)]


def bind(library, name, result, *args):
    function = getattr(library, name)
    function.restype = result
    function.argtypes = args
    return function


if sys.platform == 'win32':
    user = native.WinDLL('user32', use_last_error=True)
    kernel = native.WinDLL('kernel32', use_last_error=True)
    bind(user, 'SetThreadDpiAwarenessContext', win.HANDLE, win.HANDLE)
    bind(user, 'FindWindowExW', win.HWND, win.HWND, win.HWND, win.LPCWSTR, win.LPCWSTR)
    bind(user, 'GetWindowThreadProcessId', win.DWORD, win.HWND, win.LPDWORD)
    bind(user, 'IsWindowVisible', win.BOOL, win.HWND)
    bind(user, 'IsHungAppWindow', win.BOOL, win.HWND)
    bind(user, 'GetWindowRect', win.BOOL, win.HWND, win.LPRECT)
    bind(user, 'GetClientRect', win.BOOL, win.HWND, win.LPRECT)
    bind(user, 'ClientToScreen', win.BOOL, win.HWND, win.LPPOINT)
    bind(user, 'MonitorFromWindow', win.HMONITOR, win.HWND, win.DWORD)
    bind(user, 'GetMonitorInfoW', win.BOOL, win.HMONITOR, native.POINTER(MonitorInfo))
    bind(kernel, 'OpenMutexW', win.HANDLE, win.DWORD, win.BOOL, win.LPCWSTR)
    bind(kernel, 'OpenProcess', win.HANDLE, win.DWORD, win.BOOL, win.DWORD)
    bind(kernel, 'QueryFullProcessImageNameW', win.BOOL, win.HANDLE, win.DWORD,
         win.LPWSTR, win.LPDWORD)
    bind(kernel, 'CloseHandle', win.BOOL, win.HANDLE)


def owner(window):
    pid = win.DWORD()
    user.GetWindowThreadProcessId(window, native.byref(pid))
    return pid.value


def matches(pid, exe):
    process = kernel.OpenProcess(0x1000, False, pid)
    if not process:
        return False
    try:
        path = native.create_unicode_buffer(32768)
        size = win.DWORD(len(path))
        return (kernel.QueryFullProcessImageNameW(process, 0, path, native.byref(size))
                and Path(path.value).resolve() == exe)
    finally:
        kernel.CloseHandle(process)


def wait_for_window(exe, timeout):
    print(f'Waiting for you to launch {exe}', flush=True)
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        window = None
        while window := user.FindWindowExW(None, window, 'FLUTTER_RUNNER_WIN32_WINDOW', None):
            pid = owner(window)
            if user.IsWindowVisible(window) and matches(pid, exe):
                return window, pid
        time.sleep(0.01)
    raise TimeoutError('No visible window for the specified executable')


def bounds(window, client=False):
    rect, origin = win.RECT(), win.POINT()
    if client:
        if not user.GetClientRect(window, rect) or not user.ClientToScreen(window, origin):
            raise native.WinError(native.get_last_error())
    elif not user.GetWindowRect(window, rect):
        raise native.WinError(native.get_last_error())
    return (origin.x + rect.left, origin.y + rect.top,
            origin.x + rect.right, origin.y + rect.bottom)


def observe(window, pid, seconds):
    info = MonitorInfo(native.sizeof(MonitorInfo))
    if not user.GetMonitorInfoW(user.MonitorFromWindow(window, 2), info):
        raise native.WinError(native.get_last_error())
    work = info.work
    print(f'PID={pid} rcWork=({work.left}, {work.top}, {work.right}, {work.bottom})')
    start = time.monotonic()
    samples = 0
    first = None
    while True:
        view = user.FindWindowExW(window, None, 'FLUTTERVIEW', None)
        for handle in (window, view):
            if not handle or owner(handle) != pid or not user.IsWindowVisible(handle):
                raise RuntimeError('Runner or Flutter view missing, hidden or replaced')
            if user.IsHungAppWindow(handle):
                raise RuntimeError('Windows reported a hung window')
        outer, client, flutter = bounds(window), bounds(window, True), bounds(view)
        elapsed = time.monotonic() - start
        samples += 1
        if first is None or outer != first or outer != client or outer != flutter:
            print(f'{elapsed:.3f}s outer={outer} client={client} flutter={flutter}')
        if first is None:
            left, top, right, bottom = first = outer
            if not (work.left <= left < right <= work.right and work.top <= top < bottom <= work.bottom):
                raise RuntimeError('Window outside monitor work area')
            if (abs(left + right - work.left - work.right) > 2 or
                    abs(top + bottom - work.top - work.bottom) > 2):
                raise RuntimeError('First visible window off center by more than 1 px')
        if not first == outer == client == flutter:
            raise RuntimeError('Window bounds changed or Flutter view does not fill the window')
        if elapsed >= seconds:
            print(f'PASS {samples} visible samples in {elapsed:.3f}s, stable bounds, no hung window')
            return
        time.sleep(0.01)


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        'Exit 0 on success, 1 on a failed check or timeout, 2 for invalid setup.'))
    parser.add_argument('exe', type=Path, help='path to the built SealPlayer.exe')
    parser.add_argument('--timeout', type=int, default=60, help='seconds to wait for first visibility (60)')
    parser.add_argument('--seconds', type=int, default=6, help='seconds to sample after first visibility (6)')
    args = parser.parse_args()
    if sys.platform != 'win32':
        parser.error('Windows is required')
    exe = args.exe.resolve()
    if not exe.is_file() or exe.name.lower() != 'sealplayer.exe':
        parser.error('Specify an existing SealPlayer.exe')
    if min(args.timeout, args.seconds) < 1:
        parser.error('Durations must be positive')
    mutex = kernel.OpenMutexW(0x100000, False, 'SealPlayer.SingleInstance')
    if mutex:
        kernel.CloseHandle(mutex)
        parser.error('Exit the running Seal Player instance, including the tray, before checking')
    if native.get_last_error() != 2 or not user.SetThreadDpiAwarenessContext(-4):
        parser.error(str(native.WinError(native.get_last_error())))
    try:
        observe(*wait_for_window(exe, args.timeout), args.seconds)
    except (OSError, RuntimeError) as error:
        print(f'FAIL {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
