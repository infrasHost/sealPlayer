import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/windows_ime.dart';
import '../search/search_page.dart';
import '../servers/server_editor.dart';
import 'seerr_auth.dart';
import 'seerr_browse_view.dart';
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
        !verify && session?.value != null && session?.isReloading == false;
    Widget body;
    if (ready) {
      body = detail ?? const SafeArea(child: _Sections());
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
              description: l.seerrConnectionHint,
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
                  padding: const EdgeInsets.all(18),
                  child: message,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      key: ValueKey((server?.id, server?.seerrUrl)),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF13171F), SealColors.backgroundDeep],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned(
            left: -180,
            top: -255,
            width: 820,
            height: 510,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Color(0x247E62FF), Colors.transparent],
                ),
              ),
            ),
          ),
          const Positioned(
            right: -140,
            top: -180,
            width: 620,
            height: 440,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Color(0x1F4A90E2), Colors.transparent],
                ),
              ),
            ),
          ),
          body,
        ],
      ),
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
  bool _failed = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await ref.read(seerrClientProvider).login(_password.text);
      if (mounted) ref.invalidate(seerrSessionProvider);
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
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
            style: const TextStyle(color: Color(0xFFD9CCFF), fontSize: 13),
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
              highlightColor: Colors.transparent,
              unfocusedColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: WidgetStateProperty.resolveWith(
                (s) => BoxDecoration(
                  color: const Color(0xFF11151C),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: s.isFocused
                        ? SealColors.accent
                        : const Color(0x38FFFFFF),
                  ),
                ),
              ),
            ),
          ),
          if (_failed)
            Text(
              l.seerrVerifyRejected,
              style: const TextStyle(color: SeerrColors.danger, fontSize: 13),
            ),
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

  void _select(_Section section) {
    ref.read(seerrSearchTermProvider.notifier).state = '';
    setState(() => _selected = section);
  }

  @override
  Widget build(BuildContext context) {
    final term = ref.watch(seerrSearchTermProvider);
    final l = AppLocalizations.of(context);
    final pending = ref.watch(seerrPendingProvider).value ?? 0;
    final manage = ref
        .watch(seerrSessionProvider)
        .requireValue
        .user
        .permissions
        .manageRequests;
    final section = term.isNotEmpty ? null : _selected;
    final narrow = MediaQuery.sizeOf(context).width < 500;
    return SingleChildScrollView(
      key: ValueKey((section, term)),
      padding: EdgeInsets.fromLTRB(narrow ? 14 : 24, 8, narrow ? 14 : 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0x0DFFFFFF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SeerrColors.hairline),
                ),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final tab in _Section.values)
                      _SectionButton(
                        key: ValueKey('seerrTab:${tab.name}'),
                        label: [
                          l.navDiscover,
                          l.seerrMovies,
                          l.seerrTv,
                          l.seerrRequests,
                        ][tab.index],
                        icon: [
                          FluentIcons.glimmer,
                          FluentIcons.video,
                          FluentIcons.my_movies_t_v,
                          FluentIcons.clock,
                        ][tab.index],
                        compact: narrow,
                        count: tab == _Section.requests ? pending : 0,
                        selected: section == tab,
                        onPressed: () => _select(tab),
                      ),
                  ],
                ),
              ),
              SeerrTag(
                manage ? l.seerrModerator : l.seerrConnected,
                color: manage ? SealColors.success : SeerrColors.faint,
              ),
            ],
          ),
          ContentMotion(
            index: section?.index ?? 4,
            directional: true,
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
        ],
      ),
    );
  }
}

class _SectionButton extends StatelessWidget {
  const _SectionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.compact,
    required this.count,
    required this.onPressed,
  });
  final String label;
  final IconData icon;
  final bool selected, compact;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => HoverButton(
    onPressed: onPressed,
    builder: (context, states) {
      final ink = selected || states.isHovered
          ? SealColors.textPrimary
          : SealColors.textSecondary;
      return Semantics(
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : SealMotion.short,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 5 : 12,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0x24FFFFFF)
                : states.isHovered
                ? const Color(0x10FFFFFF)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: states.isFocused
                  ? SealColors.accent
                  : selected
                  ? const Color(0x33FFFFFF)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (!compact) Icon(icon, size: 14, color: ink),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: compact ? 12 : 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: ink,
                  ),
                ),
              ),
              if (count > 0) SeerrTag(count.toString()),
            ],
          ),
        ),
      );
    },
  );
}
