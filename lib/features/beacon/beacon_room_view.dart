part of 'beacon_panel.dart';

extension _RoomView on _BeaconPanelState {
  Future<void> _export(BeaconRoom room) async {
    _exported = false;
    final json = const JsonEncoder.withIndent('  ').convert(room.diagnostics);
    if (!await _ask(labels.roomExportTitle, json, labels.roomSaveFile) ||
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
    String ms(String key) => data[key] == null
        ? labels.roomPending
        : labels.netDelayMs(data[key].toString());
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

  List<Widget> _management(BeaconRoom room, bool disabled) {
    final choices = _entryLabels(labels);
    final change = _newPolicy;
    return [
      if (room.adminLocked)
        InfoBar.warning(title: Text(labels.roomAdminLocked)),
      if (room.can('room.settings')) ...[
        Row(
          children: [
            Expanded(
              child: Text(
                room.locked ? labels.roomLocked : labels.roomUnlocked,
              ),
            ),
            SettingsSwitch(
              semanticLabel: room.locked
                  ? labels.roomLocked
                  : labels.roomUnlocked,
              checked: room.locked,
              onChanged: disabled || room.adminLocked
                  ? null
                  : (locked) => _run(() => room.updateSettings(locked: locked)),
            ),
          ],
        ),
        _RoomChoice(
          labels.roomEntryPolicy,
          change ?? room.joinPolicy,
          choices,
          disabled
              ? null
              : (value) => _update(() {
                  _newPolicy = value == room.joinPolicy ? null : value;
                  _password.clear();
                }),
        ),
        if (change != null) ...[
          Text(labels.roomEntryWarning(choices[change]!)),
          if (change == 'password')
            _RoomPassword(_password, enabled: !disabled, required: true),
          Wrap(
            spacing: SealSpace.sm,
            children: [
              FilledButton(
                onPressed: disabled
                    ? null
                    : () => _run(() async {
                        if (change == 'password' && _password.text.isEmpty) {
                          throw const BeaconError('password_required');
                        }
                        await room.updateSettings(
                          joinPolicy: change,
                          password: change == 'password'
                              ? _password.text
                              : null,
                        );
                        if (!mounted) return;
                        _password.clear();
                        _newPolicy = null;
                      }),
                child: Text(labels.roomEntrySave),
              ),
              Button(
                onPressed: disabled
                    ? null
                    : () => _update(() {
                        _newPolicy = null;
                        _password.clear();
                      }),
                child: Text(labels.cancel),
              ),
            ],
          ),
        ],
      ] else if (room.locked)
        Text(labels.roomLocked),
      if (room.joinPolicy == 'approval' &&
          room.can('join.approve') &&
          room.ready)
        _JoinRequests(key: ObjectKey(room), room: room, disabled: disabled),
      if (room.joinPolicy == 'invite' && room.can('member.invite')) ...[
        Text(
          labels.roomInviteExpiry,
          style: const TextStyle(color: SealColors.textSecondary),
        ),
        _CopyAction(
          key: ValueKey(('invite', room.id)),
          label: labels.roomCreateInvite,
          withLabel: true,
          value: disabled || room.locked || room.adminLocked
              ? null
              : room.createInvite,
        ),
      ],
    ];
  }

  List<Widget> _room(BeaconRoom room, bool busy) {
    final player = widget.player?.room == room ? widget.player : null;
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
      Container(
        padding: const EdgeInsets.all(SealSpace.sm),
        decoration: BoxDecoration(
          color: SealColors.glassHover,
          borderRadius: BorderRadius.circular(SealRadius.lg),
        ),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  room.code,
                  style: FluentTheme.of(context).typography.subtitle?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            _CopyAction(
              key: ValueKey(room.id),
              label: labels.roomCopy,
              value: () => room.code,
            ),
          ],
        ),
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
      if (!beacon.canRefresh && room.expires - room.now < 300000)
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
        if (widget.player != null) Text(labels.roomNotSynced),
        if (room.media == null &&
            room.ready &&
            room.sourceOnline &&
            widget.player == null &&
            widget.download == null)
          Text(
            leader && room.can('media.update')
                ? labels.roomShareHint
                : labels.roomWaitVideo,
          ),
        if (room.media != null)
          Consumer(
            builder: (_, ref, _) => _matching(
              room,
              disabled,
              ref.watch(roomDownloadsProvider),
              widget.player == null
                  ? ref.watch(visibleServersProvider)
                  : [
                      if (widget.player!.accountId case final id?)
                        ?ref.watch(savedAccountProvider(id)),
                    ],
            ),
          ),
        if (_sharePick(ref) case final pick?
            when leader && room.can('media.update'))
          FilledButton(
            onPressed: disabled
                ? null
                : () => _run(() => _open(room, pick.server, sharePick: pick)),
            child: Text(
              labels.roomSharePlay(pick.item.displayTitle),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          )
        else if (widget.download != null ||
            leader && room.can('media.update') &&
            widget.player?.offline == true && !widget.player!.loading)
          Text(
            leader && room.can('media.update')
                ? labels.roomDownloadHidden
                : labels.roomErrorForbidden,
          ),
      ],
      if (player != null && player.canAlign)
        Button(
          onPressed: disabled ? null : player.alignProgress,
          child: Text(labels.roomAlign),
        ),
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
      ..._management(room, disabled),
      Text(
        labels.roomDeviceCount(
          room.devices.where((d) => d['online'] == true).length,
          room.devices.length,
        ),
        style: FluentTheme.of(context).typography.bodyStrong,
      ),
      for (final device in room.devices) _device(room, device, disabled),
      _diagnostics(room, busy),
      if (mayLeave)
        Button(
          onPressed: busy ? null : () => _run(_leave),
          child: Text(labels.roomLeave),
        ),
      if (owner)
        Button(
          onPressed: busy
              ? null
              : () => closing
                    ? _run(() => _leave(close: true))
                    : _update(() => _closing = room.id),
          child: Text(
            closing ? labels.roomCloseConfirm : labels.roomClose,
            style: const TextStyle(color: SealColors.star),
          ),
        ),
      if (owner && closing)
        Button(
          onPressed: () => _update(() => _closing = null),
          child: Text(AppLocalizations.of(context).cancel),
        ),
    ];
  }

  BeaconPick? _sharePick(WidgetRef ref) {
    final player = widget.player;
    final downloadId = player?.downloadId ?? widget.download?.id;
    if (player != null &&
        (player.loading || player.live || player.error != null)) {
      return null;
    }
    if (downloadId != null) {
      final copy = ref
          .watch(roomDownloadsProvider)
          .where((r) => r.id == downloadId)
          .firstOrNull;
      if (copy == null) return null;
      final account = ref.watch(savedAccountProvider(copy.serverId));
      if (account == null) return null;
      return (
        item: copy.item,
        server: account,
        selection: PlaybackSelection(sourceId: copy.source.id),
        download: copy,
      );
    }
    if (player == null) return null;
    final server = player.accountId == null
        ? null
        : ref.watch(savedAccountProvider(player.accountId!));
    final item = player.item;
    if (server == null || server.id != player.accountId || item == null) {
      return null;
    }
    return (
      item: item,
      server: server,
      selection: player.currentSelection,
      download: null,
    );
  }

  Widget _matching(
    BeaconRoom room,
    bool disabled,
    List<OfflineRecord> downloads,
    List<Server> servers,
  ) {
    final media = room.media!;
    final accounts = servers
        .where((s) => s.nativeId == null || s.nativeId == media['serverId'])
        .toList();
    if (accounts.isEmpty) {
      return InfoBar.warning(title: Text(labels.roomMissingAccount));
    }
    final local = downloads.where((r) => r.sameRoomItem(media)).toList();
    final exactAccounts = {
      for (final r in local)
        if (r.sameRoomVersion(media)) r.serverId,
    };
    final selected =
        accounts.where((s) => s.id == _account).firstOrNull ??
        accounts.where((s) => exactAccounts.contains(s.id)).firstOrNull ??
        accounts
            .where((s) => local.any((r) => r.serverId == s.id))
            .firstOrNull ??
        accounts.where((s) => s.nativeId == media['serverId']).firstOrNull ??
        accounts.first;
    final copies = local.where((r) => r.serverId == selected.id).toList();
    final exact = copies.where((r) => r.sameRoomVersion(media)).firstOrNull;
    final alternate = copies.where((r) => r != exact).toList();
    final route = selected.currentRoute.name;
    final options = [
      if (alternate.isNotEmpty)
        VersionPicker(
          missing: VersionMissing(media['mediaSourceId'] as String? ?? '', [
            for (final r in alternate) r.source,
          ], downloads: alternate),
          onSelected: disabled
              ? null
              : (v) => _run(
                  () => _open(
                    room,
                    selected,
                    download: alternate.firstWhere((r) => r.source.id == v.id),
                  ),
                ),
        ),
      Button(
        onPressed: disabled
            ? null
            : () => _run(() => _open(room, selected, online: true)),
        child: Text(labels.roomOnlinePlay),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        if (copies.isEmpty)
          Text(
            media['title'] ?? labels.roomChooseAccount,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          )
        else
          _downloadCard(exact ?? copies.first, selected: exact != null),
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
              : (v) => _update(() {
                  _account = v;
                  _missing = null;
                  _error = null;
                }),
        ),
        if (selected.routes.length > 1)
          Text(
            '${labels.roomRoute} · ${route.isEmpty ? selected.route + 1 : route}',
          ),
        if (exact != null) ...[
          FilledButton(
            onPressed: disabled
                ? null
                : () => _run(() => _open(room, selected, download: exact)),
            child: Text(labels.roomSyncPlay),
          ),
          Expander(
            key: ValueKey((room.revision, selected.id)),
            header: Text(labels.roomOtherVersions),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: SealSpace.sm,
              children: options,
            ),
          ),
        ] else if (copies.isNotEmpty)
          ...options,
        if (_missing case (final revision, final account, final missing)
            when revision == room.revision && account == selected.id)
          VersionPicker(
            missing: missing,
            onSelected: disabled
                ? null
                : (v) => _run(() => _open(room, selected, alternative: v.id)),
          )
        else if (copies.isEmpty)
          FilledButton(
            onPressed: disabled
                ? null
                : () => _run(() => _open(room, selected)),
            child: Text(labels.roomMatch),
          ),
      ],
    );
  }

  Widget _downloadCard(OfflineRecord copy, {required bool selected}) =>
      Container(
        padding: const EdgeInsets.all(SealSpace.md),
        decoration: BoxDecoration(
          color: SealColors.glassHover,
          borderRadius: BorderRadius.circular(SealRadius.lg),
          border: Border.all(color: SealColors.glassBorder),
        ),
        child: Row(
          spacing: SealSpace.md,
          children: [
            OfflinePoster(copy, small: true),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: SealSpace.xs,
                children: [
                  Text(
                    offlineTitle(copy),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FluentTheme.of(context).typography.bodyStrong,
                  ),
                  Text(
                    [
                      labels.offlineDone,
                      sourceTitle(context, copy.source, 0),
                      if (copy.runTimeTicks > 0)
                        formatPosition(copy.runTimeTicks / 10000000),
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FluentTheme.of(context).typography.caption,
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                FluentIcons.status_circle_checkmark,
                color: SealColors.success,
              ),
          ],
        ),
      );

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
    final name = Text(
      ['$who #$number', if (source) labels.roomLead, status].join(' · '),
    );
    final actions = <Widget>[
      if (device['memberId'] case final String member
          when room.canRemove(member))
        Tooltip(
          message: labels.roomRemoveMember,
          child: IconButton(
            icon: const Icon(FluentIcons.remove, size: 14),
            onPressed: disabled
                ? null
                : () async {
                    final ok = await _ask(
                      labels.roomRemoveMember,
                      labels.roomRemovePrompt('$who #$number'),
                      labels.roomRemoveMember,
                    );
                    if (ok && mounted && beacon.room == room) {
                      await _run(() => room.removeMember(member));
                    }
                  },
          ),
        ),
      if (!source && online && !manager && room.can('source.assign'))
        HyperlinkButton(
          onPressed: disabled ? null : () => _run(() => room.assign(id)),
          child: Text(labels.roomMakeLead),
        ),
    ];
    final identity = Row(
      spacing: SealSpace.sm,
      children: [
        Icon(
          FluentIcons.circle_fill,
          size: 7,
          color: online ? SealColors.success : SealColors.textFaint,
        ),
        Expanded(child: name),
      ],
    );
    if (actions.isEmpty) return identity;
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < MediaQuery.textScalerOf(context).scale(320)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              identity,
              Wrap(children: actions),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: identity),
            ...actions,
          ],
        );
      },
    );
  }
}
