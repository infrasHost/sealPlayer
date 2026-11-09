#include "child_window_guard.h"

#include <QEvent>
#include <QObject>
#include <QPlatformSurfaceEvent>
#include <QTextStream>
#include <QWindow>

#include <windows.h>

#include <commctrl.h>

namespace seal {
namespace {

// SetWindowSubclass identifies a subclass by its (callback, id) pair, and
// installing the same pair again only updates its reference data.
constexpr UINT_PTR kSubclassId = 1;

LRESULT CALLBACK childFrameProc(HWND hwnd, UINT message, WPARAM wParam,
                                LPARAM lParam, UINT_PTR id, DWORD_PTR) {
    switch (message) {
    case WM_NCCALCSIZE:
        // Skips Qt's window procedure and with it QWindowKit's filter
        // (child_window_guard.h). Only while it is a child window: QML hands
        // the video window over before WindowContainer embeds it, and a
        // top-level window keeps Qt's own handling.
        if (GetWindowLongPtrW(hwnd, GWL_STYLE) & WS_CHILD)
            return DefWindowProcW(hwnd, message, wParam, lParam);
        break;
    case WM_NCDESTROY:
        RemoveWindowSubclass(hwnd, childFrameProc, id);
        break;
    default:
        break;
    }
    return DefSubclassProc(hwnd, message, wParam, lParam);
}

void subclassWindow(QWindow* window) {
    const auto hwnd = reinterpret_cast<HWND>(window->winId());
    if (!SetWindowSubclass(hwnd, childFrameProc, kSubclassId, 0)) {
        QTextStream(stderr) << "sealPlayer-player: could not guard child "
                               "window frame, error "
                            << GetLastError() << '\n';
    }
}

// Re-installs the subclass on every HWND Qt creates for the window: the
// overlay's is created lazily, after QML hands the window over.
class SurfaceWatcher final : public QObject {
public:
    explicit SurfaceWatcher(QWindow* window) : QObject(window) {
        window->installEventFilter(this);
    }

protected:
    bool eventFilter(QObject* watched, QEvent* event) override {
        if (event->type() == QEvent::PlatformSurface &&
            static_cast<QPlatformSurfaceEvent*>(event)->surfaceEventType() ==
                QPlatformSurfaceEvent::SurfaceCreated) {
            subclassWindow(static_cast<QWindow*>(watched));
        }
        return QObject::eventFilter(watched, event);
    }
};

} // namespace

void guardChildWindowFrame(QWindow* window) {
    if (window == nullptr) return;
    new SurfaceWatcher(window); // owned by the window
    if (window->handle() != nullptr) subclassWindow(window);
}

} // namespace seal
