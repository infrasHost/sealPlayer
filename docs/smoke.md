# Manual smoke checklist

Run after any change to `windows/runner/video_host.*`, `lib/player/mpv/`, or the libmpv version.
Record the date and result next to each item when you run it.

## Window architecture under test

mpv renders with `vo=gpu-next` + `gpu-context=d3d11` into a separate top-level window
(`SEALPLAYER_VIDEO_HOST`). That window is kept directly below the main window and matched to its
client area. The main window gets per-pixel alpha from `DwmEnableBlurBehindWindow` with an empty
region, so transparent Flutter pixels show the video.

Rejected approaches (do not retry without new information):

- Video as a child window of the main window: DWM does not blend sibling child windows. The video
  covers Flutter, or with `WS_EX_LAYERED` on the Flutter view, Flutter covers the video.
- `DwmExtendFrameIntoClientArea`: transparent pixels show the frame material, not the window behind.

## Phase 0 results (2026-11-25, Windows 11, one 3840x2160 display at 120 Hz)

| Check | Result |
|---|---|
| Flutter controls drawn over video, semi-transparent panels blend | Pass |
| SDR 1080p30 test source, 0 dropped frames | Pass |
| Dolby Vision profile 5 colors (hwdec d3d11va, 0 dropped frames) | Pass |
| Dolby Vision profile 8.4 plays | Pass |
| Move and resize: video window follows client area | Pass |
| Maximize: video window follows | Pass |
| Minimize hides video window, restore shows it | Pass |
| Close: process exits, no leftover process | Pass |
| Windows HDR off: mpv tone maps to bt.709 / gamma2.2 | Pass |
| Windows HDR on: mpv targets bt.2020 / PQ at the display peak (417 nit), DV P5, DV P8.4 and SDR sources, 0 dropped frames | Pass |
| HDR brightness and color as seen on the panel | Not tested (needs a human eye; screenshots are SDR captures) |
| HDR10 source, Dolby Vision profile 7 FEL | Not tested (no sample in the test library) |
| Borderless fullscreen: video window covers the screen, controls stay on top | Pass |
| Close from fullscreen: process exits | Pass |
| Alt+Tab and another window placed between the two | Not tested |
| Drag: video lags behind the window frame | Not tested (needs a human eye) |
| Multiple displays, DPI change | Not tested (one display) |
| Windows 10 | Not tested |
| ASS and PGS subtitles | Not tested |

## How to run the checks

```powershell
powershell -ExecutionPolicy Bypass -File tool/fetch_mpv.ps1
flutter run -d windows
```

Debug builds show a "Player debug" item at the bottom of the navigation pane. Paste a file path or
URL and press Open. To play a URL that carries a token without showing it, set `SPIKE_URL` before
launch and open the page. `SPIKE_START` sets the start position in seconds.

## Browsing checks (phase 2)

Run against a real server after changes under `lib/features/` or `lib/core/widgets/`.
Debug builds sign in without a typed password when `SEAL_DEBUG_SERVER` is set to
`url|userId|token` before launch; the token is not written to secure storage.

Results of 2026-11-26, Windows 11, real server:

| Check | Result |
|---|---|
| Home: hero, continue watching and one "latest" row per library show real data | Pass |
| Library page lists every library; poster wall shows posters, sort and filter boxes | Pass |
| Changing sort or a filter reloads the wall; infinite scroll loads the next 100 | Not tested |
| Search as you type, grouped by movies and series | Pass |
| Favorites: empty state | Pass |
| Favorites with items, people and collections; person page | Not tested |
| Movie detail; series detail with season tabs and episode list | Pass |
| Episode detail; favorite and watched buttons; switching seasons | Not tested |
| Play button reaches the bare player page and shows video (d3d11va, 0 dropped frames); back returns to the detail page | Pass |
| Servers page shows the server and its route; sign-in page renders | Pass |
| Sign in with a typed password; add, switch and remove routes and servers | Not tested |
| App log has no errors after the session | Pass |

## Playback checks (phase 3)

Run after changes under `lib/player/` or `windows/runner/video_host.*`.
Shortcuts: Space pause, Left/Right 5 s, Ctrl+Left/Right 30 s, Up/Down and wheel volume,
F and double-click fullscreen, Esc leave fullscreen (or the page), M mute, S screenshot,
[ and ] speed, N/P next and previous episode, PgUp/PgDn chapters.

Results of 2026-11-26, Windows 11, real server:

| Check | Result |
|---|---|
| Movie and episode play from the detail page; title, time and seek bar are right | Pass |
| Server shows the session (item, position, DirectPlay) while playing | Pass |
| Bars hide after 3 s of no input and return on mouse move | Pass |
| Letter shortcuts work with a Chinese input method active (S, F, N) | Pass |
| Screenshot lands in Pictures\Seal Player | Pass |
| Fullscreen covers the screen (0,0,3840,2160) and restores the old window size | Pass |
| Speed menu, subtitle menu, each opened once; choosing an embedded subtitle shows it | Pass |
| Opening a menu a second time (crashed until phase 4, see "Known engine problem") | Fail, fixed 2026-11-27 |
| Next episode button and N key load the next episode | Pass |
| Countdown card at the end of an episode, then automatic next episode | Not tested |
| Automatic reload after a dropped connection; error page after 5 failures | Not tested |
| Version switch, second subtitle, external subtitle file, audio track switch | Not tested |
| Chapters menu and marks (no test item with chapters was opened) | Not tested |
| Software decoding toggle, mute, volume wheel, play from start button | Not tested |
| Detail page and "continue watching" show the new position after leaving the player | Not tested |
| Closing the window while playing (no stop report is sent; the last progress report is up to 10 s old) | Not tested |

## Known engine problem: Material `Slider` on the player page

Do not put fluent_ui's `Slider` (a wrapper of Material's) on the player page. Use
`SealSlider` (`lib/core/widgets/seal_slider.dart`).

Found on 2026-11-27 with Flutter 3.44.4 and fluent_ui 4.16.1, on Windows 11 with a Chinese input
method running (which keeps Flutter's accessibility bridge active):

- With that widget on the player page, the process log fills with
  `Failed to update ui::AXTree` and the app crashes (exit 139) the second time any menu is opened.
  The Dart log shows `applyFocusChangesIfNeeded() should not be called during the build phase`.
- Reproduced with and without mpv, the video window and the input-method switch.
- With the widget replaced by an empty box: no errors, no crash (2 runs of 4 menu openings).
  Same build with the widget: crash every run.
- Wrapping it in `ExcludeSemantics`, removing tooltips, keeping the bars' semantics while
  hidden, a separate UI thread: none of these fixed it.
- The bug was already present in phase 3; the phase 3 checks opened each menu only once.

Why that widget does this is not established. To recheck after a Flutter or fluent_ui upgrade,
run the app from a terminal, open the subtitle menu four times, and look for `AXTree` in the output.

## Playback extension checks (phase 4)

Debug builds open a page at launch when `SEAL_DEBUG_ROUTE` is set, for example `/play/<itemId>`.
From Git Bash, also set `MSYS_NO_PATHCONV=1`, or the value is rewritten as a file path.

Results of 2026-11-27, Windows 11, real server:

| Check | Result |
|---|---|
| Opening and closing a menu four times in a row, three runs | Pass |
| "Skip intro" appears inside the server's intro marker and jumps to its end | Pass |
| "Skip credits" (no item with a CreditsStart marker was found on the test server) | Not tested |
| Subtitle menu lists the server's subtitles, second subtitle, online search and style | Pass |
| Subtitle style: size, position and white-on-black colours reach the picture; sliders apply while playing | Pass |
| Subtitle style: scale, font, bold, colours picked in the colour picker, shadow, delay, reset button | Not tested |
| ASS subtitles keep their own styling | Not tested |
| Playback starts at the `start` position of the route | Pass |
| Online subtitle dialog opens with the title and episode as keyword; says so when no key is set | Pass |
| Online subtitle search, download, zip contents, saved file listed next time (needs an API key) | Not tested |
| Danmaku panel opens and shows its settings | Pass |
| Danmaku loading, matching, drawing, blocking (needs a dandanplay AppId and AppSecret) | Not tested |
| Settings page shows audio device, passthrough, exclusive mode, fonts, mpv options, keys | Pass |
| Audio device list contents, passthrough to a receiver, exclusive mode | Not tested |
| Custom mpv options reach the player (seen on 2026-11-28 with `tls-verify`, before the app took that option over) | Pass |
| Reserved mpv options are reported as ignored | Not tested |
| Subtitle fonts folder is used by the player | Not tested |
| Route menu and switching routes while playing (the test server has one route) | Not tested |
| Typing Chinese in the dialogs' and panels' text fields during playback | Not tested |

## System feature checks (phase 5)

Results of 2026-11-28, Windows 11, real server. The workstation locked partway through, so the
later checks ran without the screen (see "Checking without the screen" below). A result marked
"measured" or "widget tree" was read from the running app and not seen on the screen.

Tray and window:

| Check | Result |
|---|---|
| The first close asks what to do; the three buttons fit on one line; "Exit" quits and is remembered | Pass |
| Close to the tray while playing, player opened from the detail page, a dialog open over it: both are popped, the server session stops, the window hides, the detail page is underneath | Pass (widget tree) |
| Close to the tray while playing, app launched straight into the player | Pass |
| The hidden window does not keep the keyboard focus (the input method bar goes away) | Pass |
| Tray icon, real right click: menu in the app's language; "Show" restores the window; "Quit" exits with code 0 | Pass |
| Tray icon, left click shows the window (posted message, not a real click) | Pass |
| No tray icon while the close action is "exit" | Pass |
| Exit during playback stops the session on the server | Pass |
| The close button still works after a restore has restarted the pages | Pass |
| A second launch exits at once and restores the minimized first window | Pass |
| Tray icon after an Explorer restart | Not tested |

Proxy and certificates:

| Check | Result |
|---|---|
| Manual proxy with the Emby switch off: playing makes no proxy connection | Pass |
| "Other services" on sends the Trakt request through the proxy; off does not | Pass |
| System mode shows the address set in Windows | Pass |
| Changing system, manual, direct applies to the next request without a restart | Pass |
| An address on this machine (127.0.0.1) never goes through the proxy | Pass |
| Proxy with a user name and password; a SOCKS-only system proxy; a PAC script | Not tested |
| Self-signed server, switch off: no request reaches it and the home page shows the error page | Pass (widget tree) |
| Self-signed server, switch on: home page and images load | Pass (widget tree) |
| Sign-in page: a refused certificate has its own message and an "Ignore and sign in" button; after the confirmation the next attempt reaches the server | Pass (measured) |
| The player follows the switch: on, the stream request reaches the self-signed server; off, mpv runs with `tls-verify=yes` and plays from a server with a valid certificate | Pass |
| Error page text for a refused certificate when already signed in | Not tested |

Trakt, backup, live TV and the settings page:

| Check | Result |
|---|---|
| Without a Client ID the sign-in button is off and a hint says why | Pass |
| A wrong Client ID gives an error dialog with Retry and Cancel | Pass |
| Sign-in with a real Trakt application; sync after an item ends and after "mark watched" | Not tested |
| Save a backup through the save dialog; cancelling does nothing | Pass |
| A backup holds servers, tokens, settings and keys; with a password the zip is AES-256 and 7-Zip opens it only with that password | Pass |
| Restore: separate messages for a missing password, a wrong password and a file that is no backup | Pass |
| Restore asks first and names the backup's time; cancel changes nothing; confirm replaces the settings and restarts the pages | Pass |
| WebDAV: upload creates missing folders; a wrong password and a missing backup have their own messages; an http address shows a warning (local test server) | Pass |
| The outcome appears under the buttons that were pressed and is scrolled into view at the default window size | Pass (measured) |
| Restore on another machine; a real WebDAV service | Not tested |
| Live TV on a server without channels shows the empty state | Pass (widget tree) |
| Channel grid, programme on air, playing and switching channels, the direct stream switch (the test server has no live TV) | Not tested |
| The settings content scrolls when it is taller than the window | Pass (measured) |
| Mouse wheel over the settings content | Not tested |
| "Clear cache" empties the list cache and says so | Pass (widget tree) |
| "Open folder" for the logs | Not tested |

Trakt's queue, token renewal and retry run in `test/system_test.dart` against a stubbed server.

Defects these checks found, all fixed; worth repeating after changes to the same code:

- Closing to the tray left the player running when it had been opened from another page. The
  page address stays at the page underneath; the top route is what tells.
- A WebDAV server on 127.0.0.1 was sent through the manual proxy.
- The outcome of a backup action appeared below the visible part of a short window.
- A first server with a self-signed certificate could not be added: the switch is in the
  settings, which are out of reach before a server exists. And with the switch on, the app
  could browse such a server but mpv refused to play from it.
- A Trakt entry added while a sync request was running stayed queued until the next one.

### Notes for repeating the tray checks

- Do not tap Alt before posting the tray message from a script. A lone Alt tap puts the window
  into system-menu keyboard mode, and the tray menu then does not open. A real click on the icon
  is not affected.
- The icon sits in the hidden-icons flyout by default. `Shell_NotifyIconGetRect` returns the
  chevron's rectangle until the flyout is open, so open the flyout and click in the same script.
- Find the window with `FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Seal Player')`.
  `Process.MainWindowHandle` can be a tooltip.

### Checking without the screen

While the workstation is locked the app presents no frames, screen capture fails and real key or
mouse input goes to the lock screen. Two things still work:

- Messages posted to the app window: `WM_CLOSE`, and the tray message `WM_APP + 1` with
  `WM_LBUTTONUP` or `WM_RBUTTONUP` as `lParam`.
- The Dart VM service. Start the app with `flutter run -d windows` and call `evaluate`; the
  debug exe started on its own answers "No compilation service available". Evaluate in the
  library whose private names are needed, for example the page's own file to reach its state
  class. Widget positions come from `RenderBox.localToGlobal`.

An expression that changes the app (a pop, a `setState`) can run while the framework is in the
middle of other work. One such pop failed with an assertion in `NavigatorState.pop` and left the
navigator locked. Hand the change to `Timer.run(...)` inside the expression instead.

The window reports another device pixel ratio while locked (1.5 against 2.0 here), so positions
from an earlier run do not apply.

### A server with a self-signed certificate

A local TLS front with a self-signed certificate that passes requests on to the real server is
enough for the certificate checks. It must answer stream requests itself, whatever their case
(Emby's own stream addresses are lower case), or it will try to read a whole film into memory.

mpv 0.42 checks certificates by default (`tls-verify=yes`). The app sets the option itself on
every load, from the certificate switch.
