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
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart' show describeError;
import '../../player/playback_logic.dart';
import '../../player/playback_session.dart';
import '../../core/widgets/windows_ime.dart';
import '../servers/server_dialog.dart';
import 'beacon.dart';

String beaconMessage(BuildContext context, String code) {
  final labels = AppLocalizations.of(context);
  return switch (code) {
    'invalid_address' => labels.roomErrorInvalidAddress,
    'web_only' => labels.roomErrorWebOnly,
    'native_id' => labels.roomErrorNativeId,
    'login_changed' => labels.roomErrorLoginChanged,
    'invalid_issuer' => labels.roomErrorInvalidIssuer,
    'port_busy' => labels.roomErrorPortBusy,
    'browser' || 'denied' || 'timeout' => labels.roomErrorTimeout,
    'invalid_access' => labels.roomErrorInvalidAccess,
    'leave_first' => labels.roomErrorLeaveFirst,
    'account_restricted' => labels.roomErrorAccountRestricted,
    'api_scope' => labels.roomErrorApiScope,
    'invalid_session' => labels.roomErrorInvalidSession,
    'invalid_code' => labels.roomErrorInvalidCode,
    'different_instance' => labels.roomErrorDifferentInstance,
    'invalid_password' => labels.roomErrorInvalidPassword,
    'invalid_invite' => labels.roomErrorInvalidInvite,
    'network' || 'unavailable' => labels.roomErrorUnavailable,
    'denied_join' => labels.roomErrorDeniedJoin,
    'retry_approval' => labels.roomErrorRetryApproval,
    'request_closed' => labels.roomErrorRequestClosed,
    'export' => labels.roomErrorExport,
    'locked' => labels.roomErrorLocked,
    'room_full' => labels.roomErrorRoomFull,
    'not_found' => labels.roomErrorNotFound,
    'forbidden' => labels.roomErrorForbidden,
    'owner_required' => labels.roomErrorOwnerRequired,
    'missing_server' => labels.roomErrorMissingServer,
    'wrong_server' => labels.roomErrorWrongServer,
    'bad_item' || 'no_media' => labels.roomErrorNoMedia,
    'unsupported_room' => labels.roomErrorUnsupportedRoom,
    'unsupported' => labels.roomErrorUnsupported,
    'storage' => labels.roomErrorStorage,
    'rate_limited' => labels.roomErrorRateLimited,
    'stale_media' || 'stale_source' => labels.roomErrorStaleSource,
    _ => labels.roomErrorFailed,
  };
}

String roomPlaybackMessage(BuildContext context, Object error) {
  if (error is EmbyApiException) {
    if (error.statusCode == 403 || error.statusCode == 404) {
      return beaconMessage(context, 'no_media');
    }
    if (error.statusCode == null ||
        error.statusCode == 401 ||
        error.badCertificate) {
      return describeError(AppLocalizations.of(context), error);
    }
  }
  return AppLocalizations.of(context).roomPlaybackFailed;
}

typedef BeaconPick = ({
  BaseItem item,
  Server server,
  PlaybackSelection selection,
});

Future<void> showBeacon(
  BuildContext context,
  WidgetRef ref,
  BaseItem item,
  PlaybackSelection selection,
  String? version,
) async {
  final server = ref.read(currentServerProvider);
  if (server == null) return;
  final pick = (
    item: item,
    server: server,
    selection: PlaybackSelection(
      sourceId: version,
      audioIndex: selection.audioIndex,
      subtitleIndex: selection.subtitleIndex,
    ),
  );
  await showDialog<void>(
    context: context,
    builder: (dialog) => ServerDialog(
      title: AppLocalizations.of(dialog).watchTogether,
      onClose: () => Navigator.pop(dialog),
      maxWidth: 560,
      content: BeaconPanel(pick: pick),
      actions: [
        Button(
          onPressed: () => Navigator.pop(dialog),
          child: Text(AppLocalizations.of(dialog).close),
        ),
      ],
    ),
  );
}

class VersionPicker extends StatelessWidget {
  const VersionPicker({
    super.key,
    required this.missing,
    required this.onSelected,
  });
  final VersionMissing missing;
  final ValueChanged<MediaSourceInfo>? onSelected;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        Text(AppLocalizations.of(context).roomVersionMissing),
        for (final (index, option) in missing.versions.indexed)
          Button(
            onPressed: onSelected == null ? null : () => onSelected!(option),
            child: Text(
              option.name?.isNotEmpty == true
                  ? option.name!
                  : AppLocalizations.of(context).versionNumber(index + 1),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    ),
  );
}

class BeaconPanel extends ConsumerStatefulWidget {
  const BeaconPanel({super.key, this.pick, this.player});
  final BeaconPick? pick;
  final PlaybackSession? player;
  @override
  ConsumerState<BeaconPanel> createState() => _BeaconPanelState();
}

class _BeaconPanelState extends ConsumerState<BeaconPanel> {
  late final beacon = ref.read(beaconProvider);
  final _instance = TextEditingController(), _client = TextEditingController();
  final _code = TextEditingController(), _password = TextEditingController();
  String _buffer = 'independent';
  String? _account, _error;
  String? _registrationUrl;
  Invitation? _invitation;
  bool _customClient = false;
  bool _busy = false;
  bool _exported = false;
  String? _copiedCode;
  String? _closing;
  (int, String, VersionMissing)? _missing;
  AppLocalizations get labels => AppLocalizations.of(context);

  @override
  void initState() {
    super.initState();
    _instance.text = beacon.origin;
    _client.text = beacon.customClientId;
    _customClient = _client.text.isNotEmpty;
  }

  @override
  void dispose() {
    if (_busy && beacon.busy && (beacon.waiting || beacon.room == null)) {
      beacon.cancel();
    }
    for (final controller in [_instance, _client, _code, _password]) {
      controller.dispose();
    }
    super.dispose();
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
      if (!mounted) return;
      if (e is BeaconError && e.code == 'cancelled') return;
      if (e is BeaconError && e.code == 'native_id') {
        _customClient = true;
        _registrationUrl = e.registrationUrl;
      }
      if (e is BeaconError && e.code == 'invalid_invite') _invitation = null;
      _error = e is EmbyApiException
          ? roomPlaybackMessage(context, e)
          : beaconMessage(context, e is BeaconError ? e.code : 'network');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(
    BeaconRoom room,
    Server server, {
    bool share = false,
    String? alternative,
  }) async {
    final revision = room.revision;
    _missing = null;
    final shareEpoch = share ? room.epoch : null;
    final lease = ref.container.listen(
      accountClientProvider(server.id),
      (_, _) {},
    );
    final client = lease.read();
    try {
      if (client == null || !client.credentials.isAuthenticated) {
        throw const BeaconError('wrong_server');
      }
      final serverId = await nativeServerId(client, server.nativeId);
      final pick = widget.pick;
      late final String id;
      late final PlaybackSelection selection;
      if (share) {
        if (pick == null ||
            !room.can('media.update') ||
            !room.publishing ||
            shareEpoch != room.epoch) {
          throw const BeaconError('forbidden');
        }
        id = pick.item.id;
        selection = pick.selection;
      } else {
        final media = room.media!;
        id = roomItem(media, serverId);
        final source = await matchEmby(
          client,
          serverId,
          media,
          alternative: alternative,
        );
        selection = PlaybackSelection(sourceId: source.id);
      }
      if (!mounted) return;
      if (beacon.room != room ||
          revision != room.revision ||
          !room.ready ||
          !identical(lease.read(), client)) {
        throw const BeaconError('stale_media');
      }
      final launch = (
        room: room,
        serverId: serverId,
        revision: revision,
        shareEpoch: shareEpoch,
      );
      final path = playPath(
        id,
        accountId: server.id,
        selection: selection,
        startTicks: share ? pick?.item.userData?.playbackPositionTicks ?? 0 : 0,
      );
      final router = GoRouter.of(context);
      if (pick != null) Navigator.of(context).pop();
      unawaited(router.push<void>(path, extra: launch));
    } on Object catch (e) {
      if (!mounted || beacon.room != room) return;
      if (revision != room.revision) throw const BeaconError('stale_media');
      if (room.ready && room.media != null && !share) {
        room.write('member.status', {'status': 'unmatched'}).ignore();
      }
      if (e is VersionMissing) {
        _missing = (revision, server.id, e);
      } else {
        rethrow;
      }
    } finally {
      lease.close();
    }
  }

  Future<void> _enter(bool create) async {
    final invitation = create
        ? null
        : _invitation ?? parseInvitation(_code.text, beacon.origin);
    _missing = null;
    _exported = false;
    await beacon.enter(
      invitation: invitation,
      password: _password.text,
      bufferPolicy: _buffer,
    );
    if (!mounted) return;
    _password.clear();
    _code.clear();
    _invitation = null;
    final active = beacon.room;
    if (active == null) return;
    if (create && widget.pick != null) {
      await _open(active, widget.pick!.server, share: true);
    }
    if (active.snapshot['mode'] != 'emby' && active.media != null) {
      await active.write('member.status', {'status': 'unmatched'});
    }
  }

  Future<bool> _confirmLogin(String instance, String issuer, String audience) =>
      _confirm(
        labels.roomConfirmSite,
        '${labels.roomSite}\n$instance\n\n'
        '${labels.roomSignInHere}\n$issuer\n\n'
        '${labels.roomGrantAccess}\n$audience',
        labels.roomContinueBrowser,
      );

  Future<bool> _confirm(String title, String text, String action) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => ServerDialog(
            title: title,
            onClose: () => Navigator.pop(dialog),
            content: SelectableText(text),
            actions: [
              Button(
                onPressed: () => Navigator.pop(dialog),
                child: Text(AppLocalizations.of(dialog).cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _resetClient() {
    _client.clear();
    _password.clear();
    _customClient = false;
    _registrationUrl = null;
    _error = null;
  }

  void _paste(String value) {
    _invitation = null;
    if (value.contains('://')) {
      _password.clear();
      try {
        final invite = parseInvitation(value, _instance.text);
        _invitation = invite;
        _code.text = invite.code;
        if (!beacon.signedIn && invite.origin != _instance.text) {
          _instance.text = invite.origin;
          _resetClient();
        }
      } on BeaconError catch (e) {
        if (value.contains('#')) _code.clear();
        setState(() => _error = beaconMessage(context, e.code));
        return;
      }
    }
    setState(() => _error = null);
  }

  Future<void> _logout() async {
    final invite = _invitation;
    final switching =
        beacon.signedIn && invite != null && invite.origin != beacon.origin;
    if (switching &&
        !await _confirm(
          labels.roomSwitchSite,
          labels.roomSwitchSitePrompt(
            beacon.origin,
            invite.origin,
            invite.code,
          ),
          labels.roomSwitchConfirm,
        )) {
      return;
    }
    await beacon.logout();
    if (!mounted) return;
    _password.clear();
    if (switching) {
      _instance.text = invite.origin;
      _resetClient();
    }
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
          final invite = _invitation;
          final switching =
              beacon.signedIn &&
              invite != null &&
              invite.origin != beacon.origin;
          final issue =
              _error ??
              (beacon.notice == null
                  ? null
                  : beaconMessage(context, beacon.notice!));
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.md,
              children: [
                if (issue != null)
                  InfoBar(
                    title: Text(issue),
                    severity: InfoBarSeverity.warning,
                  ),
                if (room == null) ...[
                  if (!beacon.signedIn) ...[
                    InfoLabel(
                      label: labels.roomSiteAddress,
                      child: TextBox(
                        enabled: !busy,
                        controller: _instance,
                        onChanged: (_) => setState(() {
                          if (_invitation != null ||
                              _code.text.contains('://')) {
                            _code.clear();
                          }
                          _invitation = null;
                          _resetClient();
                        }),
                      ),
                    ),
                    Checkbox(
                      checked: _customClient,
                      onChanged: busy
                          ? null
                          : (value) => setState(() {
                              _customClient = value == true;
                              _error = null;
                            }),
                      content: Text(labels.roomManualSignIn),
                    ),
                    if (_customClient) ...[
                      InfoLabel(
                        label: labels.roomAppId,
                        child: TextBox(
                          enabled: !busy,
                          controller: _client,
                          onChanged: (_) => setState(() => _error = null),
                        ),
                      ),
                      SelectableText(
                        '${labels.roomCallback}  http://127.0.0.1:$beaconPort/callback',
                        style: FluentTheme.of(context).typography.caption,
                      ),
                      if (_registrationUrl case final url?)
                        SelectableText('${labels.roomRegistration}  $url'),
                    ],
                    FilledButton(
                      onPressed:
                          busy || (_customClient && _client.text.trim().isEmpty)
                          ? null
                          : () => _run(
                              () => beacon.login(
                                _instance.text,
                                _customClient ? _client.text : '',
                                confirm: _confirmLogin,
                                labels: labels,
                              ),
                            ),
                      child: Text(labels.roomBrowserLogin),
                    ),
                  ] else ...[
                    Text(
                      beacon.origin,
                      style: FluentTheme.of(context).typography.bodyStrong,
                    ),
                    if (widget.pick case final pick?) ...[
                      Text(
                        pick.item.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(labels.roomBufferPolicy),
                      GlassCombo<String>(
                        value: _buffer,
                        isExpanded: true,
                        items: [
                          ComboBoxItem(
                            value: 'independent',
                            child: Text(labels.roomSeparate),
                          ),
                          ComboBoxItem(
                            value: 'wait_all',
                            child: Text(labels.roomWaitAll),
                          ),
                          ComboBoxItem(
                            value: 'host_decides',
                            child: Text(labels.roomHostDecides),
                          ),
                        ],
                        onChanged: busy
                            ? null
                            : (value) => setState(() => _buffer = value!),
                      ),
                    ],
                    InfoLabel(
                      label: labels.roomPassword,
                      child: PasswordImeScope(
                        child: PasswordBox(
                          enabled: !busy,
                          controller: _password,
                          revealMode: PasswordRevealMode.peekAlways,
                        ),
                      ),
                    ),
                    if (widget.pick != null && beacon.supportsEmby)
                      FilledButton(
                        onPressed: busy ? null : () => _run(() => _enter(true)),
                        child: Text(labels.roomCreate),
                      ),
                  ],
                  if (!beacon.signedIn) Text(labels.roomSignInToJoin),
                  InfoLabel(
                    label: labels.roomInvitationHint,
                    child: TextBox(
                      enabled: !busy,
                      controller: _code,
                      onChanged: _paste,
                    ),
                  ),
                  if (invite != null)
                    Text(
                      '${invite.invite == null ? labels.roomInvite : labels.roomSingleInvite} · ${invite.origin}',
                    ),
                  if (beacon.signedIn && !switching)
                    Button(
                      onPressed: busy || _code.text.trim().isEmpty
                          ? null
                          : () => _run(() => _enter(false)),
                      child: Text(labels.roomJoin),
                    ),
                  if (beacon.configured)
                    HyperlinkButton(
                      onPressed: busy ? null : () => _run(_logout),
                      child: Text(
                        switching
                            ? labels.roomSwitchInvite
                            : labels.traktSignOut,
                      ),
                    ),
                ] else
                  ..._room(room, busy),
                if (busy)
                  Wrap(
                    spacing: SealSpace.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const SizedBox.square(
                        dimension: 18,
                        child: ProgressRing(),
                      ),
                      if (beacon.approvalNumber case final number?)
                        Text(labels.roomWaitApproval(number)),
                      if (beacon.busy)
                        Button(
                          onPressed: beacon.cancel,
                          child: Text(labels.cancel),
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      );
    },
  );

  Future<void> _export(BeaconRoom room) async {
    _exported = false;
    final json = const JsonEncoder.withIndent('  ').convert(room.diagnostics);
    if (!await _confirm(labels.roomExportTitle, json, labels.roomSaveFile) ||
        !mounted) {
      return;
    }
    try {
      final target = await getSaveLocation(
        suggestedName: 'sealbeacon-diagnostics.json',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (target == null) return;
      await File(target.path).writeAsString(json, flush: true);
      _exported = true;
    } on Object {
      throw const BeaconError('export');
    }
  }

  Widget _diagnostics(BeaconRoom room, bool busy) {
    final data = room.diagnostics;
    String ms(String key) =>
        data[key] == null ? labels.roomPending : '${data[key]} ms';
    return Expander(
      header: Text(labels.roomDiagnostics),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.sm,
        children: [
          Text(
            labels.roomConnection(switch (data['transport']) {
              'WebSocket' => labels.roomMainConnection,
              'HTTP' || 'HTTP short' => labels.roomBackupConnection,
              'reconnecting' => labels.roomReconnecting,
              _ => labels.roomLoading,
            }),
          ),
          if ((room.caps['transports'] as List).contains('websocket'))
            Checkbox(
              checked: room.httpOnly,
              content: Flexible(child: Text(labels.roomHttpOnly)),
              onChanged: busy
                  ? null
                  : (v) => room.reconnect(onlyHttp: v == true),
            ),
          Text(labels.roomReconnects(data['reconnects'], data['downgrades'])),
          Text(labels.roomRetries(data['upgradeFailures'], data['retries'])),
          Text(labels.roomTiming(data['clockSamples'], ms('clockRttMs'))),
          Text(labels.roomDelay(ms('lastDelayMs'))),
          Text(labels.roomEvents(data['applied'], data['corrections'])),
          Button(
            onPressed: busy ? null : () => _run(() => _export(room)),
            child: Text(labels.roomExport),
          ),
          if (_exported) Text(labels.roomSaved),
        ],
      ),
    );
  }

  Future<void> _copyCode(String code) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (mounted) setState(() => _copiedCode = code);
    } on Object {
      if (mounted) setState(() => _error = labels.roomCopyFailed);
    }
  }

  List<Widget> _room(BeaconRoom room, bool busy) {
    final player = widget.player;
    final leader = room.publishing;
    final emby = room.snapshot['mode'] == 'emby';
    final owner = room.can('room.close');
    final closing = _closing == room.id;
    final disabled = busy || !room.ready;
    final error = player?.roomProblem ?? room.error;
    final buffering = room.devices
        .where(
          (d) =>
              d['client'] == 'player' &&
              d['online'] == true &&
              d['status'] == 'buffering',
        )
        .length;
    final mayLeave =
        !owner ||
        room.devices.any(
          (d) =>
              d['memberId'] == room.snapshot['memberId'] &&
              d['sessionId'] != room.id,
        );
    return [
      Row(
        children: [
          Expanded(
            child: SelectableText(
              room.code,
              style: FluentTheme.of(context).typography.subtitle,
            ),
          ),
          if (_copiedCode == room.code)
            Semantics(liveRegion: true, child: Text(labels.copied)),
          Tooltip(
            message: labels.roomCopy,
            child: IconButton(
              icon: const Icon(FluentIcons.copy),
              onPressed: () => _copyCode(room.code),
            ),
          ),
        ],
      ),
      if (!room.ready) ...[
        Text(labels.roomReconnect),
        Button(
          onPressed: busy ? null : () => room.reconnect(),
          child: Text(labels.roomRetryNow),
        ),
      ] else if (room.source == null)
        Text(owner ? labels.roomChooseLead : labels.roomWaitLead)
      else if (!room.sourceOnline)
        Text(labels.roomLeadOffline)
      else if (leader)
        Text(labels.roomLeading)
      else if (room.snapshot['awaitingPlayback'] == true)
        Text(labels.roomWaitSync)
      else if (player != null)
        Text(labels.roomFollowing),
      if (room.ready && room.upgradeFailed) Text(labels.roomFallback),
      if (error != null && (room.ready || error == 'rate_limited'))
        InfoBar.error(title: Text(beaconMessage(context, error))),
      if (room.expires - room.now < 300000)
        Button(
          onPressed: busy
              ? null
              : () => _run(
                  () => beacon.login(
                    beacon.origin,
                    beacon.customClientId,
                    labels: labels,
                  ),
                ),
          child: Text(labels.roomRenew),
        ),
      if (!emby && room.ready)
        InfoBar.warning(
          title: Text(beaconMessage(context, 'unsupported_room')),
        ),
      if (emby && player == null) ...[
        if (room.media == null &&
            room.ready &&
            room.sourceOnline &&
            widget.pick == null)
          Text(
            leader && room.can('media.update')
                ? labels.roomShareHint
                : labels.roomWaitVideo,
          ),
        if (room.media != null)
          Consumer(
            builder: (_, ref, _) =>
                _matching(room, disabled, ref.watch(visibleServersProvider)),
          ),
        if (widget.pick case final pick?
            when leader && room.can('media.update'))
          FilledButton(
            onPressed: disabled
                ? null
                : () => _run(() => _open(room, pick.server, share: true)),
            child: Text(
              labels.roomSharePlay(pick.item.displayTitle),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      if (room.request case final Json action
          when player != null && leader) ...[
        FilledButton(
          onPressed: !disabled && player.canAcceptRequest
              ? player.acceptRequest
              : null,
          child: Text(
            action['positionMs'] != null
                ? labels.roomAcceptSeek(
                    formatPosition(action['positionMs'] / 1000),
                  )
                : action['paused'] == true
                ? labels.roomAcceptPause
                : labels.roomAcceptPlay,
          ),
        ),
        Button(onPressed: room.dismissRequest, child: Text(labels.roomIgnore)),
      ],
      if (buffering > 0)
        Text(switch (room.policy) {
          'wait_all' => labels.roomWaitBuffer(buffering),
          'host_decides' => labels.roomHostBuffer(buffering),
          _ => labels.roomContinueBuffer(buffering),
        }),
      if (player?.waitingForGroup == true)
        Button(
          onPressed: disabled ? null : player!.togglePause,
          child: Text(labels.roomHold),
        ),
      for (final device in room.devices) _device(room, device, disabled),
      _diagnostics(room, busy),
      if (mayLeave)
        Button(
          onPressed: busy ? null : () => _run(() => beacon.leave()),
          child: Text(labels.roomLeave),
        ),
      if (owner)
        Button(
          onPressed: busy
              ? null
              : () => closing
                    ? _run(() => beacon.leave(close: true))
                    : setState(() => _closing = room.id),
          child: Text(closing ? labels.roomCloseConfirm : labels.roomClose),
        ),
      if (owner && closing)
        Button(
          onPressed: () => setState(() => _closing = null),
          child: Text(AppLocalizations.of(context).cancel),
        ),
    ];
  }

  Widget _matching(BeaconRoom room, bool disabled, List<Server> servers) {
    final media = room.media!;
    final accounts = servers
        .where((s) => s.nativeId == null || s.nativeId == media['serverId'])
        .toList();
    if (accounts.isEmpty) {
      return InfoBar.warning(title: Text(labels.roomMissingAccount));
    }
    final selected =
        accounts.where((s) => s.id == _account).firstOrNull ??
        accounts.where((s) => s.nativeId == media['serverId']).firstOrNull ??
        accounts.first;
    final route = selected.currentRoute.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        Text(
          media['title'] ?? labels.roomChooseAccount,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(labels.roomAccount),
        GlassCombo<String>(
          value: selected.id,
          isExpanded: true,
          items: [
            for (final s in accounts)
              ComboBoxItem(
                value: s.id,
                child: Text(
                  '${s.displayName} · ${s.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: disabled
              ? null
              : (v) => setState(() {
                  _account = v;
                  _missing = null;
                  _error = null;
                }),
        ),
        if (selected.routes.length > 1)
          Text(
            '${labels.roomRoute} · ${route.isEmpty ? selected.route + 1 : route}',
          ),
        if (_missing case (
          final revision,
          final account,
          final missing,
        ) when revision == room.revision && account == selected.id)
          VersionPicker(
            missing: missing,
            onSelected: disabled
                ? null
                : (v) => _run(() => _open(room, selected, alternative: v.id)),
          )
        else
          FilledButton(
            onPressed: disabled
                ? null
                : () => _run(() => _open(room, selected)),
            child: Text(labels.roomMatch),
          ),
      ],
    );
  }

  Widget _device(BeaconRoom room, Json device, bool disabled) {
    final id = device['sessionId'] as String;
    final source = id == room.source;
    final manager = device['client'] == 'manager';
    final online = device['online'] == true;
    final since = device['bufferingSinceMs'] as int? ?? room.now;
    final who = id == room.id
        ? labels.roomThisDevice
        : manager
        ? labels.roomWeb
        : labels.roomPlayer;
    final number = id.substring(0, id.length.clamp(0, 4));
    final status = !online
        ? labels.roomOffline
        : switch (device['status']) {
            'loading' => labels.roomLoading,
            'ready' => labels.roomReady,
            'unmatched' => labels.roomNoVideo,
            'buffering' => labels.roomBufferSeconds(
              max(0, room.now - since) ~/ 1000,
            ),
            _ => labels.roomOnline,
          };
    return Row(
      children: [
        Expanded(
          child: Text(
            ['$who #$number', if (source) labels.roomLead, status].join(' · '),
          ),
        ),
        if (!source && online && !manager && room.can('source.assign'))
          HyperlinkButton(
            onPressed: disabled ? null : () => _run(() => room.assign(id)),
            child: Text(labels.roomMakeLead),
          ),
      ],
    );
  }
}
