import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';

class Startup extends StatefulWidget {
  const Startup({super.key, required this.initialize});

  final Future<Widget> Function() initialize;

  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup> {
  Widget? _app;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_start());
    });
  }

  Future<void> _start() async {
    try {
      final app = await widget.initialize();
      if (mounted) setState(() => _app = app);
    } on Object catch (error, stack) {
      AppLog.error('local startup failed', error, stack);
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    if (!_failed) return;
    setState(() => _failed = false);
    unawaited(_start());
  }

  @override
  Widget build(BuildContext context) =>
      _app ??
      StartupWindow(
        builder: (context, quit) {
          final labels = AppLocalizations.of(context);
          final chinese = labels.localeName.startsWith('zh');
          if (!_failed) {
            return StartupProgress(
              chinese ? '正在读取本地数据…' : 'Reading local data…',
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            spacing: SealSpace.lg,
            children: [
              InfoBar.error(
                title: Text(
                  chinese
                      ? '无法读取本地数据或登录信息。请检查磁盘空间和访问权限后重试。'
                      : 'Cannot read local data or sign-in information. Check disk space and permissions, then retry.',
                ),
              ),
              Wrap(
                spacing: SealSpace.sm,
                children: [
                  FilledButton(onPressed: _retry, child: Text(labels.retry)),
                  Button(onPressed: quit, child: Text(labels.close)),
                ],
              ),
            ],
          );
        },
      );
}

class StartupWindow extends StatefulWidget {
  const StartupWindow({
    super.key,
    this.locale,
    this.onClose,
    required this.builder,
  });

  final Locale? locale;
  final Future<void> Function()? onClose;
  final Widget Function(BuildContext, Future<void> Function()) builder;

  @override
  State<StartupWindow> createState() => _StartupWindowState();
}

class _StartupWindowState extends State<StartupWindow> {
  static const _window = MethodChannel('sealplayer/window');
  bool _closing = false;

  Future<void> _quit() async {
    if (_closing) return;
    _closing = true;
    try {
      await widget.onClose?.call();
    } on Object catch (error, stack) {
      AppLog.error('startup shutdown failed', error, stack);
    }
    try {
      await _window.invokeMethod<void>('quit');
    } on MissingPluginException {
      return;
    }
  }

  @override
  void initState() {
    super.initState();
    _window.setMethodCallHandler((call) async {
      if (call.method == 'quit' || call.method == 'close') await _quit();
    });
    unawaited(
      _window
          .invokeMethod<void>('setCloseHandled', true)
          .catchError((Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) => FluentApp(
    debugShowCheckedModeBanner: false,
    theme: sealTheme,
    scrollBehavior: const SealScrollBehavior(),
    locale: widget.locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      FluentLocalizations.delegate,
    ],
    home: StandaloneWindow(
      child: ColoredBox(
        color: SealColors.backgroundDeep,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(SealSpace.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Builder(
                builder: (context) => widget.builder(context, _quit),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class StartupProgress extends StatelessWidget {
  const StartupProgress(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: SealSpace.lg,
    children: [
      SvgPicture.asset('assets/logo.svg', width: 80, height: 80),
      const SizedBox.square(dimension: 24, child: ProgressRing(strokeWidth: 2)),
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 650),
        curve: const Interval(.8, 1),
        builder: (context, opacity, child) =>
            Opacity(opacity: opacity, child: child),
        child: Text(
          message,
          style: const TextStyle(color: SealColors.textSecondary),
        ),
      ),
    ],
  );
}
