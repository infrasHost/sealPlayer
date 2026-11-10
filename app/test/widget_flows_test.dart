import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/app/mpv_config.dart';
import 'package:sealplayer/app/backup.dart';
import 'package:sealplayer/app/server_profile.dart';
import 'package:sealplayer/app/update_checker.dart';
import 'package:sealplayer/emby/models/base_item.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/l10n/app_localizations.dart';
import 'package:sealplayer/player/playback_service.dart';
import 'package:sealplayer/player/player_launcher.dart';
import 'package:sealplayer/ui/aggregate_screen.dart';
import 'package:sealplayer/ui/detail_screen.dart';
import 'package:sealplayer/ui/favorites_screen.dart';
import 'package:sealplayer/ui/home_screen.dart';
import 'package:sealplayer/ui/home_shell.dart';
import 'package:sealplayer/ui/item_list_screen.dart';
import 'package:sealplayer/ui/library_screen.dart';
import 'package:sealplayer/ui/search_screen.dart';
import 'package:sealplayer/ui/series_screen.dart';
import 'package:sealplayer/ui/settings_screen.dart';
import 'package:sealplayer/ui/theme.dart';
import 'package:sealplayer/ui/widgets/adaptive_horizontal_scroller.dart';
import 'package:sealplayer/ui/widgets/scoped_media_grid.dart';

import 'support/fake_emby.dart';

Widget _app({
  required AppState state,
  required Widget home,
  Locale locale = const Locale('zh'),
  Brightness brightness = Brightness.dark,
}) =>
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildSealTheme(brightness: brightness),
        home: Material(
          color: SealColors.background,
          child: home,
        ),
      ),
    );

ServerSession _session(
  String id,
  String name,
  StubHttpAdapter adapter, {
  ServerSessionStatus status = ServerSessionStatus.online,
  bool playback = false,
}) {
  final client = stubClient(
    adapter,
    server: 'http://$id.test',
    userId: 'user',
    token: 'token-$id',
  );
  return ServerSession(
    profile: ServerProfile(
      id: id,
      displayName: name,
      serverUrl: 'http://$id.test',
      username: 'tester',
      userId: 'user',
    ),
    status: status,
    client: client,
    playback: playback
        ? PlaybackService(
            client: client,
            launcher: PlayerLauncher(executablePath: 'not-used-in-widget-test'),
          )
        : null,
  );
}

/// The vertical list of the settings panel (the page content, not the
/// category selector next to it).
Finder _settingsPanelList() => find
    .descendant(
        of: find.byType(ListView).last, matching: find.byType(Scrollable))
    .first;

void _useDesktopView(WidgetTester tester,
    {Size size = const Size(1280, 1000)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

/// Stands in for the native save / open dialogs.
class _StubBackupDialogs extends BackupFileDialogs {
  String? savePath;
  String? openPath;
  String? lastSaveName;

  @override
  Future<String?> pickSavePath(String fileName, String title) async {
    lastSaveName = fileName;
    return savePath;
  }

  @override
  Future<String?> pickOpenPath(String title) async => openPath;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('server switching and responsive sidebar state', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 900);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final empty = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [
        _session('a', 'Server A', empty),
        _session('b', 'Server B', empty),
      ],
      activeServerId: 'a',
    );

    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();
    final sidebar = find.byType(ServerSidebar);
    // The dock pinned above Settings only shows the active server.
    expect(
      find.descendant(of: sidebar, matching: find.text('Server A')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('Server B')),
      findsNothing,
    );
    expect(
      tester
          .getTopLeft(
            find.descendant(of: sidebar, matching: find.text('首页')),
          )
          .dy,
      lessThan(
        tester
            .getTopLeft(
              find.descendant(of: sidebar, matching: find.text('Server A')),
            )
            .dy,
      ),
    );

    // Hover/tap the left half of the dock: the switcher expands above it.
    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();
    final serverList = find.byKey(const ValueKey('server-dock-list'));
    expect(serverList, findsOneWidget);
    expect(
      find.descendant(of: serverList, matching: find.text('Server A')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: serverList, matching: find.text('Server B')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(of: serverList, matching: find.text('Server B')),
    );
    await tester.pumpAndSettle();
    expect(state.activeServerId, 'b');

    // Switching closes the panel; reopen it before collapsing the window.
    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(900, 700);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sidebar, matching: find.text('Server A')),
      findsNothing,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('Server B')),
      findsNothing,
    );
  });

  testWidgets('pushing a library from home highlights the libraries entry',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 900));
    final library = BaseItem(
      id: 'movies',
      name: 'Movies',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Items/Latest')) {
        return [
          {'Id': 'latest-0', 'Name': 'Latest 0', 'Type': 'Movie'},
        ];
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();

    final sidebar = find.byType(ServerSidebar);
    FontWeight weightOf(String label) => tester
        .widget<Text>(
          find.descendant(of: sidebar, matching: find.text(label)),
        )
        .style!
        .fontWeight!;

    expect(weightOf('首页'), FontWeight.w600);
    expect(weightOf('媒体库'), FontWeight.w400);

    await tester.tap(find.text('查看全部').first);
    await tester.pumpAndSettle();
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(weightOf('首页'), FontWeight.w400);
    expect(weightOf('媒体库'), FontWeight.w600);

    // The pushed page keeps its back stack: returning restores home.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).first);
    await tester.pumpAndSettle();
    expect(find.byType(LibraryScreen), findsNothing);
    expect(weightOf('首页'), FontWeight.w600);
    expect(weightOf('媒体库'), FontWeight.w400);
  });

  testWidgets('private servers leave the sidebar while hidden', (tester) async {
    _useDesktopView(tester, size: const Size(1400, 900));
    final empty = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      return emptyItems();
    });
    final secret = _session('b', 'Secret B', empty);
    secret.profile = secret.profile.copyWith(isPrivate: true);
    final state = AppState.test(
      sessions: [_session('a', 'Server A', empty), secret],
      activeServerId: 'b',
    );
    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();
    final sidebar = find.byType(ServerSidebar);
    final serverList = find.byKey(const ValueKey('server-dock-list'));

    // Left card: the full server list.
    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: serverList, matching: find.text('Secret B')),
        findsOneWidget);

    // The private-server switch now lives in the right card's own list;
    // opening it closes the server list (the panels are mutually exclusive).
    await tester.tap(find.byKey(const ValueKey('server-dock-actions')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-dock-global')), findsOneWidget);
    expect(serverList, findsNothing);

    await tester.tap(find.byKey(const ValueKey('toggle-private-servers')));
    await tester.pumpAndSettle();
    expect(state.visibleSessions.map((s) => s.profile.id), ['a']);
    expect(state.availableSessions.map((s) => s.profile.id), ['a']);
    // The hidden server was active: selection moves to a visible one.
    expect(state.activeServerId, 'a');
    expect(state.preferences.showPrivateServers, isFalse);

    // Back to the server list: the hidden server is gone.
    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: serverList, matching: find.text('Secret B')),
        findsNothing);

    // Flip the switch back on from the right card, then check the list again.
    await tester.tap(find.byKey(const ValueKey('server-dock-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('toggle-private-servers')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: serverList, matching: find.text('Secret B')),
        findsOneWidget);
    // The libraries entry is now a peer of home / favorites / aggregate.
    expect(find.descendant(of: sidebar, matching: find.text('媒体库')),
        findsOneWidget);
  });

  testWidgets('global actions are a separate list with a reorder dialog',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 900));
    final empty = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      return emptyItems();
    });
    final secret = _session('b', 'Secret B', empty);
    secret.profile = secret.profile.copyWith(isPrivate: true);
    final state = AppState.test(
      sessions: [_session('a', 'Server A', empty), secret],
      activeServerId: 'a',
    );
    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();

    // Collapsed by default: one management button, no split add shortcut.
    expect(find.byKey(const ValueKey('server-dock-actions')), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.byTooltip('管理服务器'), findsOneWidget);
    expect(find.byKey(const ValueKey('server-dock-add')), findsNothing);
    expect(find.byKey(const ValueKey('server-dock-list')), findsNothing);
    expect(find.byKey(const ValueKey('server-dock-global')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-dock-list')), findsOneWidget);

    // Opening the right card closes the left one.
    await tester.tap(find.byKey(const ValueKey('server-dock-actions')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-dock-list')), findsNothing);
    final global = find.byKey(const ValueKey('server-dock-global'));
    expect(global, findsOneWidget);
    expect(find.descendant(of: global, matching: find.text('添加服务器')),
        findsOneWidget);
    expect(find.descendant(of: global, matching: find.text('排序服务器')),
        findsOneWidget);
    expect(
        find.descendant(
            of: global,
            matching: find.byKey(const ValueKey('toggle-private-servers'))),
        findsOneWidget);

    await tester.tap(find.text('排序服务器'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    // All servers, including private ones, are listed for reordering.
    expect(find.descendant(of: dialog, matching: find.text('Server A')),
        findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('Secret B')),
        findsOneWidget);
    expect(
        find.descendant(of: dialog, matching: find.byType(ReorderableListView)),
        findsOneWidget);
    expect(
        find.descendant(
            of: dialog, matching: find.byIcon(Icons.drag_handle_rounded)),
        findsNWidgets(2));

    // Dragging a handle applies the new order immediately. The drag start
    // listener needs an explicit down / slop / move / up sequence in tests.
    final handle = find
        .descendant(
            of: dialog, matching: find.byIcon(Icons.drag_handle_rounded))
        .first;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.moveBy(const Offset(0, 24));
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.moveBy(const Offset(0, 104));
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(state.sessions.map((s) => s.profile.id), ['b', 'a']);

    await tester.tap(find.descendant(of: dialog, matching: find.text('关闭')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  test('reorderServers persists an explicit order', () async {
    final state = AppState.test(
      sessions: [
        for (final id in ['a', 'b', 'c'])
          ServerSession(
            profile: ServerProfile(
              id: id,
              displayName: id.toUpperCase(),
              serverUrl: 'http://$id.test',
              username: 'tester',
            ),
          ),
      ],
      activeServerId: 'a',
    );

    await state.reorderServers(['c', 'a', 'b']);

    expect(state.sessions.map((s) => s.profile.id), ['c', 'a', 'b']);
    expect(state.sessions.map((s) => s.profile.sortOrder), [0, 1, 2]);
    // Sorting must not change which server is active.
    expect(state.activeServerId, 'a');
    expect(
        ServerProfile.fromJson(state.sessions.first.profile.toJson()).sortOrder,
        0);
  });

  testWidgets('change password posts to the Emby user endpoint',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 900));
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      if (request.path.endsWith('/Password')) return <String, Object?>{};
      return emptyItems();
    });
    final state = AppState.test(sessions: [_session('a', 'Server A', adapter)]);
    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_horiz_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改密码'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('password-current')), 'old');
    await tester.enterText(find.byKey(const ValueKey('password-new')), 'new1');
    await tester.enterText(find.byKey(const ValueKey('password-confirm')), 'x');
    await tester.tap(find.byKey(const ValueKey('password-submit')));
    await tester.pumpAndSettle();
    expect(find.text('两次输入的新密码不一致'), findsOneWidget);
    expect(
        adapter.requests.where((r) => r.path.endsWith('/Password')), isEmpty);

    await tester.enterText(
        find.byKey(const ValueKey('password-confirm')), 'new1');
    await tester.tap(find.byKey(const ValueKey('password-submit')));
    await tester.pumpAndSettle();
    final call =
        adapter.requests.singleWhere((r) => r.path.endsWith('/Password'));
    expect(call.path, '/Users/user/Password');
    expect(call.data, {'CurrentPw': 'old', 'NewPw': 'new1'});
    expect(find.byKey(const ValueKey('password-submit')), findsNothing);
  });

  testWidgets('dock blocks share one inset and highlight edges do not merge',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 900));
    final empty = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', empty)],
      activeServerId: 'a',
    );
    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('server-dock')));
    await tester.pumpAndSettle();

    double leftOf(Finder finder) => tester.getRect(finder).left;
    double rightOf(Finder finder) => tester.getRect(finder).right;
    final panel = find.byKey(const ValueKey('server-dock-panel-box'));
    final leftCard = find.byKey(const ValueKey('server-dock'));
    final rightCard = find.byKey(const ValueKey('server-dock-actions'));
    final divider = find.byKey(const ValueKey('sidebar-dock-divider'));
    final settings = find.byKey(const ValueKey('sidebar-settings-highlight'));

    // Every block starts and ends on the same vertical guide. Divider draws
    // its own line, so assert the padding that positions it instead.
    final dividerPadding = tester.widget<Padding>(
        find.ancestor(of: divider, matching: find.byType(Padding)).first);
    expect(dividerPadding.padding, const EdgeInsets.symmetric(horizontal: 10));
    expect(leftOf(settings), leftOf(panel));
    expect(rightOf(settings), rightOf(panel));
    expect(leftOf(leftCard), leftOf(panel));
    expect(rightOf(rightCard), rightOf(panel));

    // The selected row is inset, so its highlight cannot stick to the panel
    // border (the "merged edges" from the screenshot).
    final selectedTile = find.byKey(const ValueKey('server-tile-a'));
    expect(leftOf(selectedTile) - leftOf(panel), greaterThanOrEqualTo(6));

    // Hover/splash and the selected background now cover the same rectangle.
    final ink = find.ancestor(of: settings, matching: find.byType(InkWell));
    expect(tester.getRect(ink), tester.getRect(settings));
  });

  testWidgets('per-server menu stays pinned and edits its own server',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 900));
    final empty = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [
        _session('a', 'Server A', empty),
        _session('b', 'Server B', empty),
      ],
      activeServerId: 'a',
    );
    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();

    // A real mouse pointer: the popup's modal barrier delivers an exit to the
    // dock, which used to unmount the list and silently drop onSelected.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse
        .moveTo(tester.getCenter(find.byKey(const ValueKey('server-dock'))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-dock-list')), findsOneWidget);

    // Open the menu belonging to the SECOND (non-active) server.
    final bTile = find.byKey(const ValueKey('server-tile-b'));
    await tester.tap(find.descendant(
        of: bTile, matching: find.byIcon(Icons.more_horiz_rounded)));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    expect(find.byKey(const ValueKey('server-dock-list')), findsOneWidget);

    // Leaving the dock while the menu is open must not collapse the list.
    await mouse.moveTo(const Offset(1200, 120));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-dock-list')), findsOneWidget);

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    final nameField = find
        .descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField))
        .first;
    expect(tester.widget<TextField>(nameField).controller?.text, 'Server B');
  });

  testWidgets('management button is one control with a hover icon swap',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 900));
    final empty = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', empty)],
      activeServerId: 'a',
    );
    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();

    final button = find.byKey(const ValueKey('server-dock-actions'));
    expect(button, findsOneWidget);
    expect(find.byTooltip('管理服务器'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    // No inner split: the old add-server shortcut is gone.
    expect(find.byKey(const ValueKey('server-dock-add')), findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(button));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    // Hover still opens the independent global list.
    expect(find.byKey(const ValueKey('server-dock-global')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('server-dock-global')),
            matching: find.text('添加服务器')),
        findsOneWidget);

    // Clicking toggles the panel.
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('server-dock-global')), findsNothing);
  });

  testWidgets('server filter shares the search input row', (tester) async {
    final state = AppState.test(sessions: [
      _session('a', 'Server A', StubHttpAdapter((request) => emptyItems())),
      _session('b', 'Server B', StubHttpAdapter((request) => emptyItems())),
    ]);
    await tester.pumpWidget(_app(state: state, home: const SearchScreen()));
    await tester.pumpAndSettle();

    final filter = find.byKey(const ValueKey('search-server-filter'));
    final input = find.byKey(const ValueKey('search-input'));
    expect(filter, findsOneWidget);
    expect(input, findsOneWidget);

    // The filter comes first and both controls share the same vertical band.
    final filterRect = tester.getRect(filter);
    final inputRect = tester.getRect(input);
    expect(filterRect.right, lessThanOrEqualTo(inputRect.left));
    expect((filterRect.top - inputRect.top).abs(), lessThan(1.0));
    expect((filterRect.bottom - inputRect.bottom).abs(), lessThan(1.0));
    expect(
      find.descendant(
          of: find.byType(AdaptiveHorizontalScroller), matching: filter),
      findsNothing,
    );

    // Choosing a server still scopes the results.
    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Server B').last);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: filter, matching: find.text('Server B')),
      findsOneWidget,
    );
  });

  testWidgets('global search waits 350ms and keeps cross-server duplicates',
      (tester) async {
    StubHttpAdapter adapterFor(String id) => StubHttpAdapter((request) {
          if (request.queryParameters['SearchTerm'] != null) {
            return {
              'Items': [
                {
                  'Id': '$id-item',
                  'Name': 'Same title',
                  'Type': 'Movie',
                },
              ],
              'TotalRecordCount': 1,
            };
          }
          return emptyItems();
        });
    final a = adapterFor('a');
    final b = adapterFor('b');
    final state = AppState.test(sessions: [
      _session('a', 'Server A', a),
      _session('b', 'Server B', b),
    ]);

    await tester.pumpWidget(_app(state: state, home: const SearchScreen()));
    await tester.enterText(find.byType(TextField).first, 'same');
    await tester.pump(const Duration(milliseconds: 349));
    expect(a.requests, isEmpty);
    expect(b.requests, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(a.requests, hasLength(1));
    expect(b.requests, hasLength(1));
    expect(find.text('Same title'), findsNWidgets(2));
    expect(find.text('Server A'), findsOneWidget);
    expect(find.text('Server B'), findsOneWidget);
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
  });

  testWidgets('home content rows use adaptive horizontal scrolling',
      (tester) async {
    _useDesktopView(tester, size: const Size(960, 900));
    final library = BaseItem(
      id: 'movies',
      name: 'Movies',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Items/Resume')) {
        return {
          'Items': [
            for (var i = 0; i < 12; i++)
              {
                'Id': 'resume-$i',
                'Name': 'Resume $i',
                'Type': 'Movie',
              },
          ],
          'TotalRecordCount': 12,
        };
      }
      if (request.path.endsWith('/Items/Latest')) {
        return [
          for (var i = 0; i < 12; i++)
            {
              'Id': 'latest-$i',
              'Name': 'Latest $i',
              'Type': 'Movie',
            },
        ];
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(_app(state: state, home: const HomeScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(AdaptiveHorizontalScroller), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey('horizontal-scroll-forward')),
      findsNWidgets(2),
    );
  });

  testWidgets('aggregate groups media libraries by server instead of items',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    StubHttpAdapter adapterFor(String serverId) => StubHttpAdapter((request) {
          if (request.path.endsWith('/Views')) {
            return {
              'Items': [
                {
                  'Id': '$serverId-movies',
                  'Name': '$serverId Movies',
                  'Type': 'CollectionFolder',
                  'CollectionType': 'movies',
                  'IsFolder': true,
                },
                {
                  'Id': '$serverId-tv',
                  'Name': '$serverId TV',
                  'Type': 'CollectionFolder',
                  'CollectionType': 'tvshows',
                  'IsFolder': true,
                },
              ],
              'TotalRecordCount': 2,
            };
          }
          if (request.queryParameters['ParentId'] == 'b-tv') {
            return {
              'Items': [
                {'Id': 'b-show', 'Name': 'Only on Server B', 'Type': 'Series'},
              ],
              'TotalRecordCount': 1,
            };
          }
          return emptyItems();
        });
    final a = adapterFor('a');
    final b = adapterFor('b');
    final state = AppState.test(
      sessions: [
        _session('a', 'Server A', a),
        _session('b', 'Server B', b),
      ],
    );

    await tester.pumpWidget(
      _app(state: state, home: const AggregateScreen()),
    );
    await tester.pumpAndSettle();

    final serverA = find.byKey(const ValueKey('aggregate-server:a'));
    final serverB = find.byKey(const ValueKey('aggregate-server:b'));
    expect(
      find.byKey(const ValueKey('aggregate-library-row:a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('aggregate-library-row:b')),
      findsOneWidget,
    );
    expect(find.byType(AdaptiveHorizontalScroller), findsNWidgets(2));
    expect(find.descendant(of: serverA, matching: find.text('a Movies')),
        findsOneWidget);
    expect(find.descendant(of: serverA, matching: find.text('a TV')),
        findsOneWidget);
    expect(find.descendant(of: serverB, matching: find.text('b Movies')),
        findsOneWidget);
    expect(find.descendant(of: serverB, matching: find.text('b TV')),
        findsOneWidget);
    expect(find.byType(ScopedMediaGrid), findsNothing);
    expect(
      a.requests.where((request) => request.path.endsWith('/Views')),
      hasLength(1),
    );
    expect(
      b.requests.where((request) => request.path.endsWith('/Views')),
      hasLength(1),
    );

    await tester.tap(
      find.byKey(const ValueKey('aggregate-library:b:b-tv')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Only on Server B'), findsOneWidget);
    expect(
      b.requests.any(
        (request) => request.queryParameters['ParentId'] == 'b-tv',
      ),
      isTrue,
    );
  });

  testWidgets('library sorting and filters apply immediately to scoped queries',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    final library = BaseItem(
      id: 'movies',
      name: 'Movie Library',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Years')) {
        return {
          'Items': [
            {'Id': '2026', 'Name': '2026'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Studios')) {
        return {
          'Items': [
            {'Id': 'studio-1', 'Name': 'Studio One'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/OfficialRatings')) {
        return {
          'Items': [
            {'Name': 'PG-13'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Users/user/Items')) {
        return {
          'Items': [
            {'Id': 'movie-1', 'Name': 'Movie One', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 26,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: LibraryScreen(serverId: 'a', initialLibrary: library),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Movie Library'), findsWidgets);
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
    for (final tab in [
      'all',
      'resume',
      'favorites',
      'genres',
      'tags',
      'collections',
      'folders',
    ]) {
      expect(find.byKey(ValueKey('library-tab-$tab')), findsOneWidget);
    }
    expect(find.text('26 项'), findsOneWidget);
    var query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['ParentId'], 'movies');
    expect(query['SortBy'], 'DateCreated');
    expect(query['SortOrder'], 'Descending');

    await tester.tap(find.byKey(const ValueKey('library-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标题').last);
    await tester.pumpAndSettle();
    query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['SortBy'], 'SortName');
    expect(query['SortOrder'], 'Ascending');

    await tester.tap(find.byKey(const ValueKey('library-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标题').last);
    await tester.pumpAndSettle();
    query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['SortOrder'], 'Descending');

    await tester.tap(find.byKey(const ValueKey('library-filter')));
    await tester.pumpAndSettle();
    expect(find.text('筛选'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-filter-playback')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续观看').last);
    await tester.pumpAndSettle();
    expect(find.text('筛选'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-filter-favorite')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter-year')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter-studio')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Studio One').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter-rating')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PG-13').last);
    await tester.pumpAndSettle();

    query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['Filters'], 'IsResumable');
    expect(query['IsFavorite'], 'true');
    expect(query['Years'], '2026');
    expect(query['StudioIds'], 'studio-1');
    expect(query['OfficialRatings'], 'PG-13');
    expect(find.text('筛选'), findsOneWidget);
  });

  testWidgets('genre tab renders mosaic categories and opens filtered items',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    final library = BaseItem(
      id: 'movies',
      name: 'Movie Library',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Genres')) {
        return {
          'Items': [
            {'Id': 'genre-drama', 'Name': '剧情'},
            {'Id': 'genre-action', 'Name': '动作'},
          ],
          'TotalRecordCount': 2,
        };
      }
      if (request.path.endsWith('/Users/user/Items')) {
        final genre = request.queryParameters['Genres'];
        final preview = request.queryParameters['Limit'] == 4;
        if (genre == '剧情') {
          return {
            'Items': [
              {
                'Id': preview ? 'preview-drama' : 'drama-movie',
                'Name': preview ? 'Preview Drama' : 'Drama Movie',
                'Type': 'Movie',
              },
            ],
            'TotalRecordCount': 1,
          };
        }
        if (genre == '动作') {
          return {
            'Items': [
              {
                'Id': 'preview-action',
                'Name': 'Preview Action',
                'Type': 'Movie'
              },
            ],
            'TotalRecordCount': 1,
          };
        }
        return {
          'Items': [
            {'Id': 'movie-1', 'Name': 'Movie One', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: LibraryScreen(serverId: 'a', initialLibrary: library),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-genres')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('library-facet-genres:genre-drama')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('library-facet-genres:genre-action')),
      findsOneWidget,
    );
    expect(find.text('2 项'), findsOneWidget);
    expect(
      adapter.requests.any(
        (request) =>
            request.queryParameters['Genres'] == '剧情' &&
            request.queryParameters['Limit'] == 4,
      ),
      isTrue,
    );

    await tester.tap(
      find.byKey(const ValueKey('library-facet-genres:genre-drama')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Drama Movie'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('library-back-to-categories')),
      findsOneWidget,
    );
    expect(
      adapter.requests.any(
        (request) =>
            request.queryParameters['Genres'] == '剧情' &&
            request.queryParameters['Limit'] == 60,
      ),
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('library-back-to-categories')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-facet-genres:genre-drama')),
      findsOneWidget,
    );
  });

  testWidgets('newer filter query wins when an older response completes later',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    final library = BaseItem(
      id: 'movies',
      name: 'Movie Library',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final delayedUnplayed = Completer<Object?>();
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Years') ||
          request.path.endsWith('/Studios') ||
          request.path.endsWith('/OfficialRatings')) {
        return emptyItems();
      }
      if (request.path.endsWith('/Users/user/Items')) {
        if (request.queryParameters['Filters'] == 'IsUnplayed') {
          return delayedUnplayed.future;
        }
        if (request.queryParameters['Filters'] == 'IsPlayed') {
          return {
            'Items': [
              {'Id': 'played', 'Name': 'Played Result', 'Type': 'Movie'},
            ],
            'TotalRecordCount': 1,
          };
        }
        return {
          'Items': [
            {'Id': 'initial', 'Name': 'Initial Result', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: LibraryScreen(serverId: 'a', initialLibrary: library),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('library-filter-playback')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未播放').last);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('library-filter-playback')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('已观看').last);
    await tester.pumpAndSettle();
    expect(find.text('Played Result'), findsOneWidget);

    delayedUnplayed.complete({
      'Items': [
        {'Id': 'old', 'Name': 'Old Unplayed Result', 'Type': 'Movie'},
      ],
      'TotalRecordCount': 1,
    });
    await tester.pumpAndSettle();
    expect(find.text('Played Result'), findsOneWidget);
    expect(find.text('Old Unplayed Result'), findsNothing);
  });

  testWidgets('media version selection changes in place', (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'MediaSources': [
            {
              'Id': 'source-a',
              'Name': 'Version A',
              'MediaStreams': <Object?>[]
            },
            {
              'Id': 'source-b',
              'Name': 'Version B',
              'MediaStreams': <Object?>[]
            },
          ],
        };
      }
      return emptyItems();
    });
    final session = _session('a', 'Server A', adapter, playback: true);
    final state = AppState.test(sessions: [session]);
    final item = BaseItem(
      id: 'item',
      name: 'Movie',
      type: 'Movie',
      mediaSources: [
        MediaSourceInfo(id: 'source-a', name: 'Version A'),
        MediaSourceInfo(id: 'source-b', name: 'Version B'),
      ],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(item: item, serverId: 'a'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('媒体版本 · Version A'), findsOneWidget);
    await tester.tap(find.text('媒体版本 · Version A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version B').last);
    await tester.pumpAndSettle();
    expect(find.text('媒体版本 · Version B'), findsOneWidget);
  });

  testWidgets('detail chapters cast and similar content use adaptive rails',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1200));
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'Chapters': [
            for (var i = 0; i < 8; i++)
              {
                'Name': 'Chapter ${i + 1}',
                'ChapterIndex': i,
                'StartPositionTicks': i * 600000000,
              },
          ],
          'People': [
            for (var i = 0; i < 20; i++)
              {
                'Id': 'person-$i',
                'Name': 'Person $i',
                'Role': 'Role $i',
                'Type': 'Actor',
              },
          ],
        };
      }
      if (request.path.endsWith('/Items/item/Similar')) {
        return {
          'Items': [
            for (var i = 0; i < 12; i++)
              {
                'Id': 'similar-$i',
                'Name': 'Similar $i',
                'Type': 'Movie',
              },
          ],
          'TotalRecordCount': 12,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdaptiveHorizontalScroller), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey('horizontal-scroll-forward')),
      findsNWidgets(3),
    );
  });

  testWidgets('tapping a cast member opens the person item list',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1200));
    final personQueries = <Map<String, dynamic>>[];
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'People': [
            {'Id': 'person-1', 'Name': 'Jane Actor', 'Type': 'Actor'},
          ],
        };
      }
      if (request.queryParameters['PersonIds'] == 'person-1') {
        personQueries.add(request.queryParameters);
        return {
          'Items': [
            {'Id': 'm1', 'Name': 'Jane Movie', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Jane Actor'));
    await tester.pumpAndSettle();

    expect(find.byType(ItemListScreen), findsOneWidget);
    expect(find.text('Jane Movie'), findsOneWidget);
    expect(personQueries, hasLength(1));
    expect(personQueries.single['Recursive'], 'true');
  });

  testWidgets('series season opens episode list and Back restores overview',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/series')) {
        return {
          'Id': 'series',
          'Name': 'Test Series',
          'Type': 'Series',
          'Overview': 'Overview text',
          'People': [
            for (var i = 0; i < 20; i++)
              {
                'Id': 'person-$i',
                'Name': 'Person $i',
                'Role': 'Role $i',
                'Type': 'Actor',
              },
          ],
        };
      }
      if (request.path.endsWith('/Shows/series/Seasons')) {
        return {
          'Items': [
            {'Id': 'season-1', 'Name': 'Season 1', 'Type': 'Season'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Shows/series/Episodes')) {
        return {
          'Items': [
            {
              'Id': 'episode-1',
              'Name': 'Episode One',
              'Type': 'Episode',
              'IndexNumber': 1,
            },
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: SeriesScreen(
          series: BaseItem(id: 'series', name: 'Test Series', type: 'Series'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
    expect(
      find.byKey(const ValueKey('horizontal-scroll-forward')),
      findsOneWidget,
    );
    await tester.tap(find.text('Season 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Episode One'), findsOneWidget);
    expect(find.text('返回剧集概览'), findsOneWidget);

    await tester.tap(find.text('返回剧集概览'));
    await tester.pumpAndSettle();
    expect(find.text('季'), findsOneWidget);
    expect(find.text('Season 1'), findsOneWidget);
  });

  testWidgets('settings render in Chinese and English', (tester) async {
    final state = AppState.test();
    await tester.pumpWidget(
      _app(state: state, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('通用'), findsOneWidget);
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);

    await tester.pumpWidget(
      _app(
        state: state,
        home: const SettingsScreen(),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('General'), findsOneWidget);
  });

  testWidgets('settings use horizontal categories at minimum-window width',
      (tester) async {
    _useDesktopView(tester, size: const Size(880, 700));
    final state = AppState.test();

    await tester.pumpWidget(
      _app(state: state, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
  });

  testWidgets('the trakt page offers the sync switch and the credentials',
      (tester) async {
    _useDesktopView(tester);
    final state = AppState.test(
      preferences: const AppPreferences(
        trakt: TraktPreferences(enabled: true, clientId: 'abc'),
      ),
    );

    await tester.pumpWidget(
      _app(state: state, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trakt'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('trakt-enabled')), findsOneWidget);
    expect(find.byKey(const ValueKey('trakt-client-id')), findsOneWidget);
    expect(find.byKey(const ValueKey('trakt-threshold')), findsOneWidget);
    expect(find.text('未登录'), findsOneWidget);
    expect(find.text('点击登录 Trakt 账号'), findsOneWidget);

    final toggle = tester.widget<SwitchListTile>(
      find.descendant(
        of: find.byKey(const ValueKey('trakt-enabled')),
        matching: find.byType(SwitchListTile),
      ),
    );
    expect(toggle.value, isTrue);

    await tester.tap(find.byKey(const ValueKey('trakt-enabled')));
    await tester.pumpAndSettle();
    expect(state.preferences.trakt.enabled, isFalse);
  });

  testWidgets('the player page switches the direct link and disk cache modes',
      (tester) async {
    _useDesktopView(tester, size: const Size(1280, 900));
    final state = AppState.test();

    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放器').first);
    await tester.pumpAndSettle();
    // P2-7: player settings are grouped and collapsed by default. Expand all
    // groups so deep-linked controls exist in the widget tree.
    await tester.tap(find.byKey(const ValueKey('show-all-settings')));
    await tester.pumpAndSettle();

    final settingsList = _settingsPanelList();
    for (final key in const [
      ValueKey('strm-direct-link'),
      ValueKey('tv-channel-direct-link'),
      ValueKey('disk-cache'),
    ]) {
      await tester.scrollUntilVisible(
        find.byKey(key),
        200,
        scrollable: settingsList,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(key));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    expect(state.preferences.player.strmDirectLinkPlay, isTrue);
    expect(state.preferences.player.tvChannelDirectLinkPlay, isTrue);
    expect(state.preferences.player.diskCacheEnabled, isTrue);
  });

  testWidgets('the network page switches HTTP/2 off', (tester) async {
    _useDesktopView(tester, size: const Size(1280, 900));
    final state = AppState.test();

    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('网络').first);
    await tester.pumpAndSettle();

    final settingsList = _settingsPanelList();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('http2')),
      200,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('http2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('http2')));
    await tester.pumpAndSettle();

    expect(state.preferences.network.http2Enabled, isFalse);
  });

  testWidgets('network proxy mode dropdown gates the address field',
      (tester) async {
    _useDesktopView(tester, size: const Size(1280, 900));
    final state = AppState.test();

    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('网络').first);
    await tester.pumpAndSettle();

    final modeFinder = find.byKey(const ValueKey('proxy-mode'));
    final addressFinder = find.byKey(const ValueKey('http-proxy-address'));
    await tester.scrollUntilVisible(
      modeFinder,
      200,
      scrollable: _settingsPanelList(),
    );
    await tester.pumpAndSettle();

    expect(state.preferences.network.proxyMode, ProxyMode.system);
    expect(tester.widget<TextField>(addressFinder).enabled, isFalse);

    await tester.tap(modeFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('不使用代理').last);
    await tester.pumpAndSettle();
    expect(state.preferences.network.proxyMode, ProxyMode.none);
    expect(tester.widget<TextField>(addressFinder).enabled, isFalse);

    await tester.tap(modeFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('HTTP 代理').last);
    await tester.pumpAndSettle();
    expect(state.preferences.network.proxyMode, ProxyMode.http);
    expect(tester.widget<TextField>(addressFinder).enabled, isTrue);
  });

  testWidgets('the player page edits the user mpv.conf', (tester) async {
    _useDesktopView(tester);
    // Real file I/O: run the whole flow outside the fake async zone.
    await tester.runAsync(() => _mpvConfigFlow(tester));
  });

  testWidgets('about shows package version and Git build identity',
      (tester) async {
    _useDesktopView(tester);
    PackageInfo.setMockInitialValues(
      appName: 'SealPlayer',
      packageName: 'sealplayer',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
    final state = AppState.test();

    await tester.pumpWidget(
      _app(
        state: state,
        home: const SettingsScreen(),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('about-build-info')),
      findsOneWidget,
    );
    expect(find.text('v1.2.3+45 · dev'), findsOneWidget);
  });

  testWidgets('about logo follows the shell brightness', (tester) async {
    _useDesktopView(tester);
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        _app(
          state: AppState.test(),
          home: const SettingsScreen(),
          locale: const Locale('en'),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();

      final image = tester.widget<Image>(
        find.byKey(const ValueKey('about-logo')),
      );
      expect(
        (image.image as AssetImage).assetName,
        brightness == Brightness.dark
            ? 'assets/logo/sealplayer_logo_night.png'
            : 'assets/logo/sealplayer_logo_day.png',
      );
    }
  });

  testWidgets('about page checks for updates and shows the newer release',
      (tester) async {
    _useDesktopView(tester);
    PackageInfo.setMockInitialValues(
      appName: 'SealPlayer',
      packageName: 'sealplayer',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
    var latest = 'v1.2.3';
    final state = AppState.test()
      ..updateCheckerFactory = (_) => UpdateChecker(
            dio: Dio()
              ..httpClientAdapter = StubHttpAdapter(
                (_) => {'tag_name': latest, 'html_url': 'https://x/rel'},
              ),
          );

    await tester.pumpWidget(
      _app(
        state: state,
        home: const SettingsScreen(),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('about-check-updates')));
    await tester.pumpAndSettle();
    expect(find.text('You are on the latest version'), findsOneWidget);

    latest = 'v2.0.0';
    await tester.tap(find.byKey(const ValueKey('about-check-updates')));
    await tester.pumpAndSettle();
    expect(find.text('New version available: v2.0.0'), findsOneWidget);
    expect(find.text('View release'), findsOneWidget);
    expect(state.availableUpdate?.version, '2.0.0');
  });

  testWidgets('long detail titles use compact two-line typography',
      (tester) async {
    _useDesktopView(tester);
    const title = '倒练三年，我乱改功法修成仙 S02 · S02E01 倒练三年，我乱改功法修成仙 S02 - S02E01';
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/episode')) {
        return {
          'Id': 'episode',
          'Name': title,
          'Type': 'Episode',
          'RunTimeTicks': 600000000,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'episode', name: title, type: 'Episode'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleWidget = tester.widget<Text>(
      find.byKey(const ValueKey('detail-title')),
    );
    expect(titleWidget.maxLines, 2);
    expect(titleWidget.overflow, TextOverflow.ellipsis);
    expect(titleWidget.style?.fontSize, 24);
    expect(find.text('1 分钟'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'detail and series posters can overlap their hero without clipping',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/item')) {
        return {'Id': 'item', 'Name': 'Movie', 'Type': 'Movie'};
      }
      if (request.path.endsWith('/Items/series')) {
        return {'Id': 'series', 'Name': 'Series', 'Type': 'Series'};
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final detailSliver = find.byKey(const ValueKey('detail-overlap-sliver'));
    final detailHero = find.byKey(const ValueKey('detail-hero'));
    final detailPoster = find.byKey(const ValueKey('detail-poster'));
    expect(find.byType(SliverAppBar), findsNothing);
    expect(find.descendant(of: detailSliver, matching: detailHero), findsOne);
    expect(find.descendant(of: detailSliver, matching: detailPoster), findsOne);
    expect(tester.getTopLeft(detailPoster).dy,
        closeTo(tester.getBottomLeft(detailHero).dy - 72, .01));
    expect(tester.getSize(detailPoster), const Size(190, 285));

    await tester.pumpWidget(
      _app(
        state: state,
        home: SeriesScreen(
          series: BaseItem(id: 'series', name: 'Series', type: 'Series'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final seriesSliver = find.byKey(const ValueKey('series-overlap-sliver'));
    final seriesHero = find.byKey(const ValueKey('series-hero'));
    final seriesPoster = find.byKey(const ValueKey('series-poster'));
    expect(find.byType(SliverAppBar), findsNothing);
    expect(find.descendant(of: seriesSliver, matching: seriesHero), findsOne);
    expect(find.descendant(of: seriesSliver, matching: seriesPoster), findsOne);
    expect(tester.getTopLeft(seriesPoster).dy,
        closeTo(tester.getBottomLeft(seriesHero).dy - 64, .01));
    expect(tester.getSize(seriesPoster), const Size(176, 264));
  });

  testWidgets('media settings persist enabled libraries per server',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [
            {
              'Id': 'movies',
              'Name': 'Movies Library',
              'Type': 'CollectionFolder',
              'CollectionType': 'movies',
              'IsFolder': true,
            },
            {
              'Id': 'tv',
              'Name': 'TV Library',
              'Type': 'CollectionFolder',
              'CollectionType': 'tvshows',
              'IsFolder': true,
            },
          ],
          'TotalRecordCount': 2,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('媒体库').first);
    await tester.pumpAndSettle();
    expect(find.text('全部媒体库已启用'), findsOneWidget);

    await tester.tap(find.text('Server A'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckboxListTile, 'Movies Library'),
    );
    await tester.pumpAndSettle();

    expect(state.activeSession!.profile.enabledLibraryIds, ['tv']);
    expect(find.text('已启用 1 个媒体库'), findsOneWidget);
  });

  testWidgets('person results browse the scoped server instead of active one',
      (tester) async {
    _useDesktopView(tester);
    final activeAdapter = StubHttpAdapter((_) => emptyItems());
    final scopedAdapter = StubHttpAdapter((request) {
      if (request.queryParameters['PersonIds'] == 'person-1') {
        return {
          'Items': [
            {'Id': 'credit-1', 'Name': 'Credit Movie', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [
        _session('a', 'Server A', activeAdapter),
        _session('b', 'Server B', scopedAdapter),
      ],
      activeServerId: 'a',
    );
    final person = ScopedMediaItem(
      serverId: 'b',
      item: BaseItem(id: 'person-1', name: 'Actor One', type: 'Person'),
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => openScopedMedia(context, person),
              child: const Text('Open person'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open person'));
    await tester.pumpAndSettle();

    expect(find.text('Actor One'), findsOneWidget);
    expect(find.text('Credit Movie'), findsOneWidget);
    expect(activeAdapter.requests, isEmpty);
    expect(
        scopedAdapter.requests.single.queryParameters['PersonIds'], 'person-1');
  });

  testWidgets('favorites refresh after returning from a detail mutation',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/favorite')) {
        return {
          'Id': 'favorite',
          'Name': 'Favorite Movie',
          'Type': 'Movie',
          'UserData': {'IsFavorite': true},
        };
      }
      if (request.path.endsWith('/Items/favorite/Similar')) {
        return emptyItems();
      }
      if (request.path.endsWith('/FavoriteItems/favorite')) {
        return <String, Object?>{};
      }
      if (request.queryParameters['IsFavorite'] == 'true') {
        return {
          'Items': [
            {
              'Id': 'favorite',
              'Name': 'Favorite Movie',
              'Type': 'Movie',
              'UserData': {'IsFavorite': true},
            },
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(_app(state: state, home: const FavoritesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorite Movie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消收藏'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    final favoriteLoads = adapter.requests
        .where((request) => request.queryParameters['IsFavorite'] == 'true');
    expect(favoriteLoads, hasLength(2));
  });

  testWidgets('favorites categories switch the query and hit people/channels',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path == '/Persons') {
        return {
          'Items': [
            {'Id': 'p1', 'Name': 'Fav Actor', 'Type': 'Person'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path == '/LiveTv/Channels') {
        return {
          'Items': [
            {'Id': 'c1', 'Name': 'Fav Channel', 'Type': 'TvChannel'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.queryParameters['IsFavorite'] == 'true') {
        return {
          'Items': [
            {
              'Id': 'fav-${request.queryParameters['IncludeItemTypes']}',
              'Name': 'Fav ${request.queryParameters['IncludeItemTypes']}',
              'Type': 'Movie',
            },
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );
    await tester.pumpWidget(_app(state: state, home: const FavoritesScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Fav Movie,Series,Episode,Video,BoxSet'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('favorites-series')));
    await tester.pumpAndSettle();
    expect(find.text('Fav Series'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('favorites-people')));
    await tester.pumpAndSettle();
    expect(find.text('Fav Actor'), findsOneWidget);
    final persons = adapter.requests.singleWhere((r) => r.path == '/Persons');
    expect(persons.queryParameters['IsFavorite'], 'true');
    expect(persons.queryParameters['UserId'], 'user');

    await tester.tap(find.byKey(const ValueKey('favorites-channels')));
    await tester.pumpAndSettle();
    expect(find.text('Fav Channel'), findsOneWidget);
    expect(adapter.requests.where((r) => r.path == '/LiveTv/Channels'),
        hasLength(1));
  });

  testWidgets('offline detail blocks writes and explains why', (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/item')) {
        return {'Id': 'item', 'Name': 'Offline Movie', 'Type': 'Movie'};
      }
      return emptyItems();
    });
    final session = _session(
      'a',
      'Server A',
      adapter,
      status: ServerSessionStatus.offline,
      playback: true,
    );
    final state = AppState.test(sessions: [session]);
    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Offline Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('收藏'));
    await tester.pump();
    expect(find.text('服务器离线时不能修改收藏或观看状态'), findsOneWidget);
  });

  testWidgets(
      'detail more menu marks progress, removes from resume and copies a direct link',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1200));
    // Intercept Clipboard.setData: the direct link must exist only as
    // ClipboardData.text, never in a SnackBar or a log line.
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/platform',
      (message) async {
        final codec = SystemChannels.platform.codec;
        final call = codec.decodeMethodCall(message!);
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
        }
        return codec.encodeSuccessEnvelope(null);
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMessageHandler('flutter/platform', null));
    final writes = <RequestOptions>[];
    var hidden = false;
    final adapter = StubHttpAdapter((request) {
      if (request.method == 'POST') {
        writes.add(request);
        if (request.path.endsWith('/HideFromResume')) hidden = true;
        return <String, Object?>{};
      }
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'RunTimeTicks': 36000000000, // 1h
          // Non-empty MediaSources let PlaybackService.prepare() return a
          // PreparedPlayback without an extra PlaybackInfo request.
          'MediaSources': [
            {
              'Id': 'source-1',
              'Container': 'mkv',
              'Path': '/media/movie.mkv',
              'SupportsDirectPlay': true,
              'SupportsDirectStream': true,
            },
          ],
          'UserData': {
            'PlaybackPositionTicks': hidden ? 0 : 18000000000, // 30m
            'LastPlayedDate': '2026-09-10T12:00:00.0000000Z',
          },
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter, playback: true)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Last watched date shows in the meta line (preference on by default).
    expect(find.textContaining('上次观看'), findsOneWidget);

    // Mark progress: slider starts at the current 50% and posts a stop report.
    await tester.tap(find.byKey(const ValueKey('detail-more-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('detail-mark-progress')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('progress-readout')), findsOneWidget);
    expect(find.textContaining('50%'), findsOneWidget);
    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('progress-slider')),
    );
    slider.onChanged!(75);
    await tester.pumpAndSettle();
    expect(find.textContaining('75%'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('progress-submit')));
    await tester.pumpAndSettle();
    final stop = writes.singleWhere(
      (request) => request.path.endsWith('/Sessions/Playing/Stopped'),
    );
    expect((stop.data as Map)['ItemId'], 'item');
    expect((stop.data as Map)['PositionTicks'], 27000000000);

    // Remove from continue watching hits HideFromResume and refreshes.
    await tester.tap(find.byKey(const ValueKey('detail-more-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('detail-remove-resume')));
    await tester.pumpAndSettle();
    final hide = writes.singleWhere(
      (request) => request.path.endsWith('/Items/item/HideFromResume'),
    );
    expect(hide.queryParameters['Hide'], 'true');
    expect(find.text('已从继续观看中移除'), findsOneWidget);
    // No resume position any more → the resume entry is gone from the menu.
    await tester.tap(find.byKey(const ValueKey('detail-more-actions')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('detail-remove-resume')), findsNothing);

    // The copy entry is unconditional: it works even now that the other two
    // entries are gated, and writes a real stream URL to the clipboard.
    // Let the previous "removed from resume" SnackBar expire first:
    // ScaffoldMessenger queues SnackBars, so the copy hint would otherwise
    // stay off screen.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('detail-copy-direct-link')));
    await tester.pumpAndSettle();
    expect(clipboardText, isNotNull);
    expect(clipboardText, startsWith('http'));
    expect(clipboardText, contains('api_key='));
    // Fixed hint only — the URL (with its token) must never be echoed back.
    expect(find.text('已复制媒体直链（含访问令牌，请勿外传）'), findsOneWidget);
    for (final element in find
        .descendant(of: find.byType(SnackBar), matching: find.byType(Text))
        .evaluate()) {
      final text = (element.widget as Text).data ?? '';
      expect(text.contains('http'), isFalse);
      expect(text.contains('api_key'), isFalse);
      expect(text.contains(clipboardText!), isFalse);
    }
  });

  testWidgets('detail hides last watched date when the preference is off',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'UserData': {'LastPlayedDate': '2026-09-10T12:00:00.0000000Z'},
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );
    await state.updatePreferences(
      state.preferences.copyWith(showLastPlayedDate: false),
    );
    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('上次观看'), findsNothing);
  });

  testWidgets('detail shows more-from rail for the first studio and season',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1200));
    final studioQueries = <Map<String, dynamic>>[];
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'Studios': [
            {'Name': 'Acme Films', 'Id': 'studio-1'},
          ],
        };
      }
      if (request.queryParameters['StudioIds'] == 'studio-1') {
        studioQueries.add(request.queryParameters);
        return {
          'Items': [
            {'Id': 'item', 'Name': 'Movie', 'Type': 'Movie'},
            {'Id': 'other', 'Name': 'Other Acme Movie', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 2,
        };
      }
      if (request.path.endsWith('/Users/user/Items/ep2')) {
        return {
          'Id': 'ep2',
          'Name': 'Episode Two',
          'Type': 'Episode',
          'SeriesId': 'series',
          'SeriesName': 'Test Series',
          'SeasonId': 'season-1',
          'IndexNumber': 2,
        };
      }
      if (request.path.endsWith('/Shows/series/Episodes')) {
        expect(request.queryParameters['SeasonId'], 'season-1');
        return {
          'Items': [
            {'Id': 'ep1', 'Name': 'Episode One', 'Type': 'Episode'},
            {'Id': 'ep2', 'Name': 'Episode Two', 'Type': 'Episode'},
          ],
          'TotalRecordCount': 2,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('更多来自 Acme Films'), findsOneWidget);
    expect(find.byKey(const ValueKey('more-from-other')), findsOneWidget);
    // The item itself is filtered out of its own rail.
    expect(find.byKey(const ValueKey('more-from-item')), findsNothing);
    expect(studioQueries.single['IncludeItemTypes'], 'Movie,Series');

    // A new key so the same-typed DetailScreen gets fresh state.
    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          key: const ValueKey('episode-detail'),
          item: BaseItem(id: 'ep2', name: 'Episode Two', type: 'Episode'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('更多来自 Test Series'), findsOneWidget);
    expect(find.byKey(const ValueKey('more-from-ep1')), findsOneWidget);
    expect(find.byKey(const ValueKey('more-from-ep2')), findsNothing);
  });

  testWidgets('jump to episode scrolls to and highlights the row',
      (tester) async {
    _useDesktopView(tester, size: const Size(1280, 700));
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/series')) {
        return {'Id': 'series', 'Name': 'Test Series', 'Type': 'Series'};
      }
      if (request.path.endsWith('/Shows/series/Seasons')) {
        return {
          'Items': [
            {'Id': 'season-1', 'Name': 'Season 1', 'Type': 'Season'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Shows/series/Episodes')) {
        return {
          'Items': [
            for (var i = 1; i <= 30; i++)
              {
                'Id': 'episode-$i',
                'Name': 'Episode $i',
                'Type': 'Episode',
                'IndexNumber': i,
              },
          ],
          'TotalRecordCount': 30,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: SeriesScreen(
          series: BaseItem(id: 'series', name: 'Test Series', type: 'Series'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Season 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Season 1'));
    await tester.pumpAndSettle();

    // Episode 25 sits far below the fold in a 700px-tall window.
    final row25 = find.textContaining('25. Episode 25');
    expect(tester.getTopLeft(row25).dy, greaterThan(700));

    await tester.tap(find.byKey(const ValueKey('jump-episode')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('jump-episode-input')),
      '25',
    );
    await tester.tap(find.byKey(const ValueKey('jump-episode-go')));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(row25).dy, lessThan(700));
    final highlighted = tester
        .widgetList<Container>(find.ancestor(
          of: row25,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).border != null,
          ),
        ))
        .first;
    final border = (highlighted.decoration! as BoxDecoration).border! as Border;
    expect(border.top.width, 2);

    // Unknown numbers just report instead of scrolling.
    await tester.ensureVisible(find.byKey(const ValueKey('jump-episode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('jump-episode')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('jump-episode-input')),
      '99',
    );
    await tester.tap(find.byKey(const ValueKey('jump-episode-go')));
    await tester.pumpAndSettle();
    expect(find.text('本季中没有第 99 集'), findsOneWidget);
  });

  testWidgets('external player UI is gone from detail and settings pages',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1200));
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {'Id': 'item', 'Name': 'Movie', 'Type': 'Movie'};
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter, playback: true)],
    );

    // Detail page: the external-mpv button and its whole preference branch
    // no longer exist; there is nothing left to enable.
    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('play-external-mpv')), findsNothing);
    expect(find.text('使用外部 mpv 播放'), findsNothing);

    // Player settings: no external-player section and none of its controls.
    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放器').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('show-all-settings')));
    await tester.pumpAndSettle();
    expect(find.text('外部播放器'), findsNothing);
    expect(find.byKey(const ValueKey('external-mpv-enabled')), findsNothing);
    expect(find.byKey(const ValueKey('external-mpv-path')), findsNothing);
    expect(find.byKey(const ValueKey('external-mpv-proxy')), findsNothing);
  });

  testWidgets('more menu opens and copies a direct link without a runtime',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1200));
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/platform',
      (message) async {
        final codec = SystemChannels.platform.codec;
        final call = codec.decodeMethodCall(message!);
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
        }
        return codec.encodeSuccessEnvelope(null);
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMessageHandler('flutter/platform', null));
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'No Runtime',
          'Type': 'Movie',
          // No RunTimeTicks: the whole menu used to be gated on this field.
          'MediaSources': [
            {
              'Id': 'source-1',
              'Container': 'mkv',
              'SupportsDirectPlay': true,
              'SupportsDirectStream': true,
            },
          ],
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter, playback: true)],
    );
    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'No Runtime', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The trigger is now unconditional; only the two write actions are gated.
    expect(find.byKey(const ValueKey('detail-more-actions')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('detail-more-actions')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('detail-mark-progress')), findsNothing);
    expect(find.byKey(const ValueKey('detail-remove-resume')), findsNothing);
    expect(
      find.byKey(const ValueKey('detail-copy-direct-link')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('detail-copy-direct-link')));
    await tester.pumpAndSettle();
    expect(clipboardText, startsWith('http'));
    expect(clipboardText, contains('api_key='));
    expect(find.text('已复制媒体直链（含访问令牌，请勿外传）'), findsOneWidget);
  });

  testWidgets('player settings anchors cover every section without gaps',
      (tester) async {
    _useDesktopView(tester, size: const Size(1280, 900));
    final state = AppState.test();
    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放器').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('show-all-settings')));
    await tester.pumpAndSettle();

    // One ActionChip per section: eight after the external-player section was
    // removed. This is the UI-visible equivalent of
    // _sectionKeys.length == sectionTitles.length (both are private).
    final anchors = find.byType(ActionChip);
    expect(anchors, findsNWidgets(8));
    // Snapshot the callbacks: a jump collapses groups and rebuilds the list,
    // so re-running the finder between taps would miss widgets.
    final chips =
        anchors.evaluate().map((e) => e.widget as ActionChip).toList();

    // Driving every anchor exercises _jumpToSection(i, groupOf(i)): a stale
    // groupRanges or a short _sectionKeys would index allWidgets[i * 2] /
    // _sectionKeys[i] out of range, which surfaces as a test exception.
    for (final chip in chips) {
      chip.onPressed!();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'home daily recommendations pick random titles and honour the filter',
      (tester) async {
    _useDesktopView(tester, size: const Size(1280, 900));
    final recommendQueries = <Map<String, dynamic>>[];
    final adapter = StubHttpAdapter((request) {
      if (request.queryParameters['SortBy'] == 'Random') {
        recommendQueries.add(request.queryParameters);
        return {
          'Items': [
            {
              'Id': 'scary',
              'Name': 'Scary Movie',
              'Type': 'Movie',
              'OfficialRating': 'R',
              'BackdropImageTags': ['b1'],
            },
            {
              'Id': 'gory',
              'Name': 'Gory Show',
              'Type': 'Series',
              'Genres': ['Horror'],
              'BackdropImageTags': ['b2'],
            },
            {
              'Id': 'nice',
              'Name': 'Nice Movie',
              'Type': 'Movie',
              'OfficialRating': 'PG',
              'Genres': ['Comedy'],
              'BackdropImageTags': ['b3'],
            },
          ],
          'TotalRecordCount': 3,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
      preferences: const AppPreferences(
        dataCacheEnabled: false,
        recommendFilter: 'R\nhorror',
      ),
    );

    await tester.pumpWidget(_app(state: state, home: const HomeScreen()));
    await tester.pumpAndSettle();

    expect(recommendQueries, hasLength(1));
    expect(recommendQueries.single['IncludeItemTypes'], 'Movie,Series');
    expect(recommendQueries.single['IsPlayed'], 'false');
    // Only the unfiltered title reaches the hero.
    expect(find.text('Nice Movie'), findsOneWidget);
    expect(find.text('Scary Movie'), findsNothing);
    expect(find.text('Gory Show'), findsNothing);

    // The settings page edits the filter text and persists it on save.
    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('媒体库').first);
    await tester.pumpAndSettle();
    expect(find.text('每日推荐'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('recommend-filter')),
      'PG',
    );
    await tester.tap(find.byKey(const ValueKey('recommend-filter-save')));
    await tester.pumpAndSettle();
    expect(state.preferences.recommendFilter, 'PG');
  });

  testWidgets('backup settings: WebDAV config dialog, local backup and restore',
      (tester) async {
    _useDesktopView(tester, size: const Size(1280, 900));
    // Real file I/O behind the buttons: run outside the fake async zone.
    await tester.runAsync(() => _backupSettingsFlow(tester));
  });

  testWidgets('online subtitle credentials are edited on the player page',
      (tester) async {
    _useDesktopView(tester, size: const Size(1280, 900));
    final adapter = StubHttpAdapter((_) => emptyItems());
    final state = AppState.test(sessions: [_session('a', 'Server A', adapter)]);

    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放器').first);
    await tester.pumpAndSettle();
    // P2-7: player settings are grouped and collapsed by default. Expand all
    // groups so deep-linked controls exist in the widget tree.
    await tester.tap(find.byKey(const ValueKey('show-all-settings')));
    await tester.pumpAndSettle();
    final settingsList = _settingsPanelList();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('online-subtitles-save')),
      200,
      scrollable: settingsList,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('online-subtitles-opensubtitles')),
      findsOneWidget,
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('online-subtitles-opensubtitles')),
        matching: find.byType(TextField),
      ),
      ' os-key ',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('online-subtitles-assrt')),
        matching: find.byType(TextField),
      ),
      'assrt-tok',
    );
    // scrollUntilVisible can leave the button flush against the top edge of
    // the panel, where it is painted but not hit-testable.
    await tester
        .ensureVisible(find.byKey(const ValueKey('online-subtitles-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('online-subtitles-save')));
    await tester.pumpAndSettle();
    expect(state.preferences.player.openSubtitlesApiKey, 'os-key');
    expect(state.preferences.player.assrtToken, 'assrt-tok');
    expect(state.preferences.player.toPlayerJson()['onlineSubtitles'], {
      'openSubtitlesApiKey': 'os-key',
      'assrtToken': 'assrt-tok',
    });
  });
}

Future<void> _mpvConfigFlow(WidgetTester tester) async {
  final dir = await Directory.systemTemp.createTemp('sealplayer_conf_ui_');
  addTearDown(() async {
    // Let the async button handlers finish before the files go away.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    MpvConfigFile.directoryOverride = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });
  MpvConfigFile.directoryOverride = dir;

  final state = AppState.test();
  await tester.pumpWidget(
    _app(state: state, home: const Scaffold(body: SettingsScreen())),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('播放器').first);
  await tester.pumpAndSettle();
  // P2-7: player settings are grouped and collapsed by default.
  await tester.tap(find.byKey(const ValueKey('show-all-settings')));
  await tester.pumpAndSettle();

  // The editor sits far down the page: scroll it into view first.
  final settingsList = _settingsPanelList();
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('mpv-config-editor')),
    200,
    scrollable: settingsList,
  );
  await tester.pumpAndSettle();

  expect(find.byKey(const ValueKey('mpv-config-editor')), findsOneWidget);
  expect(find.byKey(const ValueKey('mpv-config-save')), findsOneWidget);
  expect(find.byKey(const ValueKey('mpv-config-open-editor')), findsOneWidget);

  // The editor reads the file in the background: the buttons stay disabled
  // until that finished.
  for (var i = 0; i < 200; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await tester.pump();
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('mpv-config-save')),
    );
    if (button.onPressed != null) break;
  }

  await tester.enterText(
    find.byKey(const ValueKey('mpv-config-editor')),
    'volume-max=130',
  );
  await tester.tap(find.byKey(const ValueKey('mpv-config-save')));
  for (var i = 0; i < 200; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await tester.pump();
    if ((await MpvConfigFile.read()).isNotEmpty) break;
  }
  await tester.pumpAndSettle();

  expect((await MpvConfigFile.read()).trim(), 'volume-max=130');
}

Future<void> _backupSettingsFlow(WidgetTester tester) async {
  final dir = await Directory.systemTemp.createTemp('sealplayer_backup_ui_');
  addTearDown(() async {
    // Let the async button handlers finish before the files go away.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await dir.delete(recursive: true);
  });

  final dialogs = _StubBackupDialogs();
  BackupFileDialogs.instance = dialogs;
  addTearDown(() => BackupFileDialogs.instance = BackupFileDialogs());

  final adapter = StubHttpAdapter((_) => emptyItems());
  final state = AppState.test(sessions: [_session('a', 'Server A', adapter)]);
  state.routeProbe = (_) async => true;
  state.credentialsCheck = (_) async {};

  // Real I/O runs outside the fake clock: wait for the handler, then pump.
  Future<void> settleIo(String message) async {
    for (var i = 0; i < 200; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await tester.pump();
      if (find.text(message).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  // The snackbars need a Scaffold (the home shell's, normally).
  await tester.pumpWidget(
    _app(state: state, home: const Scaffold(body: SettingsScreen())),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('备份与还原').first);
  await tester.pumpAndSettle();
  expect(find.text('同时备份本机设置'), findsOneWidget);
  expect(find.text('备份文件未加密，包含所有服务器访问令牌与凭据（WebDAV 密码、字幕与 Trakt 凭据），请勿外传。'),
      findsOneWidget);

  // WebDAV buttons stay disabled until the target is configured.
  OutlinedButton buttonIn(String key) => tester.widget<OutlinedButton>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(OutlinedButton),
        ),
      );
  expect(buttonIn('backup-webdav').onPressed, isNull);
  expect(buttonIn('restore-webdav').onPressed, isNull);

  // The config dialog validates the address before saving.
  await tester.tap(find.descendant(
    of: find.byKey(const ValueKey('webdav-config')),
    matching: find.byType(OutlinedButton),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('webdav-save')));
  await tester.pumpAndSettle();
  expect(find.text('请输入服务器地址'), findsOneWidget);
  await tester.enterText(
      find.byKey(const ValueKey('webdav-address')), 'dav.test');
  await tester.tap(find.byKey(const ValueKey('webdav-save')));
  await tester.pumpAndSettle();
  expect(find.text('服务器地址格式错误'), findsOneWidget);
  await tester.enterText(
      find.byKey(const ValueKey('webdav-address')), 'https://dav.test/dav');
  await tester.enterText(
      find.byKey(const ValueKey('webdav-username')), 'alice');
  await tester.enterText(
      find.byKey(const ValueKey('webdav-password')), 's3cret');
  await tester.tap(find.byKey(const ValueKey('webdav-save')));
  await tester.pumpAndSettle();
  final webDav = state.preferences.backupWebDav;
  expect(webDav.serverAddress, 'https://dav.test/dav');
  expect(webDav.username, 'alice');
  expect(webDav.password, 's3cret');
  expect(webDav.filePath, WebDavBackupConfig.defaultFilePath);
  expect(buttonIn('backup-webdav').onPressed, isNotNull);
  expect(buttonIn('restore-webdav').onPressed, isNotNull);

  // Local backup goes through the save dialog and writes the file.
  await tester.tap(find.byKey(const ValueKey('backup-settings')));
  await tester.pumpAndSettle();
  expect(state.preferences.backupSettings, isTrue);
  final savePath = '${dir.path}${Platform.pathSeparator}out.json';
  dialogs.savePath = savePath;
  await tester.tap(find.descendant(
    of: find.byKey(const ValueKey('backup-local')),
    matching: find.byType(OutlinedButton),
  ));
  await settleIo('备份成功');
  expect(dialogs.lastSaveName, startsWith(AppBackup.fileNamePrefix));
  expect(find.text('备份成功'), findsOneWidget);
  final written = AppBackup.decode(File(savePath).readAsStringSync());
  expect(written.servers.single.profile.id, 'a');
  expect(written.preferences?.backupSettings, isTrue);
  // Dismiss the success toast so the restore's is not queued behind it.
  tester
      .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
      .clearSnackBars();
  await tester.pumpAndSettle();

  // Restore asks for confirmation, then replaces the servers.
  final restorePath = '${dir.path}${Platform.pathSeparator}in.json';
  File(restorePath).writeAsStringSync(AppBackup(
    createdAt: DateTime.now(),
    servers: [
      const BackupServer(
        profile: ServerProfile(
          id: 'b',
          displayName: 'Server B',
          serverUrl: 'http://b.test',
          username: 'bob',
        ),
      ),
    ],
  ).encode());
  dialogs.openPath = restorePath;
  await tester.tap(find.descendant(
    of: find.byKey(const ValueKey('restore-local')),
    matching: find.byType(OutlinedButton),
  ));
  await tester.pumpAndSettle();
  expect(find.text('还原将覆盖当前已存在的服务器'), findsOneWidget);
  await tester.tap(find.text('取消'));
  await tester.pumpAndSettle();
  expect(state.sessions.single.profile.id, 'a');
  await tester.tap(find.descendant(
    of: find.byKey(const ValueKey('restore-local')),
    matching: find.byType(OutlinedButton),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('restore-confirm')));
  await settleIo('还原成功');
  expect(state.sessions.single.profile.id, 'b');
  expect(find.text('还原成功'), findsOneWidget);
}
