import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart' show appVersion;
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/smooth_scroll.dart';
import 'package:sealplayer2/features/settings/about_releases.dart';
import 'package:sealplayer2/features/settings/about_settings.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';
import 'package:sealplayer2/player/player_prefs.dart';
import 'package:yaml/yaml.dart';

import 'support/fake_emby.dart';

const _current = '$releasesUrl/tag/v$appVersion';

Map<String, Object?> _release({
  String version = appVersion,
  String body = '',
}) => {
  'tag_name': 'v$version',
  'html_url': '$releasesUrl/tag/v$version',
  'prerelease': false,
  'draft': false,
  'body': body,
};

void main() {
  test('Chinese and English include the same messages and metadata', () {
    Set<String> keys(String lang) {
      final arb = File('lib/core/l10n/app_$lang.arb').readAsStringSync();
      return (jsonDecode(arb) as Map<String, dynamic>).keys.toSet();
    }

    expect(keys('zh'), keys('en'));
  });

  late List<String> opened;
  late StubHttpAdapter adapter;
  Object? latest, current;
  setUp(() {
    opened = [];
    latest = _release();
    current = _release(body: '## 更新内容');
    adapter = StubHttpAdapter(
      (request) => request.path == 'latest' ? latest : current,
    );
  });

  Future<void> show(
    WidgetTester t, {
    String mpv = 'mpv v0.42.0-5-g55d3feb45',
    String support = 'build',
    Future<void> Function(String)? openFolder,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1100, 1080);
    addTearDown(t.view.reset);
    final container = ProviderContainer.test(
      overrides: [
        mpvVersionProvider.overrideWith((_) async => mpv),
        supportDirProvider.overrideWithValue(support),
        if (openFolder != null)
          openFolderProvider.overrideWithValue(openFolder),
      ],
    );
    container.read(releaseDioProvider).httpClientAdapter = adapter;
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: FluentApp(
          theme: sealTheme,
          scrollBehavior: const SealScrollBehavior(),
          locale: const Locale('zh'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: SmoothScroll(
            child: SingleChildScrollView(
              child: AboutSettings(onOpen: opened.add),
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
  }

  testWidgets(
    'shows full versions and opens the project after a single click',
    (t) async {
      final version =
          loadYaml(File('pubspec.yaml').readAsStringSync())['version']
              as String;
      const window = MethodChannel('sealplayer/window');
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(window, (call) async {
        expect(call.method, 'buildNumber');
        return int.parse(version.split('+').last);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(window, null));
      await show(t);
      await t.pumpAndSettle();
      const hash = String.fromEnvironment('SEAL_GIT_HASH');
      final revision = hash.isEmpty ? '' : '（$hash）';
      expect(
        find.text('主程序版本：$version$revision · 播放器核心 MPV 版本：0.42.0（55d3feb45）'),
        findsOneWidget,
      );
      await t.tap(find.byType(SvgPicture));
      await t.pump(const Duration(milliseconds: 350));
      expect(opened, [repositoryUrl]);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'creates and opens the exact support log folder, including spaces and Unicode',
    (t) async {
      final root = Directory.systemTemp.createTempSync('seal-logs-');
      addTearDown(() => root.deleteSync(recursive: true));
      final support = path.join(
        root.path,
        '海豹 Café',
        'infrasHost',
        'Seal Player',
      );
      final expected = path.join(support, 'logs');
      late Completer<String> folder;
      await show(
        t,
        support: support,
        openFolder: (target) async {
          expect(Directory(target).existsSync(), isTrue);
          folder.complete(target);
        },
      );
      await t.pumpAndSettle();
      expect(Directory(expected).existsSync(), isFalse);
      final opened = await t.runAsync(() async {
        folder = Completer<String>();
        await t.tap(find.text('打开日志目录'));
        return folder.future.timeout(const Duration(seconds: 3));
      });
      expect(opened, expected);
      await t.pumpAndSettle();
    },
  );

  testWidgets(
    'checks once, disables refresh while busy, then shows latest, new and failed',
    (t) async {
      final waiting = Completer<Object?>();
      latest = waiting.future;
      await show(t);
      expect(find.text('正在检查更新…'), findsOneWidget);
      expect(find.byType(ProgressRing), findsOneWidget);
      expect(
        t.widget<Button>(find.widgetWithText(Button, '正在检查…')).onPressed,
        isNull,
      );
      waiting.complete(_release());
      await t.pumpAndSettle();
      expect(find.text('当前已是最新版本'), findsOneWidget);
      expect(
        t.widget<Icon>(find.byIcon(FluentIcons.check_mark)).color,
        SealColors.success,
      );
      expect(adapter.requests, hasLength(2));
      latest = _release(version: '99.0.0');
      await t.tap(find.text('检查更新'));
      await t.pumpAndSettle();
      expect(find.textContaining('检测到新版本 99.0.0'), findsOneWidget);
      expect(
        t
            .widget<Icon>(find.byIcon(FluentIcons.status_circle_exclamation))
            .color,
        const Color(0xFFF0B84D),
      );
      await t.tap(find.text('发布页面'));
      await t.tap(find.text('前往更新发布页面'));
      expect(opened, ['$releasesUrl/tag/v99.0.0', _current]);
      latest = (403, 'rate limit');
      await t.tap(find.text('检查更新'));
      await t.pumpAndSettle();
      expect(find.text('暂时无法确认是否有新版本'), findsOneWidget);
      expect(
        t.widget<InfoBar>(find.byType(InfoBar)).severity,
        InfoBarSeverity.warning,
      );
      expect(find.text('检查更新失败，请检查网络后重试。'), findsOneWidget);
      expect(find.text('更新内容'), findsOneWidget);
      expect(adapter.requests, hasLength(4));
    },
  );

  testWidgets(
    'reader keeps its size through loading, failure, missing tag and empty release',
    (t) async {
      final waiting = Completer<Object?>();
      current = waiting.future;
      await show(t, mpv: 'mpv v0.42.0');
      expect(find.textContaining('播放器核心 MPV 版本：0.42.0（'), findsNothing);
      expect(find.text('正在加载更新说明…'), findsOneWidget);
      final visit = find.text('前往更新发布页面');
      final footer = t.getRect(visit);
      waiting.complete((503, 'offline'));
      await t.pumpAndSettle();
      expect(find.text('暂时无法加载更新说明，请稍后重试。'), findsOneWidget);
      expect(t.getRect(visit), footer);
      for (final response in [(404, 'missing'), _release(body: '  ')]) {
        current = response;
        await t.tap(find.text('检查更新'));
        await t.pumpAndSettle();
        expect(find.text('这个版本没有发布更新说明。'), findsOneWidget);
        expect(t.getRect(visit), footer);
        await t.tap(visit);
      }
      expect(opened, [releasesUrl, _current]);
      current = _release(body: '## 更新内容');
      await t.tap(find.text('检查更新'));
      await t.pumpAndSettle();
      expect(find.text('更新内容'), findsOneWidget);
      expect(t.getRect(visit), footer);
    },
  );

  testWidgets(
    'Markdown typography, safe interactive links and independent wheel scrolling',
    (t) async {
      final manager = FocusManager.instance;
      final strategy = manager.highlightStrategy;
      manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => manager.highlightStrategy = strategy);
      const sample = '''
## 更新内容

### 修复

- **登录** 更顺畅，使用 `SealPlayer.exe`。
- [文档](https://example.org/notes) 和 [本地](file:///C:/notes)

![图片](https://example.org/img.png)

<script>hidden()</script>

''';
      current = _release(body: sample + ('\n- 更多内容' * 50));
      await show(t);
      await t.pumpAndSettle();
      final reader = find
          .ancestor(
            of: find.byType(MarkdownBody),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      expect(t.getSize(reader).height, 214); // 216 with the two 1 px borders.
      TextStyle style(String text) {
        final full = t.widget<RichText>(
          find.descendant(
            of: find.byType(MarkdownBody),
            matching: find.textContaining(text, findRichText: true),
          ),
        );
        final offset = full.text.toPlainText().indexOf(text);
        return full.text
            .getSpanForPosition(TextPosition(offset: offset))!
            .style!;
      }

      expect(style('更新内容').fontSize, 16);
      expect(style('修复').fontSize, 14);
      expect(style('修复').fontWeight, FontWeight.w600);
      expect(find.text('•'), findsWidgets);
      expect(style('登录').fontWeight, FontWeight.w600);
      expect(style('登录').color, SealColors.textPrimary);
      expect(style('更顺畅').color, SealColors.textSecondary);
      expect(style('SealPlayer.exe').fontFamily, 'Consolas');
      expect(find.byType(Image), findsNothing);
      expect(find.textContaining('hidden()'), findsNothing);
      final link = find.text('文档');
      expect(
        t.widget<Text>(link).style!.decorationColor,
        const Color(0x59FFFFFF),
      );
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(t.getCenter(link));
      await t.pumpAndSettle();
      expect(t.widget<Text>(link).style!.decorationColor, SealColors.accent);
      await t.tap(link);
      await t.tap(find.text('本地'));
      expect(opened, ['https://example.org/notes']);
      final visit = find.text('前往更新发布页面');
      final before = t.getRect(visit);
      final notes = find.text('更新内容');
      final top = t.getTopLeft(notes).dy;
      await t.sendEventToBinding(
        PointerScrollEvent(
          position: t.getCenter(reader),
          scrollDelta: const Offset(0, 150),
        ),
      );
      await t.pumpAndSettle();
      expect(t.getTopLeft(notes).dy, lessThan(top));
      expect(t.getRect(visit), before);
    },
  );
}
