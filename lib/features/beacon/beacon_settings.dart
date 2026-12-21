part of 'beacon_panel.dart';

class BeaconSettings extends ConsumerStatefulWidget {
  const BeaconSettings({super.key});

  @override
  ConsumerState<BeaconSettings> createState() => _BeaconSettingsState();
}

class _BeaconSettingsState extends ConsumerState<BeaconSettings> {
  late final beacon = ref.read(beaconProvider);
  late final _site = TextEditingController(text: beacon.service.origin);
  late final _appId = TextEditingController(text: beacon.service.appId);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _site.dispose();
    _appId.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_saving || beacon.busy) return;
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await action();
    } on Object catch (e) {
      final code = e is BeaconError ? e.code : 'network';
      if (!mounted) {
        beacon.reportFailure(code);
      } else if (code != 'cancelled') {
        _error = code;
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save({bool reset = false}) async {
    await beacon.saveService(reset ? '' : _site.text, reset ? '' : _appId.text);
    if (!mounted) return;
    _site.text = beacon.service.origin;
    _appId.text = beacon.service.appId;
  }

  Future<void> _login() async {
    if (beacon.room != null) {
      return beacon.login(
        beacon.origin,
        beacon.customClientId,
        labels: AppLocalizations.of(context),
      );
    }
    await _save();
    if (mounted) await _signIn(context, beacon, beacon.service.origin);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tolerance = ref.watch(prefSyncTolerance.provider).clamp(1, 15);
    final mode = SyncMode.parse(ref.watch(prefSyncMode.provider));
    return SettingsColumn(
      children: [
        ListenableBuilder(
          listenable: beacon,
          builder: (context, _) {
            final busy = _saving || beacon.busy;
            final signedIn = beacon.signedIn;
            final issue = _error ?? beacon.notice;
            final dirty =
                _site.text != beacon.service.origin ||
                _appId.text != beacon.service.appId;
            Widget field(String label, TextEditingController controller) =>
                SettingsRow(
                  label: label,
                  controlWidth: settingsFieldWidth,
                  child: TextBox(
                    controller: controller,
                    enabled: !busy,
                    placeholder: label,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => setState(() => _error = null),
                  ),
                );
            return SettingsSection(
              title: l.roomAccountService,
              children: [
                SettingsRow(
                  label: beacon.signingIn
                      ? l.roomAuthorizing
                      : signedIn
                      ? [l.roomSignedIn, ?beacon.accountName].join(' · ')
                      : beacon.configured
                      ? l.roomErrorInvalidAccess
                      : l.roomSignedOut,
                  hint: signedIn ? beacon.origin : null,
                  child: beacon.signingIn
                      ? Button(onPressed: beacon.cancel, child: Text(l.cancel))
                      : signedIn
                      ? Button(
                          onPressed: busy || beacon.room != null
                              ? null
                              : () => _run(beacon.logout),
                          child: Text(l.traktSignOut),
                        )
                      : FilledButton(
                          onPressed: busy ? null : () => _run(_login),
                          child: Text(l.roomBrowserLogin),
                        ),
                ),
                if (signedIn && beacon.room != null) Hint(l.roomSignOutHint),
                if (issue != null)
                  InfoBar.warning(title: Text(beaconMessage(context, issue))),
                field(l.roomSiteAddress, _site),
                field(l.roomAppId, _appId),
                if (signedIn) Hint(l.roomServiceHint),
                Wrap(
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  children: [
                    FilledButton(
                      onPressed: busy || !dirty ? null : () => _run(_save),
                      child: Text(l.netSave),
                    ),
                    Button(
                      onPressed: busy
                          ? null
                          : () => _run(() => _save(reset: true)),
                      child: Text(l.roomRestoreDefaults),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
        SettingsSection(
          title: l.roomSyncSettings,
          children: [
            SettingsRow(
              label: l.roomTolerance(tolerance),
              hint: l.roomToleranceHint,
              child: SizedBox(
                width: double.infinity,
                child: SealSlider(
                  semanticLabel: l.roomTolerance(tolerance),
                  value: tolerance.toDouble(),
                  min: 1,
                  max: 15,
                  divisions: 14,
                  onChanged: (value) => ref
                      .read(prefSyncTolerance.provider.notifier)
                      .set(value.round()),
                ),
              ),
            ),
            RadioGroup<SyncMode>(
              groupValue: mode,
              onChanged: (value) {
                if (value != null) {
                  ref.read(prefSyncMode.provider.notifier).set(value.name);
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: SealSpace.md,
                children: [
                  for (final (value, title, explanation) in [
                    (SyncMode.smooth, l.roomSyncSmooth, l.roomSyncSmoothHint),
                    (SyncMode.jump, l.roomSyncJump, l.roomSyncJumpHint),
                    (
                      SyncMode.playPause,
                      l.roomSyncPlayPause,
                      l.roomSyncPlayPauseHint,
                    ),
                  ])
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: SealSpace.xs,
                      children: [
                        RadioButton(value: value, content: Text(title)),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 28),
                          child: Hint(explanation),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
