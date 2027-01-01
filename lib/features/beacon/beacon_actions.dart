part of 'beacon_panel.dart';

Future<bool> _confirm(
  BuildContext context,
  String title,
  String text,
  String action, {
  required bool overVideo,
}) async {
  if (!context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => ServerDialog(
          overVideo: overVideo,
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
    'password_required' => labels.roomPasswordRequired,
    'password_too_long' => labels.roomPasswordTooLong,
    'stale_revision' => labels.roomSettingsChanged,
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
    'offline_identity' => labels.roomDownloadIdentity,
    'offline_missing' => labels.roomDownloadMissing,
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
  OfflineRecord? download,
});

Future<void> _signIn(
  BuildContext context,
  Beacon beacon,
  String site, {
  bool overVideo = false,
}) {
  final labels = AppLocalizations.of(context);
  final service = beacon.service;
  // A link to another site must use that site's own advertised application.
  final appId = site == service.origin ? service.appId : '';
  return beacon.login(
    site,
    appId,
    labels: labels,
    confirm: site == service.origin && !beacon.configured
        ? null
        : (instance, issuer, audience) => _confirm(
            context,
            labels.roomConfirmSite,
            '${labels.roomSite}\n$instance\n\n${labels.roomSignInHere}\n$issuer\n\n${labels.roomGrantAccess}\n$audience',
            labels.roomContinueBrowser,
            overVideo: overVideo,
          ),
  );
}

class VersionPicker extends StatelessWidget {
  const VersionPicker({
    super.key,
    required this.missing,
    required this.onSelected,
    this.onOnline,
  });
  final VersionMissing missing;
  final ValueChanged<MediaSourceInfo>? onSelected;
  final VoidCallback? onOnline;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        Text(
          missing.downloads.isEmpty
              ? AppLocalizations.of(context).roomVersionMissing
              : AppLocalizations.of(context).roomDownloadDiffers,
        ),
        for (final (index, option) in missing.versions.indexed)
          Button(
            onPressed: onSelected == null ? null : () => onSelected!(option),
            child: Text(
              [
                if (missing.downloads.isNotEmpty)
                  AppLocalizations.of(context).offlineDone,
                sourceTitle(context, option, index),
                if ((option.runTimeTicks ?? 0) > 0)
                  formatPosition(option.runTimeTicks! / 10000000),
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (onOnline != null)
          Button(
            onPressed: onSelected == null ? null : onOnline,
            child: Text(AppLocalizations.of(context).roomOnlinePlay),
          ),
      ],
    ),
  );
}

extension _BeaconActions on _BeaconPanelState {
  Future<void> _open(
    BeaconRoom room,
    Server server, {
    BeaconPick? sharePick,
    String? alternative,
    OfflineRecord? download,
    bool online = false,
  }) async {
    final revision = room.revision;
    _missing = null;
    final share = sharePick != null;
    final shareEpoch = share ? room.epoch : null;
    ProviderSubscription<EmbyClient?>? lease;
    try {
      final pick = sharePick;
      if (share && (!room.can('media.update') || !room.publishing)) {
        throw const BeaconError('forbidden');
      }
      final media = share ? null : room.media;
      if (!share && media == null) throw const BeaconError('stale_media');
      final selected = download ?? pick?.download;
      OfflineRecord? copy;
      if (selected != null ||
          (!share &&
              !online &&
              alternative == null &&
              ref
                  .read(roomDownloadsProvider)
                  .any(
                    (r) =>
                        r.serverId == server.id &&
                        r.item.id == media?['itemId'],
                  ))) {
        copy = await ref
            .read(offlineProvider.notifier)
            .roomDownload(server.id, media: media, selected: selected);
        if (!mounted) return;
        if (beacon.room != room || revision != room.revision || !room.ready) {
          throw const BeaconError('stale_media');
        }
      }
      late final String serverId;
      late final String id;
      late final PlaybackSelection selection;
      if (copy != null) {
        serverId = copy.nativeId!;
        id = copy.item.id;
        selection = PlaybackSelection(sourceId: copy.source.id);
      } else {
        lease = ref.container.listen(
          accountClientProvider(server.id),
          (_, _) {},
        );
        final client = lease.read();
        if (client == null || !client.credentials.isAuthenticated) {
          throw const BeaconError('wrong_server');
        }
        serverId = await nativeServerId(client, server.nativeId);
        if (!mounted) return;
        if (pick != null) {
          id = pick.item.id;
          selection = pick.selection;
        } else {
          id = roomItem(media!, serverId);
          final source = await matchEmby(
            client,
            serverId,
            media,
            alternative: alternative,
          );
          selection = PlaybackSelection(sourceId: source.id);
        }
        if (!mounted) return;
        if (!identical(lease.read(), client)) {
          throw const BeaconError('stale_media');
        }
      }
      if (beacon.room != room ||
          revision != room.revision ||
          !room.ready ||
          share &&
              (!room.can('media.update') ||
                  !room.publishing ||
                  shareEpoch != room.epoch)) {
        throw const BeaconError('stale_media');
      }
      final launch = (
        room: room,
        serverId: serverId,
        revision: revision,
        shareEpoch: shareEpoch,
      );
      final player = widget.player;
      if (player != null) {
        if (player.room != null || player.accountId != server.id) {
          throw const BeaconError('wrong_server');
        }
        if (share) {
          player.shareCurrent(launch, id, download: copy);
        } else {
          unawaited(player.openRoom(launch, id, selection, 0, download: copy));
        }
        return;
      }
      final path = copy != null
          ? offlinePlayPath(copy.id)
          : playPath(
              id,
              accountId: server.id,
              selection: selection,
              startTicks: pick?.item.userData?.playbackPositionTicks ?? 0,
            );
      final router = GoRouter.of(context);
      void navigate() => unawaited(router.push<void>(path, extra: launch));
      if (widget.onNavigate case final leave?) {
        leave(navigate);
      } else {
        navigate();
      }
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
      lease?.close();
    }
  }

  Future<void> _enter(bool create, [BeaconPick? pick]) async {
    if (create && _joinPolicy == 'password' && _password.text.isEmpty) {
      throw const BeaconError('password_required');
    }
    final invitation = create
        ? null
        : _invitation ?? parseInvitation(_code.text, beacon.origin);
    _missing = null;
    _exported = false;
    await beacon.enter(
      invitation: invitation,
      password: _password.text,
      bufferPolicy: _buffer,
      joinPolicy: _joinPolicy,
    );
    if (!mounted) return;
    _password.clear();
    _code.clear();
    _invitation = null;
    final active = beacon.room;
    if (active == null) return;
    if (create && pick != null) {
      await _open(active, pick.server, sharePick: pick);
    }
    if (active.snapshot['mode'] != 'emby' && active.media != null) {
      await active.write('member.status', {'status': 'unmatched'});
    }
  }

  Future<bool> _ask(String title, String text, String action) =>
      _confirm(context, title, text, action, overVideo: widget.player != null);

  void _paste(String value) {
    _invitation = null;
    if (value.contains('://')) {
      _password.clear();
      try {
        final invite = parseInvitation(value, beacon.service.origin);
        _invitation = invite;
        _code.text = invite.code;
      } on BeaconError catch (e) {
        if (value.contains('#')) _code.clear();
        _update(() => _error = beaconMessage(context, e.code));
        return;
      }
    }
    _update(() => _error = null);
  }

  Future<void> _logout() async {
    final invite = _invitation;
    final switching =
        beacon.signedIn && invite != null && invite.origin != beacon.origin;
    if (switching &&
        !await _ask(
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
  }
}
