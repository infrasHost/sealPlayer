part of 'beacon_panel.dart';

class _CopyAction extends StatefulWidget {
  const _CopyAction({
    super.key,
    required this.label,
    required this.value,
    this.withLabel = false,
  });
  final String label;
  final FutureOr<String> Function()? value;
  final bool withLabel;

  @override
  State<_CopyAction> createState() => _CopyActionState();
}

class _CopyActionState extends State<_CopyAction> {
  Timer? _reset;
  bool _working = false, _copied = false;
  String? _error;

  Future<void> _copy() async {
    if (_working || widget.value == null) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final text = await widget.value!();
      if (!mounted || widget.value == null) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      setState(() => _copied = true);
      _reset?.cancel();
      _reset = Timer(
        const Duration(milliseconds: 1500),
        () => setState(() => _copied = false),
      );
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = error is BeaconError
              ? beaconMessage(context, error.code)
              : AppLocalizations.of(context).roomCopyRetry,
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final action = _working || widget.value == null ? null : _copy;
    final icon = AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.fast,
      child: Icon(
        _copied ? FluentIcons.check_mark : FluentIcons.copy,
        key: ValueKey(_copied),
        size: 14,
        color: _copied ? SealColors.success : null,
      ),
    );
    final result = Semantics(
      liveRegion: true,
      child: Text(l.copied, style: const TextStyle(color: SealColors.success)),
    );
    if (!widget.withLabel) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_copied) result,
          if (_error != null)
            Tooltip(
              message: _error!,
              child: const Icon(
                FluentIcons.warning,
                color: SealColors.ratingStar,
              ),
            ),
          Tooltip(
            message: widget.label,
            child: IconButton(icon: icon, onPressed: action),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Button(
          onPressed: action,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: SealSpace.sm,
            children: [
              icon,
              Flexible(
                child: IndexedStack(
                  index: _copied ? 1 : 0,
                  alignment: Alignment.center,
                  children: [
                    Text(widget.label, textAlign: TextAlign.center),
                    result,
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_error != null) InfoBar.warning(title: Text(_error!)),
      ],
    );
  }
}

/// Requests are private to approvers and have no room event sequence.
class _JoinRequests extends StatefulWidget {
  const _JoinRequests({super.key, required this.room, required this.disabled});
  final BeaconRoom room;
  final bool disabled;

  @override
  State<_JoinRequests> createState() => _JoinRequestsState();
}

class _JoinRequestsState extends State<_JoinRequests> {
  late final Timer _timer;
  List<Json>? _requests;
  bool _loading = false;
  int _version = 0;
  String? _pending, _error;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading || _pending != null || !widget.room.ready) return;
    _loading = true;
    final version = _version;
    try {
      final requests = await widget.room.joinRequests();
      if (mounted && version == _version) {
        setState(() {
          _requests = requests;
          _error = null;
        });
      }
    } on Object catch (e) {
      if (mounted && version == _version) {
        setState(() => _error = e is BeaconError ? e.code : 'network');
      }
    } finally {
      _loading = false;
    }
  }

  Future<void> _decide(String id, bool approved) async {
    if (_pending != null) return;
    _version++;
    setState(() => _pending = id);
    try {
      await widget.room.decideJoin(id, approved: approved);
      _requests?.removeWhere((row) => row['requestId'] == id);
      _error = null;
    } on Object catch (e) {
      _error = e is BeaconError ? e.code : 'network';
      if (_error == 'request_closed' || _error == 'not_found') {
        _requests?.removeWhere((row) => row['requestId'] == id);
        _error = 'handled';
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final room = widget.room;
    final disabled = widget.disabled || _pending != null;
    final pending = _requests?.where((r) => r['expiresAtMs'] > room.now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.roomRequests,
                style: FluentTheme.of(context).typography.bodyStrong,
              ),
            ),
            Tooltip(
              message: l.roomRefreshRequests,
              child: IconButton(
                icon: const Icon(FluentIcons.refresh, size: 14),
                onPressed: disabled ? null : _refresh,
              ),
            ),
          ],
        ),
        if (_error != null)
          InfoBar.warning(
            title: Text(
              _error == 'handled'
                  ? l.roomRequestExpired
                  : beaconMessage(context, _error!),
            ),
          )
        else if (pending == null)
          Text(l.roomLoading)
        else if (pending.isEmpty)
          Text(
            l.roomRequestsEmpty,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
        for (final request in pending ?? const <Json>[])
          Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l.roomRequestNumber(
                  request['client'] == 'manager' ? l.roomWeb : l.roomPlayer,
                  approvalNumberFor(request['requestId']),
                ),
              ),
              Button(
                onPressed: disabled || room.locked || room.adminLocked
                    ? null
                    : () => _decide(request['requestId'], true),
                child: Text(l.roomApprove),
              ),
              Button(
                onPressed: disabled
                    ? null
                    : () => _decide(request['requestId'], false),
                child: Text(l.roomReject),
              ),
            ],
          ),
      ],
    );
  }
}

Map<String, String> _entryLabels(AppLocalizations l) => {
  'code': l.roomEntryCode,
  'password': l.roomEntryPassword,
  'approval': l.roomEntryApproval,
  'invite': l.roomEntryInvite,
};

class _RoomChoice extends StatelessWidget {
  const _RoomChoice(this.label, this.value, this.choices, this.onChanged);
  final String label, value;
  final Map<String, String> choices;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => InfoLabel(
    label: label,
    child: GlassCombo<String>(
      value: value,
      isExpanded: true,
      items: [
        for (final item in choices.entries)
          ComboBoxItem(
            value: item.key,
            child: Text(
              item.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onChanged == null
          ? null
          : (next) {
              if (next != null && next != value) onChanged!(next);
            },
    ),
  );
}

class _RoomPassword extends StatelessWidget {
  const _RoomPassword(
    this.controller, {
    required this.enabled,
    this.required = false,
  });
  final TextEditingController controller;
  final bool enabled, required;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return InfoLabel(
      label: required ? l.roomPasswordRequired : l.roomPassword,
      child: PasswordImeScope(
        child: PasswordBox(
          enabled: enabled,
          controller: controller,
          revealMode: PasswordRevealMode.peekAlways,
          decoration: serverFieldDecoration,
          foregroundDecoration: serverFieldForegroundDecoration,
        ),
      ),
    );
  }
}
