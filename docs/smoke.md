# Manual smoke checklist

Run after any change to `windows/runner/video_host.*`, `lib/player/mpv/`, or the libmpv version.
Record the date and result next to each item when you run it.

## Windows startup

- Quit Seal Player from the tray. Run `python -B tool/check_startup.py build/windows/x64/runner/Release/SealPlayer.exe`, launch that executable with the pointer on the intended monitor and leave the window untouched for six seconds. The observer checks centering in the work area, stable window, client and Flutter bounds, and responsiveness. It samples geometry only. Watch the edges for a white flash as startup gives way to network setup, sign-in or Home.
- Repeat on displays with different scaling. Launch again during startup and check that only one window appears. Move it, relaunch and restore from the tray. The window should keep its new position. Check maximize against the work area, player fullscreen against the entire monitor and restore against the previous bounds.

## Player pin and maximized frame (2026-12-03)

- On the isolated Win11 runner at 150%, toggle the round pin to the left of the player caption buttons. Both the main window and the video host acquire `WS_EX_TOPMOST`; cancelling clears both flags. The video remains below the Flutter controls with no visible intervening surface. Exiting playback while pinned returns to an unpinned browse window. The pin is not a saved preference.
- Maximize Home and the player: both clients match the 3840×2088 work area, without the app outline. All four mid-edge pixels of the maximized Settings shell match its background. Check the video HWND separately: disabling only the Flutter stroke still left a one-pixel DWM line (RGB 47,47,47) over the video. The render-only HWND needs `DWMWA_COLOR_NONE`. From the maximized, pinned player, F fills the 3840×2160 monitor without caption hit targets; Esc returns to the work area, still pinned. Restoring a normal window brings back the outline.
- Evidence in `build/pin-window/`: `pin-states.png` is a crop of the two real states; `player-max-final.png` is the full visible maximized player after the DWM fix. Input and capture probes do not set or clear topmost themselves.

## Per-account server actions and native window corners (2026-12-03)

- The picker replaces the former server-management page. Check a non-default row's menu: Edit exposes certificate trust and private upstream routing, Routes manages just that account's endpoints, and Remove confirms once. Check that cancelling a local edit leaves both accounts unchanged. The add and debug-player buttons are peers; release builds do not expose the debug action.
- Win11 at 150%: full-frame screenshots in `build/server-refine/` (`home-final.png`, `row-final.png`, `editor-final.png`, `fullscreen-native.png`). The earlier screenshot helper masked the corner pixels; it cannot prove corner clipping. This run captured unmasked pixels against a known backplate: the old window painted all four extreme pixels; the fixed browse window and restored video window reveal the backplate there. A real fullscreen video had square corners, no app outline, no caption hit targets, and the same screen-space rectangle as the main HWND and the monitor: (0,0)–(3840,2160). Win10 corners were not tested.
- Search, server selector, toolbar actions and dock share their base tint and blur. Check the search input's fill in idle, hover and focus states: transparent, with a visible focus border rather than a second Fluent fill. Static analysis and production/isolated Windows x64 Debug builds passed. Full suite: 254 passed, 2 skipped.

## Search, Settings and window controls (2026-12-03)

- On the isolated Win11 runner at 150%, toggling an empty search to all servers left Home visible. Committing text opened both account result groups; Back replaced the server picker and returned to Home. The compact search button opens the field in place. Widget tests cover IME composition, empty scope changes and returning from search.
- Settings uses a single background with grouped rows, a circular Back button and the same window controls as Home. Verified the 1280×720 and 480×650 logical layouts. The maximize hover capture shows a separate inset outline within the existing caption capsule. Home's hero opened the fixture detail page through View details, with Play on the detail page, not the hero.
- Full visible window captures: `build/ui-refinements/` (`scope-home.png`, `search.png`, `settings-hover.png`, `settings-narrow.png`, `dock-idle.png`, `dock-hover.png`). `caption-hover.png` is a detail from the full frame. In fullscreen the three button centers returned `HTCLIENT`; Esc restored the 1920×1080 window and all three native hit targets. Analysis and both Windows x64 Debug builds passed; 27 focused tests passed, full suite 254 passed and 2 skipped.

## UI-4: player controls and Windows UI acceptance (2026-12-03)

- `flutter analyze --no-pub` clean; `flutter build windows --debug --no-pub` passed; full suite 253 passed, 2 opt-in tests skipped. The opt-in disposable Edge panel test also passed separately. The broad HLS/TLS native suite was not rerun (its `build/offline-media-fixtures` inputs were absent). A separate UI-4 native media check used the bundled libmpv and mihomo: decoded the fixture, selected distinct primary and secondary subtitle IDs, sought near EOF and received the stop report.
- The isolated Windows 11 runner used the same product Dart code and native video host, two in-memory accounts, mock secure storage and loopback Emby. Set `SEAL_FIXTURE_MEDIA` to a directory containing the controlled 24-second `fixture.mp4`, `fixture.en.srt` and `fixture.zh.srt`; `SEAL_FIXTURE_LOCALE=zh` selects Chinese. Only the first home hero (`Northwind`) is playable. No real accounts or subscriptions were used.
- Eight native client captures, all 1280×720 logical at 150% DPI: home, account picker, multi-account library, settings, row actions, list preferences, account editor and the subtitle menu over actual video. At 440×600 the infrequent actions moved to More while subtitles and fullscreen remained directly reachable. `test/player_controls_test.dart` also covers 340px width, separate subtitle slots, menu pin callbacks and live programme information without a VOD timeline or speed control.
- Real SDR playback: English primary plus Chinese secondary, Space pause/resume, controls fading away while the frame counter kept advancing. F changed the physical client from 1920×1080 to 3840×2160; Esc restored the original client and window rectangle. Closing to tray stopped the fixture session and destroyed its video HWND before hiding; posting the tray callback to the same PID restored the browse window. This tests the tray callback, not a physical click on the Windows notification icon. Final fixture stderr: zero lines. Evidence in `build/ui4-evidence/UI-4-Windows.zip`, including the eight PNGs, narrow controls and the auto-hide recording.
- **Window-frame correction (2026-12-03):** The eight UI-4 images above used `GetClientRect` and `ClientToScreen`. They show Flutter content, not the full visible window, and cannot establish title-bar consistency. Rechecked on the isolated Win11 runner at 150% using DWM extended frame bounds. Home: 1920×1080 frame/client, no separate native caption. Settings and windowed player: 1924×1127 visible frame around a 1920×1080 client, with the client starting 45 physical pixels below the frame top. Player fullscreen: 3840×2160 frame/client, top inset 0; Esc restored the 45px inset. These are pre-fix measurements (`build/titlebar-check/`). For window appearance reviews, capture the visible frame on both sides of each route transition; label any client-only images explicitly.
- **Unified title bar, post-fix (2026-12-03):** Repeated the full-frame check on the isolated Win11 runner at 150%. Home, Settings, Licenses (Settings > About > Licenses and source), and the windowed player each had a 1920×1080 visible frame and matching client, with zero top inset. The server manager at 440 logical pixels wide also had zero inset (660×930 physical). Settings maximized to the 3840×2088 work area and restored. The player entered 3840×2160 fullscreen and Esc restored its original 1920×1080 frame without a separate caption.
- In Settings, Licenses, server management and windowed playback, `WM_NCHITTEST` returned `HTMINBUTTON`, `HTMAXBUTTON`, and `HTCLOSE` at the visible buttons, and `HTCAPTION` in the draggable title space. In fullscreen, with playback controls hidden, or under the close confirmation, the same three positions returned `HTCLIENT`. Waking controls, cancelling the dialog, and returning home restored button hit tests. Full-frame PNGs and measurements: `build/titlebar-unified/` (`geometry.jsonl`, `hits.jsonl`).
- Post-fix checks: 18 focused tests passed; full suite 254 passed, 2 opt-in tests skipped. Static analysis was clean; production-entry and isolated Windows x64 Debug builds passed. This check did not cover Win10, other DPI settings, or system Snap.
- Not verified in this pass: HDR/Dolby Vision output or color on a panel, Win10, 100%/125% or cross-monitor DPI, system Snap, physical tray-icon input, live TV streams, playing through a real server route change, real online subtitles/danmaku services or spoken screen-reader output. Prior checks are dated separately below; no release build or publication is implied.

## UI-3: server management and settings (2026-12-03)

- `flutter analyze --no-pub`: no issues. `flutter test --no-pub --reporter expanded`: 249 passed, 2 skipped (opt-in native media and panel browser). `flutter build windows --debug --no-pub`: built `build/windows/x64/runner/Debug/SealPlayer.exe`. The production entry point was built, not launched against a user profile.
- Windows 11, 150% DPI. Rebuilt the isolated runner from the same `lib` tree using `tool/ui1/main.dart` and `--dart-define=UI2_ACCOUNTS=true`. Used loopback Emby fixtures, a local mihomo instance, in-memory logins and a mock secure store. Captures are from the PID-checked client area, not the desktop.
- At 1024×690 logical pixels, exercised the picker, list preferences, compact rows, nested Esc and Enter to reopen. Opened the non-default account's routes and editor. The password started empty and masked typed input. Cancel discarded the draft alias and left the default account selected. Removing the non-default fixture account required one confirmation naming the account; the default remained signed in and selected.
- Opened app settings from the top bar. At 1024×690, all seven categories were visible in the left navigation. At 560×690, used the in-page selector to switch from General to Network. Started a second isolated run with `SEAL_FIXTURE_SETUP=1`; the migration gate masked the fixture upstream and displayed both proxy choices at 320×740. The gate was not confirmed; no fixture media requests occurred.
- Found and fixed two long-label overflows: the migration wizard in the full suite (26 pixels) and the per-account route dialog on Windows (132 pixels). Retested both. `test/server_editor_test.dart` now checks that the route option fits and updates only the chosen account. Original-resolution PNGs and the build/test logs are under `build/ui3-evidence/`; `UI-3-Windows.zip` contains the selected screenshots.
- **Windows accessibility retest:** before the fix the open picker exported only two unnamed MSAA containers; returning home did not recover the tree. The search field and scope toggle, and the account row and its menu, now expose separate actions. Tested cold start and migration-gate entry, including resizing from 390 to 1024 logical pixels. Both isolated runs ended with zero `Failed to update ui::AXTree` errors. After the fix: 250 tests passed, 2 skipped; static analysis and the Windows x64 debug build passed.
- Using the Windows `IAccessible` default action (not pointer clicks), switched to all-server search, returned home, opened the server picker, opened the non-default account’s menu, edited and cancelled. Checked the resulting controls after each action: 17 nodes in the picker, 27 in the editor, and a restored search field, scope toggle and current account after cancel. Evidence: `build/ax-fix/ok-*.msaa.txt`. This verifies the native interface, not Narrator/NVDA speech. Production credentials, real subscriptions, media decoding and HDR were not exercised.

## UI-2: account-scoped browsing and explicit all-server search (2026-12-02)

- Windows x64 debug build and `flutter analyze --no-pub` passed; full Flutter suite: 244 passed, 2 skipped. The isolated Windows fixture (`tool/ui1/main.dart`, `--dart-define=UI2_ACCOUNTS=true`) uses two loopback servers and in-memory logins. Captured the two library rows and search scope menu at 1280×800 logical pixels, 150% DPI (`build/ui2-evidence/library-accounts.png`, `scope-menu.png`). No user servers, subscriptions or personal profile were used.
- `test/account_browse_test.dart`: same-host accounts with identical item and library IDs. Checked opt-in query fan-out, late results, independent cached/offline rows and retry, source-bound navigation/favorite writes, search return and reset, missing-account handling, remembered version, alternate-route client and playback stop report with B's credential. A remains the default.
- Search scope refinement: the search suffix is now a single toggle with localized current/next-action tooltips. A real pointer click in the isolated 150% DPI Windows fixture switched to all servers and focused the field (`build/ui2-evidence/scope-all-single-click.png`). The focused 28-test run covered toggle round trips, refresh request counts, rotation in progress and reduced motion; analysis and the Windows x64 debug build passed.
- Playback reporting verified against a stub adapter. This is not an end-to-end decode/seek/route-switch test on a live media stream. No release or UI-3 changes.

## UI-1: browse window and home (2026-12-02)

- Windows x64 debug application: compiled. `flutter analyze --no-pub`: clean. `flutter test --no-pub`: 240 passed, 2 skipped; skips do not establish playback/device coverage.
- Widget checks cover a single search field, committed Chinese IME text, fixed bottom navigation in a narrow window, server management access, home refresh, carousel actions, reduced motion and navigation into a library and its details. These checks are not native pointer, Snap or HDR tests.
- Native smoke fixture: `tool/ui1/main.dart` uses in-memory Hive, generated images, a loopback Emby fixture and the instance-local network core. No user server or subscription is needed. Test the isolated runner, not a second launch of the production binary against the user's profile.
- Windows 11 at 150%: captured the isolated native home at 1280×720 and 480×720 logical pixels (`build/ui1-evidence/final-home.png`, `final-narrow.png`). A real pointer click on maximize set `IsZoomed=true`; clicking restore returned to 1920×1080 physical pixels; minimize set `IsIconic=true`. After restoration the pointer dragged the window from (20,20) to (125,80). These checks used the repository runner changes, not a test-only caption handler. Tray close/restore, multi-monitor DPI changes, Windows 10 and HDR playback were not verified in this run.
- Top-bar revision (Windows 11, 150%): minimize, maximize/restore and close share one glass capsule. Real clicks minimized, maximized, restored, and opened the existing close-action prompt. At 480 logical pixels search collapsed to an icon; clicking opened a focused text field without the bottom highlight. Evidence: `build/ui1-evidence/topbar-wide.png`, `topbar-compact.png`, `topbar-search-focused.png`, `topbar-close-confirm.png`. Windows debug build and analysis passed; all 13 browse tests passed.
- Only the current server is searchable in UI-1. Multi-server browsing and explicit search across servers are not part of this gate.

## mihomo phase 1: dependency identity and native media (2026-12-01)

**Gate decision (2026-12-02): the user accepted the guest media playback checks and started phase 2.** DNS attribution and whole-app bypass testing are deferred, not passed. The entries below are chronological phase-1 receipts. Authenticated HTTP and all eight round-two media scenarios have passing guest evidence (five initial passes plus three targeted retests). The guest used synthetic media and a one-use credential, not a real server or subscription.

| Check | Result / evidence |
|---|---|
| Baseline | `feat/mihomo-network` in a separate worktree from `a9ce30bea420cdab2e10af7e9c38b1cc9d947866`. The primary checkout stays on `main`. |
| mihomo Windows amd64-v1 | **Pass (identity).** Downloaded the official Alpha asset. Archive and EXE SHA-256 match [the lock](../tool/mihomo-phase1.lock.json). `go version -m` inspected the file without execution: `GOOS=windows`, `GOARCH=amd64`, `GOAMD64=v1`, `go1.26.11`, `vcs.revision=faf5a5e0a2d72a31bac4de4f50e4f2250312fd23`, `vcs.modified=true`. See [upstream build](https://github.com/MetaCubeX/mihomo/actions/runs/46402466362) and [fixed workflow](https://github.com/MetaCubeX/mihomo/blob/faf5a5e0a2d72a31bac4de4f50e4f2250312fd23/.github/workflows/build.yml). |
| Rebuild / source | **Not proven reproducible.** Upstream uses its patched Go and copies the builder's CA bundle into the checkout before compilation. The revision and EXE hash identify the binary; the revision alone does not describe its complete source. Lock contains API-reported hashes for upstream toolchain/vendor assets; these two archives were not downloaded. Account for the CA input, toolchain and accompanying source before distribution, or produce and reverify a controlled build. Do not silently substitute newer rolling Alpha assets. |
| Official metacubexd | **Pass (identity).** `v1.278.1` resolves to `06ed83e2259eea25a2f6d5aa7a92bf2c8689c23c`. Downloaded `compressed-dist.tgz`, matched release SHA-256, compared all **161 of 161** regular files to Git blobs in `gh-pages` commit `6bdc7e7ea193bdea0c20fcb93855076b7c40377a`. Only `.nojekyll` and `CNAME` are exclusive to the deployed Git tree. [Static asset job](https://github.com/MetaCubeX/metacubexd/actions/runs/46496620947/job/142123302914) succeeded; whole workflow did not pass. Node version is from job output; pnpm version is the source package-manager pin. Panel not executed. |
| libmpv | **Pass (identity).** Fresh download of the existing [pinned archive](../tool/fetch_deps.ps1) matched its SHA-256. The extracted DLL and primary checkout DLL both matched the lock's `libmpv.binarySha256`. This is not a playback test. |
| Probe safety | **Pass on host.** Python 3.12 loads [the VM probe](../tool/probe_mihomo_media.py) with `--help`. Running it on this physical host with nonexistent binary paths is rejected by the guest check before file access or process launch. Windows Sandbox not installed; VMware reported `Total running VMs: 0`; no private VM was started. |
| Offline fixture rehearsal | **Pass (files only).** [Fixture generator](../tool/make_mihomo_fixtures.py) with local FFmpeg 7.1 produced a seekable MP4, a master playlist with two fMP4 segments and an initialization object, a two-segment AES-128 HLS playlist with a throwaway key, and an SRT. All three video paths decoded to 32 frames each without using the network. Prepare these test inputs in a fresh ignored directory with `python -I tool/make_mihomo_fixtures.py build/offline-media-fixtures --ffmpeg <path-to-ffmpeg>`. Do not distribute the generated files. This does not test a TLS endpoint, HTTP ranges, libmpv, or mihomo. |
| Shipped DLL cross-check | **Pass (bytes only).** Streamed `libmpv-2.dll` directly from the 2.1.1 portable release ZIP. Its SHA-256 matches both the staged test DLL and the lock. Rechecked the core archive, EXE member, staged EXE, Go build fields, panel archive, and pinned mpv archive against their expected identities. |
| Guest authenticated HTTP, 2026-12-02 | **Pass for these three requests.** VMware Windows 11 x64 build `26300`, portable Python `3.14.4`, probe exit `0`. Guest and binary hash guards passed. No credentials: `407`; authenticated control: fake upstream only. After the probe cleared control counts, the native WAV (`/media.wav`), external subtitle (`/sub.srt`), and MP4 (`/seek.mp4`) each reached the fake upstream once and the direct origin zero times. Native audio, video and external subtitle track checks passed. Loading the file named `seek.mp4` is not a seek test. |
| Guest round 2, 2026-12-02 | **5 PASS, 2 INCONCLUSIVE, 1 FAIL.** User's `RESULT-2.txt`, Windows build 26300 / Python 3.14.4. Guest guard, binary hashes and authenticated control OK. Trusted HTTPS and HTTP-to-HTTPS redirect reached media EOF. Both HLS cases reached EOF: master, media playlist, init and both fMP4 segments; encrypted playlist, AES key and both TS segments. With the test core stopped, a fresh HLS load was rejected with zero fixture connections. No direct-origin connection was reported in these cases. |
| TLS negative cases | **INCONCLUSIVE, not accepted media.** Both the direct request to the untrusted port and the redirect from the trusted fixture returned `load-rejected` and opened one tunnel to the untrusted port. Neither reported a GET for the untrusted media or a certificate-specific alert. The redirect case also recorded the expected GET at the trusted fixture. The cause of rejection is not established. |
| Range/seek | **FAIL against the test criterion.** Native `seek-position`, two upstream WAV requests, no `distant range` counter. The probe only counts a Range whose start offset maps to 495–505 s; it does not report other start/end offsets. The trace neither proves a matching 206 after the seek nor establishes that the player bypassed the proxy. |
| Remaining coverage | Production Emby per-origin certificate exceptions, credential forwarding and process/DNS attribution were not tested. Phase 1 remains open. |

### Round 2 guest kit (results above)

`tool/pack_mihomo_round2.py` reuses the verified round 1 ZIP and offline sample media. Extract the independent `SealPlayer-Phase1-Round2-Win64.zip` into a fresh writable guest folder. Disconnect guest network adapters, run `RUN-2.cmd` without elevation, and return `RESULT-2.txt`. No system certificate installation. Test CA keys are created for this run only; mpv receives just the trusted test CA file. The virtual ten-minute WAV is generated on demand rather than distributed.

The eight verdicts cover trusted HTTPS, HTTP to HTTPS redirect, untrusted TLS on a different port, redirect to that untrusted port, HLS master/fMP4, AES-128 HLS, seek to 500 s with a matching distant Range, and a fresh read after stopping this test's core. Positive media probes require native track discovery and end-of-file (or seek position) plus fixture counters, with no direct TCP accepts. TLS negative cases require a successful trusted control and a certificate alert. A timeout or missing evidence is not a pass. This is not the production per-server Emby exception, credential-forwarding, or PID/DNS test. On the host only the archive, pure verdict logic, Range parser, portable imports, and in-memory TLS fixture trust were checked; the host did not launch mihomo/libmpv.

### Three-case retest (3 PASS, Windows build 26300 / Python 3.14.4)

The user's `RESULT-2R.txt` confirms base and patch hashes, guest isolation checks, 407 and authenticated control. Both the other-port URL and the redirect to it produced EOF / load rejected / EOF with the same endpoint and certificate as the second CA was trusted / removed / trusted again. Target GET counts were 1 / 0 / 1 for both; redirect GET counts were 1 / 1 / 1 on the redirect path. No direct fixture connection was reported. For the 500 s seek, the upstream saw `Range: bytes=95993900-` after the command and returned `206` with `Content-Range: bytes 95993900-115200043/115200044`; the server wrote 884736 target bytes. The native reader reached seek EOF with 768000 decoded bytes and detected the target-only audio marker. This supersedes the three original non-passing verdicts for these fixtures, not the original run itself.

The additive `SealPlayer-Phase1-Round2-Retest.zip` is for the exact second guest kit. Copy its five files next to `RUN-2.cmd`, disconnect guest adapters, run `RUN-2R.cmd` and return `RESULT-2R.txt`. It does not replace the earlier scripts or report. Each TLS URL is read three times on the same running fixtures (both CAs trusted, only the first CA trusted, both trusted again). A rejected middle load alone cannot pass. For the seek, a unique test tone occurs only near 500 s; require a post-command nonzero byte-range start, a 206 response carrying target bytes over the fixture upstream, and evidence of the tone in libmpv's decoded audio. No store writes, no production server or credentials. The prepared patch's archive, trust controls and evidence predicates were checked offline, not a guest run.

### Origin/ownership probe (guest result: four origin checks and sampled MP4 PID chain passed)

User's `RESULT-ORIGIN.txt`, Windows build 26300, Python 3.14.4: exception off rejected the untrusted source, exception on played to EOF with both synthetic Emby headers at its own origin. Redirect to a foreign untrusted port was rejected before its GET; redirect to a normally trusted foreign port played to EOF, foreign GET=1 and foreign marker=0. Each of the four controlled MP4 cases sampled the native reader to Dart, Dart to core, and core to upstream edges (core PID 5084). These are fixture results, not a released-app or machine-wide guarantee.

Named native HTTP played to EOF with the two expected sampled TCP edges, but its upstream hostname count could not be recovered from this report. The issued probe wrote a singleton tuple key and read a string key; the old `named-upstream=0` is not evidence for or against forwarding the hostname. The guest account also could not start the DNS event trace; no elevation was attempted and DNS attribution remains inconclusive independently of the counter bug. The additive `SealPlayer-Phase1-Named-Retest.zip` runs only the named request, with a corrected hostname counter, via GET count and direct TCP count. Extract next to `RUN-ORIGIN.cmd`, keep guest adapters disconnected, run `RUN-NAMED.cmd` without elevation and return `RESULT-NAMED.txt`. Previously passing cases need no rerun; a named HTTP pass is not a DNS attribution pass.

**Named HTTP retest: PASS; native DNS attribution: INCONCLUSIVE.** The user's `RESULT-NAMED.txt` (Windows build 26300, Python 3.14.4) reports guest/binary/authentication checks OK and native `media-eof`. The corrected fixture counted one upstream hostname match, one upstream media GET and zero direct TCP connections to the fixture origin. TCP sampling observed native PID 796 connected to the proxy and core PID 8520 connected to the upstream. This supersedes the prior unproven hostname count, not the DNS verdict. DNS tracing was unavailable to this guest account, with no escalation attempted; there was no DNS event evidence to attribute queries or exclude an independent lookup. Repeating the same run under unchanged observation conditions is not required. At the time of this receipt phase 2 had not yet started; the subsequent gate decision is recorded above.

`pack_mihomo_origin.py` creates an additive ZIP for the existing round-two + retest directory. Disconnect all guest adapters, run `RUN-ORIGIN.cmd` without elevation, return only `RESULT-ORIGIN.txt`. The real Flutter client and the standalone Dart reader share `matchesTlsEndpoint`, `serverHttpClient` and `EmbyCredentials`; the reader is a phase-one feasibility probe, not the shipped playback session. It exposes only a one-shot synthetic MP4 handle to the shipped DLL and makes a fresh credential decision per hop through the real core. Four cases separate own-origin exception off/on, redirect to an untrusted foreign port, and redirect to a normally trusted foreign port which must receive media GET but neither synthetic Emby header nor token. This does not implement a production HLS or live relay.

The guest samples IPv4 TCP owners for the native reader, Dart reader and core; a sampled positive MP4 chain and fixture counts are required. A separate named HTTP fixture and a same-native-PID positive DNS control are observed with a short, process-owned DNS-client ETW session, stopped after that check. No persistent Windows logging channel or network settings are changed. Missing permissions, missing positive control, or ambiguous resolver ownership do not prove absence of direct DNS. Return only the summary, never trace files. Static review: the released `_load()` sets TLS policy for the initial load rather than per nested request; `_isSameServerHost()` checks host/port, not scheme. The fixture does not certify the released app's redirects, live URL builder, or every process connection. Keep these as production integration gates.

### Resume in a disposable Windows x64 guest

1. Prepare Python 3.11+ and the verified EXE/DLL in separate directories. Put the script and lock together outside those directories. Disconnect guest network adapters; keep loopback. Do not use a personal VM without explicit authorization or change host settings.
2. From the trusted project directory inside that guest, run `python -I tool/probe_mihomo_media.py <absolute-core-exe> <absolute-libmpv-dll>`. The probe refuses an unrecognized guest or an active network adapter and verifies both binary hashes before launch. It uses synthetic WAV/SRT resources, ephemeral loopback ports and a one-use proxy credential. It expects an unauthenticated 407 and an authenticated control request. For the native test both fixture paths must reach the fake upstream, never the direct origin. Record pass/failure, counts and guest build; do not capture credentials.
3. The small probe is **only** the cleartext HTTP gate. Finish separate actual-DLL runs with a valid TLS fixture, matching and nonmatching Emby origins, foreign HTTPS subtitle, same host/different TLS port, redirect, Range/seek, and HLS master/media playlists, segments, keys and initialization objects. Use local fixtures and test-only trust material, never a host trust-store change or a real server token. Verify actual accepted/rejected reads, not `http-proxy` / `tls-verify` property values.
4. Cross-check guest connection ownership and origin counts against the expected core/fixture endpoints. Repeat with proxy unavailable or authentication rejected: business requests must fail rather than reach the origin directly. Preserve only synthetic target labels, counts and process ownership. If native transport cannot meet the gate, verify the controlled media reader described in the approved plan on the same fixtures. Do not mark phase 1 complete or begin phase 2 until results are recorded and limitations resolved.

## mihomo phase 2: Windows lifecycle, setup and upgrade (2026-12-02)

- Windows 11 x64 development host: `flutter analyze --no-pub` passed. The full `flutter test --no-pub` run passed **175 tests**. `flutter build windows --release --no-pub` built `SealPlayer.exe` with `mihomo/mihomo.exe` matching the locked SHA-256. No installer or release was produced for this phase.
- Real pinned-core checks (`test/network_core_test.dart`): startup requires PID-owned IPv4 loopback listeners, denied and accepted control requests, a 407 and one authenticated data request to the fixture. Two instances used different ports and credentials. Stopping one closed its listener without stopping the other; both session directories were removed after shutdown.
- A local HTTPS subscription initially failed TLS without a GET. After trusting only the ephemeral test CA in the test isolate (not Windows), an HTTPS-to-HTTP redirect produced zero cleartext requests. An HTTPS redirect loaded two synthetic nodes. The HTTPS fixture saw no proxy authorization header; the business gate stayed closed until confirmation. The second node survived owner restart with the subscription source stopped. No external servers or real subscription were used.
- Widget/state tests (`test/network_boot_test.dart`): missing and malformed profiles stay offline, a confirmed direct profile starts automatically, an upgrade with stored server and queued Trakt data does not construct the router or Trakt provider before readiness, and failed startup does not clear the old manual address. Lifecycle tests cover a single automatic retry then offline failure, and shutdown during a pending secure write. Backup privacy and job-ownership checks run in the same suite. The Chinese first-run form was also rendered at 960×680; the English migration form was exercised at 800×600 with scrolling.
- Scope of evidence: local fixtures and automated tests, not an installed 2.1.1-to-new-version upgrade, an end-to-end desktop/tray playback run, a Win10 run, or proof of all-process routing. Native media feasibility is recorded separately above. DNS/bypass attribution remains deferred. Windows PAC/WPAD are not executed; settings without a representable static route require another choice. The app does not write Windows proxy settings.

## mihomo phase 3: production media path (2026-12-02)

Windows 11 x64 development host, no desktop input or system proxy/trust changes. `test/media_playback_native_test.dart` runs the production `PlaybackSession` and real libmpv with null audio/video outputs; the native window channel and Emby metadata/report endpoints are test doubles. The media bytes are served by local HTTP/HTTPS fixtures through the pinned mihomo, not by the Emby stub.

- An HTTPS Emby stream with its per-origin certificate exception redirected to a different HTTP origin. The signed query survived, while the foreign origin received neither Emby header, the echoed Emby token, nor proxy authentication. With the exception disabled the same HTTPS fixture was refused. A redirect to a different self-signed HTTPS port produced zero GETs there.
- Native MP4 playback advanced to EOF. The first run selected two distinct native subtitle track IDs, then replaced the primary track with a local SRT while retaining the secondary. Reopening the item invalidated the old capability; EOF invalidated the replacement. Start and stop reports reached the control-plane stub.
- With the production relay and load command, the shipped DLL read master/variant fMP4 HLS (init and both fragments), AES-128 HLS (key and both TS segments), and a changing live playlist (refetched before ENDLIST). All three advanced in media time and reached EOF. Seeking a throttled ten-minute WAV to 500 seconds triggered a new real 206 starting beyond byte 94,000,000 and the native position advanced beyond 500 seconds.
- A separate real core configured with a manual HTTP upstream played MP4 to EOF. Only the designated upstream served its bytes; the independent media fixture saw no additional MP4 request. After stopping the core a new relay load failed with no source request. These are fixture results, not system-wide DNS or bypass attribution.
- To reproduce in Git Bash: first build Windows Release and generate the synthetic inputs using `tool/make_mihomo_fixtures.py` in `build/offline-media-fixtures`. Run `PATH="$PWD/build/windows/x64/runner/Release:$PATH" SEAL_NATIVE_MEDIA=1 flutter test --no-pub test/media_playback_native_test.dart`. Without the opt-in the native test is skipped. Full suite with opt-in: 203 passed; static analysis clean. No claim about real-server latency, D3D/HDR presentation, Win10, or non-media phase-three coverage.

## mihomo phase 3: non-media business clients (2026-12-02)

Windows 11 x64, build 26300. `test/business_network_test.dart` runs the production HTTP transport and service clients with the pinned core. The HTTPS origins and the upstream listen only on loopback. Trakt's destinations are substituted before dispatch, not its adapter. Credentials and test CAs are generated per run; no live accounts, Windows trust-store changes or desktop input are needed.

- Emby login succeeds only after opting in to the fixture's untrusted certificate. Same-origin GET redirects keep authentication. Port-changing and HTTPS-to-HTTP redirects send neither Emby header; the unrelated self-signed port sees zero GETs. A redirect containing the Emby token is refused before contacting its target. A redirect loop stops after the initial request and five redirects. A 307 login response is not followed.
- The production artwork service reads the CDN bytes and ETag, preserves repeated signed query parameters, handles a conditional 304 with an empty stream, and refuses the untrusted CDN port. The origin checks saw zero proxy authentication or local routing/TLS metadata on business requests.
- The fixture validates dandanplay's signature; OpenSubtitles and ASSRT each return a search result, resolve a file and deliver its bytes. WebDAV sends the expected backup bytes, handles a 409 by issuing MKCOL then PUT, downloads matching bytes, and does not follow a 307 upload redirect. Trakt performs the device-code exchange, reads the username, refreshes an expiring token and submits history. Recording a watched item immediately after sign-in exposed an empty queue flush that swallowed the first send; the regression now passes without a delay.
- With the old core still alive, publishing a different verified core interrupts an in-flight login, WebDAV PUT and Trakt history POST after their origins receive them. Recovery permits a fresh read; none of those writes is sent again during recovery. The interrupted history entry remains queued (not marked delivered). With no endpoint published, an attempted read does not change any origin counter.
- Separate HTTP route controls keep two TCP ports **bound but not listening** on an address assigned to the test PC. For the same RFC1918 destination, default Emby fails with zero upstream reads, while opt-in Emby succeeds at the node on both ports. WebDAV succeeds at the node with other-service proxying on, and fails without increasing the node count with it off. A loopback origin succeeds with Emby opt-in and zero node reads; stopping the core blocks the same request with no new origin hit. This does not establish a successful connection to a listening LAN server; no LAN listener is opened. The private-address case skips on hosts without an assigned RFC1918 address; it ran on this host.
- Final gates: `flutter analyze --no-pub` clean; `flutter build windows --release --no-pub` succeeded; full `flutter test --no-pub` with `SEAL_NATIVE_MEDIA=1` and the Release DLL on PATH: **207 passed**, including real libmpv playback. Both Release binaries (`mihomo/mihomo.exe` and `libmpv-2.dll`) match the SHA-256 pins in `tool/mihomo-phase1.lock.json`. These are local fixture results, not live service compatibility, private-name/IPv6 data-plane verification, or process-wide bypass/DNS attribution. No installer or release was produced.

## mihomo phase 4: subscriptions and native network settings (2026-12-02)

Windows 11 x64, build 26300. Local synthetic subscriptions only; no public conversion service, live subscription, system proxy change or system certificate installation.

- `test/subscription_management_test.dart` runs the pinned core with two counted upstreams, a local HTTPS subscription server, gzip responses and an HTTPS 204 fixture in place of the fixed public latency endpoint. Both enabled sources were refreshed through the current node even with other-service proxying off. The disabled source received no request; disabling the timer made a due check produce no new traffic. Tests invoke the due check rather than waiting 24 hours.
- A refresh removed the selected node. With playback marked active, the current business endpoint and selected node stayed unchanged. After playback, the next due check verified a replacement from the same group and promoted it. Missing groups, an empty list, oversized decompressed data, failed HTTPS probes and a simulated snapshot write failure left the previous saved profile and published endpoint unchanged. The real media suite separately verifies playback; the deferral fixture uses the playback-state seam, not a running video.
- The startup fixture checks subscription bootstrap and candidate validation through the selected node. Restarting with the source stopped still loads the cached profile. Group tests cover explicit select/url-test/fallback membership, nested references, cycles, duplicates and unsupported control fields. Groups are used as ordered node sets; subscription-supplied probe URLs and schedules are not executed. URI import is an allowlist, not universal compatibility with every mihomo protocol or provider.
- `test/network_snapshot_test.dart` exercises current-user DPAPI, same-directory flushed replacement and two generations. Corrupting the newest slot recovers the prior one; corrupting both is an error. These are file corruption and write-failure tests, not a physical power-cut test.
- `test/network_settings_test.dart` renders the Chinese and English controls at 760 and 420 logical pixels, opens the masked subscription editor and checks the empty filter result. The UI test uses synthetic settings, not production user data. No manual desktop or Win10 run.
- Final validation: static analysis clean; Windows Release built; mihomo and libmpv Release hashes match their pins. **224 tests passed** with `SEAL_NATIVE_MEDIA=1`. No installer, official panel, commit or release in this phase.

## mihomo phase 5: optional local MetaCubeXD (2026-12-02)

Windows 11 x64. The Release directory contains the pinned upstream `metacubexd/ui.tgz` (v1.278.1); the app verifies its SHA-256 before serving files. Enabling the setting does not bind a listener. Open creates a loopback session with a one-use eight-digit code and a 30-minute maximum lifetime. Reloading loses the document's authorization. The public launch address and the official frontend's saved endpoint contain no key.

- Disposable headless Edge paired with the production listener, rendered the official overview and proxies view, read authenticated version data and received frames on all four local WebSockets (connections, traffic, memory and logs). The test checked the session key was absent from the page address, cookies, local storage and session storage. The browser never receives the mihomo controller bearer. This does not test the Windows default-browser association or other browser engines.
- With the real pinned core, a held Emby request appeared under a session-local anonymous connection ID. Closing that ID interrupted just that request. Cross-origin pairing and WebSockets, the wrong Host, requests without authorization, controller configuration changes, restart, provider updates, bulk disconnect and service worker loading were denied. Logs are local lifecycle summaries, not forwarded raw mihomo logs. Unsupported buttons in the upstream UI do not grant backend capabilities.
- The browser-facing API measured a candidate through the approved probe path and selected two nodes through the native settings transaction. An unapproved probe destination was refused. The test substitutes a local HTTPS 204 for the public measurement target. Selecting a replacement publishes the native profile and retires the old dashboard session.
- Explicit stop closed live WebSockets and the listener; an old credential was rejected on reopen. Disabling, expiry (shortened test lifetime), core failure/recovery and owner shutdown revoked the session. In the real libmpv test, stopping the panel during playback left the same business endpoint active; seeking the long WAV still fetched a distant byte range and decoded beyond 500 s.
- Static analysis clean, Windows Release built, and the panel, mihomo and libmpv hashes matched the lock. With `SEAL_PANEL_BROWSER=1` and `SEAL_NATIVE_MEDIA=1`, **228 tests passed**. Browser proof requires Edge and Python with `websockets`. No system proxy change, installer, portable archive, or release in this phase.

## mihomo phase 6: 2.2.0 candidate, host regression and guest kit (2026-12-02)

- Windows 11 build 26300: static analysis clean; full Flutter suite **228 passed** with `SEAL_NATIVE_MEDIA=1`, `SEAL_PANEL_BROWSER=1` and the pinned Release directory on PATH. The first run lacked that DLL search path and a widget assertion tried to find the attribution after its list entry had scrolled out of the tree. Fixed the test order and reran the complete suite, without changing either candidate binary. Core, panel and libmpv bytes matched the candidate pins.
- The separate guest fixture smoke (`flutter test tool/phase6_fixture_test.dart`) passed production login, library, detail, playback negotiation and an exact mid-file 206 byte comparison through mihomo and the media relay. The 90-second synthetic H.264/AAC clip decoded end-to-end in FFmpeg. Neither check is a guest UI playback result.
- Offline kit `SealPlayer-2.2.0-VM-offline-x64.zip`: SHA-256 `0bbb83b3379aa8777b8e72a1bb1e5d2d82da2c2f746cadc811b4ca2d58434dfe`. The final archive was checked member by member against its inputs. PowerShell 5.1 refused the physical host and simulated connected guests; simulated disconnected preflight exercised the two candidate hashes, archived 2.1.1 installer hash, installer identity, 61-file inventory, redacted fingerprints and a negative inventory control. No installer ran on the host. [Guest instructions](phase6-guest.zh.md). Actual Win10 1809 / Win11 installation, upgrade, playback and uninstall await separate guest receipts.

## Subscription import compatibility (2026-12-02, after the candidate build)

- Two explicitly authorized feeds were tested via both the direct and Windows-proxy bootstrap routes. The Base64 share list imported 35 VLESS and 15 Hysteria2 nodes (50/50); the Clash YAML imported 34 Shadowsocks and 12 VMess nodes (46/46). Each list survived profile encode/decode in memory and passed the pinned mihomo executable's offline configuration check. No remote node was dialed, no subscription was saved as an app profile, and no feed addresses, node names or secrets are recorded here.
- VLESS keeps certificate pins distinct from client fingerprints; Hysteria2 keeps pins and port ranges. Group references to built-in policies such as DIRECT and REJECT are not upstream nodes. The app still owns the controller, listeners and routing policy. Compatibility with these two samples does not imply support for arbitrary provider files, scripts, complex transports or all Clash Verge configurations.
- Host validation: static analysis clean and **242 Flutter tests passed**, including real native playback and the browser dashboard. Synthetic URI/YAML tests cover round trips, rejected options and malformed pins. The packaged mihomo also checked representative TUIC, AnyTLS, SS built-in plugin, SSR, Hysteria and VLESS transport configurations without connecting to any endpoint. The subsequent clean 2.2.0+5 repack includes these changes (portable SHA-256 `8f51105f65293940ddd4c9e42694fa245ed12c14c964f1c93817645c0254ee3d`, installer SHA-256 `4b9f5e6541da0d07d057bf529e21f0dce186f2a9fccd9ff1741f69d91eb28155`). The user confirmed both feeds import in this portable build. The older Windows 11 build 26300 VMware receipt passed preflight only, not installation, playback or upgrade; Windows 10 was not tested.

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
