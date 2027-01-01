import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/emby_client.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/panel_segments.dart';
import '../../core/widgets/seal_slider.dart';
import '../home/home_page.dart' show resumeProvider;
import '../detail/detail_playback.dart' show sourceTitle;
import '../offline/offline_controls.dart';
import '../offline/offline_manager.dart';
import '../offline/offline_record.dart';
import '../offline/offline_widgets.dart' show OfflinePoster, offlineTitle;
import '../settings/settings_widgets.dart';
import '../../core/widgets/media.dart' show describeError;
import '../../player/playback_logic.dart';
import '../../player/playback_session.dart';
import '../../player/watch_sync.dart';
import '../../core/widgets/windows_ime.dart';
import '../servers/server_dialog.dart';
import 'beacon.dart';

part 'beacon_sections.dart';
part 'beacon_settings.dart';

part 'beacon_actions.dart';
part 'beacon_room_view.dart';

Future<void> showDownloadRoom(BuildContext context, OfflineRecord row) async {
  final navigate = await showOfflineDialog<VoidCallback>(
    context: context,
    builder: (dialog) => OfflineDialog(
      title: AppLocalizations.of(dialog).watchTogether,
      onClose: () => Navigator.pop(dialog),
      content: BeaconPanel(
        download: row,
        dialogContext: context,
        onNavigate: (action) => Navigator.pop(dialog, action),
      ),
      actions: const [],
    ),
  );
  if (context.mounted) navigate?.call();
}

class BeaconPanel extends ConsumerStatefulWidget {
  const BeaconPanel({
    super.key,
    this.player,
    this.download,
    this.compact = false,
    this.dialogContext,
    this.onNavigate,
  });
  final PlaybackSession? player;
  final OfflineRecord? download;
  final bool compact;
  final BuildContext? dialogContext;
  final ValueChanged<VoidCallback>? onNavigate;
  @override
  ConsumerState<BeaconPanel> createState() => _BeaconPanelState();
}

class _BeaconPanelState extends ConsumerState<BeaconPanel> {
  late final beacon = ref.read(beaconProvider);
  final _code = TextEditingController(), _password = TextEditingController();
  String _buffer = 'independent';
  String? _account, _error;
  Invitation? _invitation;
  bool _busy = false;
  bool _exported = false;
  bool _creating = false;
  String _joinPolicy = 'code';
  String? _resumeId, _newPolicy;
  String? _closing;
  (int, String, VersionMissing)? _missing;
  AppLocalizations get labels => AppLocalizations.of(context);

  @override
  void initState() {
    super.initState();
    _creating = widget.download != null;
    _account = widget.download?.serverId ?? widget.player?.accountId;
    _resumeId =
        widget.download?.item.id ??
        (widget.player?.offline == true ? widget.player?.item?.id : null);
    beacon.refreshReachability();
  }

  @override
  void dispose() {
    for (final controller in [_code, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _leave({bool close = false}) async {
    _password.clear();
    _newPolicy = null;
    _missing = null;
    await beacon.leave(close: close);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || beacon.busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _closing = null;
    });
    try {
      await action();
    } on Object catch (e) {
      if (e is BeaconError && e.code == 'cancelled') return;
      if (!mounted) {
        if (beacon.room == null) {
          beacon.reportFailure(e is BeaconError ? e.code : 'network');
        }
        return;
      }
      if (e is BeaconError && e.code == 'invalid_invite') _invitation = null;
      _error = e is EmbyApiException
          ? roomPlaybackMessage(context, e)
          : beaconMessage(context, e is BeaconError ? e.code : 'network');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _update(VoidCallback change) => setState(change);

  Future<void> _settings() async {
    final router = GoRouter.of(widget.dialogContext ?? context);
    Future<void> navigate() => router.push<void>('/settings?tab=beacon');
    if (widget.onNavigate case final leave?) {
      leave(navigate);
    } else {
      final player = widget.player;
      try {
        if (player != null) await setInputMethod(true);
        if (mounted) await navigate();
      } finally {
        if (mounted && player != null) await setInputMethod(false);
      }
    }
  }

  List<Widget> _login(bool busy) {
    final site = _invitation?.origin ?? beacon.service.origin;
    return [
      if (beacon.configured)
        InfoBar.warning(title: Text(labels.roomErrorInvalidAccess)),
      Text(site, maxLines: 2, overflow: TextOverflow.ellipsis),
      FilledButton(
        onPressed: busy
            ? null
            : () => _run(
                () => _signIn(
                  widget.dialogContext ?? context,
                  beacon,
                  site,
                  overVideo: widget.player != null,
                ),
              ),
        child: Text(labels.roomBrowserLogin),
      ),
      Text(labels.roomSignInToJoin),
      ..._invitationFields(busy),
    ];
  }

  List<Widget> _invitationFields(bool busy) => [
    InfoLabel(
      label: labels.roomInvitationHint,
      child: TextBox(
        controller: _code,
        enabled: !busy,
        autocorrect: false,
        enableSuggestions: false,
        decoration: serverFieldDecoration,
        foregroundDecoration: serverFieldForegroundDecoration,
        onChanged: _paste,
      ),
    ),
    if (_invitation case final invite?)
      Text(
        '${invite.invite == null ? labels.roomInvite : labels.roomSingleInvite} · ${invite.origin}',
      ),
  ];

  List<Widget> _lobby(bool busy) {
    final switching =
        _invitation != null && _invitation!.origin != beacon.origin;
    final create = _creating && !switching;
    return [
      Row(
        spacing: SealSpace.sm,
        children: [
          Tooltip(
            message: labels.roomSignedIn,
            child: const Icon(
              FluentIcons.circle_fill,
              size: 7,
              color: SealColors.success,
            ),
          ),
          Expanded(
            child: Tooltip(
              message: beacon.origin,
              child: Text(
                Uri.parse(beacon.origin).authority,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: FluentTheme.of(context).typography.bodyStrong,
              ),
            ),
          ),
          if (!switching)
            Tooltip(
              message: labels.traktSignOut,
              child: IconButton(
                onPressed: busy ? null : () => _run(_logout),
                icon: const Icon(FluentIcons.sign_out, size: 16),
              ),
            ),
        ],
      ),
      PanelSegments(
        labels: [labels.roomJoinTab, labels.roomCreateTab],
        selected: create ? 1 : 0,
        onChanged: busy || switching
            ? null
            : (index) => setState(() {
                if (_creating != (index == 1)) _password.clear();
                _creating = index == 1;
                _error = null;
              }),
      ),
      ContentMotion(
        index: create ? 1 : 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.md,
          children: [
            if (create)
              Consumer(
                builder: (_, ref, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: SealSpace.md,
                  children: _createFields(busy, ref),
                ),
              )
            else ...[
              ..._invitationFields(busy),
              _RoomPassword(_password, enabled: !busy),
              if (switching)
                Button(
                  onPressed: busy ? null : () => _run(_logout),
                  child: Text(labels.roomSwitchInvite),
                )
              else
                FilledButton(
                  onPressed: busy || _code.text.trim().isEmpty
                      ? null
                      : () => _run(() => _enter(false)),
                  child: Text(labels.roomJoin),
                ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _createFields(bool busy, WidgetRef ref) {
    if (!beacon.supportsEmby) {
      return [InfoBar.warning(title: Text(labels.roomErrorUnsupportedRoom))];
    }
    final player = widget.player;
    final pick = _sharePick(ref);
    if (pick == null && (widget.download != null || player?.offline == true)) {
      return [InfoBar.warning(title: Text(labels.roomDownloadHidden))];
    }
    final server = widget.compact && widget.download == null && player == null
        ? ref.watch(currentServerProvider)
        : null;
    final choices = <BaseItem>[
      ?pick?.item,
      if (server != null)
        ...(ref.watch(resumeProvider).value ?? const <BaseItem>[])
            .where((item) => item.type != 'TvChannel')
            .take(3),
    ];
    final selected = choices.where((item) => item.id == _resumeId).firstOrNull;
    final selection = selected == null
        ? null
        : pick ??
              (
                item: selected,
                server: server!,
                selection: PlaybackSelection.none,
                download: null,
              );
    return [
      RadioGroup<String>(
        groupValue: selected?.id ?? '',
        onChanged: (value) {
          if (!busy) setState(() => _resumeId = value);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SealSpace.sm,
          children: [
            RadioButton(value: '', content: Text(labels.roomEmptyChoice)),
            if (choices.isNotEmpty && server != null)
              Text(
                labels.continueWatching,
                style: FluentTheme.of(context).typography.caption,
              ),
            for (final item in choices)
              RadioButton(
                value: item.id,
                content: Text(
                  item.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
      _RoomChoice(
        labels.roomEntryPolicy,
        _joinPolicy,
        _entryLabels(labels),
        busy
            ? null
            : (value) => setState(() {
                _joinPolicy = value;
                _password.clear();
              }),
      ),
      if (_joinPolicy == 'password')
        _RoomPassword(_password, required: true, enabled: !busy),
      _RoomChoice(labels.roomBufferPolicy, _buffer, {
        'independent': labels.roomSeparate,
        'wait_all': labels.roomWaitAll,
        'host_decides': labels.roomHostDecides,
      }, busy ? null : (value) => setState(() => _buffer = value)),
      FilledButton(
        key: const Key('createRoom'),
        onPressed: busy ? null : () => _run(() => _enter(true, selection)),
        child: Text(
          selection == null ? labels.roomCreateEmpty : labels.roomCreate,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: beacon,
    builder: (context, _) {
      final room = beacon.room;
      return ListenableBuilder(
        listenable: room ?? beacon,
        builder: (context, _) {
          final busy = _busy || beacon.busy;
          final issue =
              _error ??
              (beacon.notice == null
                  ? null
                  : beaconMessage(context, beacon.notice!));
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: SealSpace.md,
            children: [
              if (issue != null) InfoBar.warning(title: Text(issue)),
              if (busy)
                Wrap(
                  spacing: SealSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (MediaQuery.disableAnimationsOf(context))
                      const Icon(FluentIcons.clock, size: 16)
                    else
                      const SizedBox.square(
                        dimension: 18,
                        child: ProgressRing(),
                      ),
                    if (beacon.approvalNumber case final number?)
                      Text(labels.roomWaitApproval(number))
                    else if (beacon.signingIn)
                      Text(labels.roomAuthorizing)
                    else if (room == null)
                      Text(labels.roomConnecting),
                    if (beacon.busy)
                      Button(
                        onPressed: beacon.cancel,
                        child: Text(labels.cancel),
                      ),
                  ],
                ),
              if (room != null)
                ..._room(room, busy)
              else if (beacon.signedIn)
                ..._lobby(busy)
              else
                ..._login(busy),
            ],
          );
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.sm,
              children: [
                if (widget.compact)
                  Flexible(
                    child: SingleChildScrollView(
                      primary: false,
                      child: content,
                    ),
                  )
                else
                  content,
                if (GoRouter.maybeOf(widget.dialogContext ?? context) !=
                    null) ...[
                  const Divider(),
                  panelNavigationButton(
                    onPressed: busy ? null : _settings,
                    label: room != null || beacon.signedIn
                        ? labels.roomSyncSettings
                        : labels.roomChangeServer,
                  ),
                ],
              ],
            ),
          );
        },
      );
    },
  );
}
