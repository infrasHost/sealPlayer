import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/windows_ime.dart';
import '../search/search_page.dart';
import '../servers/server_dialog.dart';
import '../servers/server_editor.dart';
import 'seerr_auth.dart';
import 'seerr_browse_view.dart';
import 'seerr_client.dart' show SeerrException;
import 'seerr_discover_view.dart';
import 'seerr_models.dart';
import 'seerr_providers.dart';
import 'seerr_requests_view.dart';
import 'seerr_widgets.dart';

class SeerrPage extends ConsumerWidget {
  const SeerrPage({super.key, this.detail});
  final Widget? detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(currentServerProvider);
    final l = AppLocalizations.of(context);
    final configured = server != null && server.seerrUrl.isNotEmpty;
    final session = configured ? ref.watch(seerrSessionProvider) : null;
    final verify =
        configured &&
        (ref.watch(seerrPasswordRequiredProvider) ||
            session?.error is SeerrPasswordRequired);
    final ready =
        !verify &&
        session?.value != null &&
        session?.isReloading == false &&
        identical(session!.value!.api, ref.watch(seerrApiProvider));
    Widget body;
    if (ready) {
      body = detail ?? const _Sections();
    } else {
      final settings = server == null
          ? null
          : SeerrButton(
              label: l.seerrEditServer,
              primary: !configured,
              icon: FluentIcons.settings,
              onPressed: () => editServer(context, server),
            );
      final message = !configured
          ? SeerrMessage(
              title: l.seerrSetup,
              icon: FluentIcons.circle_plus,
              description: l.seerrSetupHint(
                server?.displayName ?? l.navServers,
              ),
              action: settings,
            )
          : verify
          ? _Verify(server)
          : session!.hasError
          ? SeerrMessage(
              title: l.seerrLoadFailed,
              description: switch (session.error) {
                SeerrException(badCertificate: true) =>
                  l.seerrConfigCertificate,
                _ => l.seerrConnectionHint,
              },
              action: settings,
              onRetry: () => ref.invalidate(seerrSessionProvider),
            )
          : const ProgressRing();
      body = SafeArea(
        child: Column(
          children: [
            if (detail != null)
              WindowChromeBar(
                leading: WindowRoundButton(
                  label: l.back,
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go('/discover'),
                  child: const Icon(FluentIcons.back),
                ),
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(
                    SealSpace.browseInset(MediaQuery.sizeOf(context).width),
                  ),
                  child: message,
                ),
              ),
            ),
          ],
        ),
      );
    }
    // AppShell already supplies the full-window HomeBackdrop.
    final user = session?.value?.user;
    return KeyedSubtree(
      key: ValueKey((
        server?.id,
        server?.seerrUrl,
        user?.id,
        user?.permissions.value,
      )),
      child: body,
    );
  }
}

class _Verify extends ConsumerStatefulWidget {
  const _Verify(this.server);
  final Server server;

  @override
  ConsumerState<_Verify> createState() => _VerifyState();
}

class _VerifyState extends ConsumerState<_Verify> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(seerrClientProvider).login(_password.text);
      if (mounted) ref.invalidate(seerrSessionProvider);
    } catch (error) {
      if (!mounted) return;
      final l = AppLocalizations.of(context);
      setState(() {
        _busy = false;
        _error = switch (error) {
          SeerrPasswordRequired() => l.seerrVerifyRejected,
          SeerrException(badCertificate: true) => l.seerrConfigCertificate,
          _ => l.seerrConfigUnavailable,
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SeerrMessage(
      icon: FluentIcons.lock,
      title: l.seerrVerify,
      description: l.seerrVerifyHint,
      action: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            widget.server.seerrUrl,
            textAlign: TextAlign.center,
            style: const TextStyle(color: SealColors.textPrimary, fontSize: 13),
          ),
          Row(
            spacing: 10,
            children: [
              Text(
                l.loginUsername,
                style: const TextStyle(color: SealColors.textSecondary),
              ),
              Expanded(
                child: Text(
                  widget.server.username,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          PasswordImeScope(
            child: TextBox(
              key: const Key('seerrPassword'),
              controller: _password,
              obscureText: true,
              enabled: !_busy,
              placeholder: l.loginPassword,
              keyboardType: TextInputType.visiblePassword,
              enableSuggestions: false,
              autocorrect: false,
              onSubmitted: (_) => _submit(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: serverFieldDecoration,
              foregroundDecoration: serverFieldForegroundDecoration,
            ),
          ),
          if (_error case final error?)
            InfoBar.error(title: Text(error), isLong: true),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              SeerrButton(
                label: l.seerrEditServer,
                onPressed: _busy
                    ? null
                    : () => editServer(context, widget.server),
              ),
              if (_busy)
                const ProgressRing()
              else
                SeerrButton(
                  label: l.seerrVerifyAction,
                  primary: true,
                  onPressed: _submit,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _Section { discover, movies, tv, requests }

class _Sections extends ConsumerStatefulWidget {
  const _Sections();
  @override
  ConsumerState<_Sections> createState() => _SectionsState();
}

class _SectionsState extends ConsumerState<_Sections> {
  _Section _selected = _Section.discover;

  final _header = GlobalKey();

  void _resetScroll() {
    final header = _header.currentContext;
    if (header != null) seerrScrollToStart(header);
  }

  void _select(_Section section) {
    ref.read(seerrSearchTermProvider.notifier).state = '';
    setState(() => _selected = section);
    _resetScroll();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(seerrSearchTermProvider, (_, _) => _resetScroll());
    final term = ref.watch(seerrSearchTermProvider);
    final l = AppLocalizations.of(context);
    final pending = ref.watch(seerrPendingProvider);
    final session = ref.watch(seerrSessionProvider);
    final manage = session.requireValue.user.permissions.manageRequests;
    final section = term.isNotEmpty ? null : _selected;
    final safe = MediaQuery.paddingOf(context);
    final inset = SealSpace.browseInset(MediaQuery.sizeOf(context).width);
    return SingleChildScrollView(
      key: const Key('seerrScroll'),
      padding: EdgeInsets.fromLTRB(
        inset,
        safe.top + SealSpace.sm,
        inset,
        safe.bottom + 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            key: _header,
            spacing: SealSpace.md,
            runSpacing: SealSpace.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SectionTabs(
                current: section,
                pending: pending.value ?? 0,
                onSelected: _select,
              ),
              SeerrTag(manage ? l.seerrModerator : l.seerrConnected),
            ],
          ),
          if (session.hasError || pending.hasError)
            Padding(
              padding: const EdgeInsets.only(top: SealSpace.md),
              child: SeerrRetry(() {
                if (session.hasError) ref.invalidate(seerrSessionProvider);
                if (pending.hasError) ref.invalidate(seerrPendingProvider);
              }),
            ),
          ContentMotion(
            index: section?.index ?? _Section.values.length,
            directional: true,
            child: Padding(
              key: ValueKey((section, term)),
              padding: EdgeInsets.only(
                top: section == _Section.discover ? 0 : SealSpace.lg,
              ),
              child: switch (section) {
                _Section.discover => SeerrDiscoverView(
                  onRequests: () => _select(_Section.requests),
                ),
                _Section.movies => const SeerrBrowseView(type: SeerrType.movie),
                _Section.tv => const SeerrBrowseView(type: SeerrType.tv),
                _Section.requests => const SeerrRequestsView(),
                null => SeerrBrowseView(term: term),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTabs extends StatelessWidget {
  const _SectionTabs({
    required this.current,
    required this.pending,
    required this.onSelected,
  });
  final _Section? current;
  final int pending;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final labels = [l.navDiscover, l.seerrMovies, l.seerrTv, l.seerrRequests];
    final style = FluentTheme.of(context).typography.body!;
    final countStyle = style.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: SealColors.textSecondary,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double measure(String text, TextStyle style) => TextPainter.computeWidth(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: scaler,
    ).ceilToDouble();
    final widths = [
      for (final tab in _Section.values)
        math.max(42.0, measure(labels[tab.index], style)) +
            SealSpace.xl +
            (tab == _Section.requests && pending > 0
                ? 6 + measure('$pending', countStyle)
                : 0),
    ];
    const inset = SealSpace.xs;
    return WindowGlass(
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {...PointerDeviceKind.values},
          scrollbars: false,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Stack(
            children: [
              if (current case final tab?)
                AnimatedPositionedDirectional(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : SealMotion.short,
                  curve: Curves.easeOutCubic,
                  start: widths
                      .take(tab.index)
                      .fold<double>(inset, (x, w) => x + w),
                  width: widths[tab.index] - 2 * inset,
                  top: inset,
                  bottom: inset,
                  child: DecoratedBox(
                    key: const Key('seerrIndicator'),
                    decoration: navigationIndicator,
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final tab in _Section.values)
                    Semantics(
                      selected: tab == current,
                      child: HoverButton(
                        key: ValueKey('seerrTab:${tab.name}'),
                        onPressed: () => onSelected(tab),
                        builder: (context, states) => Container(
                          width: widths[tab.index],
                          constraints: const BoxConstraints(
                            minHeight: browseChromeHeight,
                          ),
                          padding: const EdgeInsets.all(inset),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: tab != current && states.isHovered
                                  ? SealColors.glassHover
                                  : Colors.transparent,
                              border: states.isFocused
                                  ? Border.all(color: SealColors.accent)
                                  : null,
                              borderRadius: navigationIndicator.borderRadius,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 6,
                              children: [
                                Text(labels[tab.index], style: style),
                                if (tab == _Section.requests && pending > 0)
                                  Text('$pending', style: countStyle),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
