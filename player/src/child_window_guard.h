#pragma once

class QWindow;

namespace seal {

/// Native video mode (docs/protocol.md §5.2): keeps QWindowKit's frame rules
/// for the player window off a Qt child window inside it (the mpv `wid`
/// window and the chrome overlay above it).
///
/// QWindowKit's app-wide native event filter answers WM_NCCALCSIZE for any
/// HWND while the hooked top-level window is handling a message, using the
/// top-level's rules. Child windows that are resized from inside such a
/// message (maximize, restore, resize, full screen) receive the Windows 11
/// top-border correction: their client area moves down by the visible frame
/// border (2 px at 150 % scaling) and is cut off by as much at the bottom.
/// QWindowKit 1.5.1 and its upstream main branch (2026-11) behave the same.
///
/// The fix subclasses [window]'s HWND so that, while it is a child window,
/// WM_NCCALCSIZE goes straight to DefWindowProc, which is all Qt itself does
/// for a window without custom margins; the message then never reaches the
/// filter. The subclass is installed now if the HWND exists, and again
/// whenever Qt creates a new one. GUI thread only; calling it twice for a
/// window is harmless.
void guardChildWindowFrame(QWindow* window);

} // namespace seal
