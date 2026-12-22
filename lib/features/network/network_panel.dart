import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/core_process.dart' show coreVersion;
import '../../core/net/network_boot.dart';
import '../../core/net/network_format.dart';
import '../../core/net/network_profile.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/panel_segments.dart';
import '../servers/server_dialog.dart';
import '../settings/network_feeds.dart';
import '../settings/network_monitor_views.dart';
import '../settings/network_notice.dart';
import '../settings/network_settings.dart';
import '../settings/settings_widgets.dart';

part 'network_status.dart';
part 'network_proxy.dart';

const _modes = [
  NetworkMode.direct,
  NetworkMode.subscription,
  NetworkMode.system,
];
IconData networkIcon(NetworkMode mode) => switch (mode) {
  NetworkMode.direct => FluentIcons.plug_connected,
  NetworkMode.system => FluentIcons.this_p_c,
  _ => FluentIcons.globe,
};
String networkLabel(AppLocalizations l, NetworkMode mode) => switch (mode) {
  NetworkMode.direct => l.netDirect,
  NetworkMode.system => l.netSystemShort,
  _ => l.netProxyShort,
};

Widget _refreshIcon(BuildContext context, double turns) => AnimatedRotation(
  turns: turns,
  duration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : SealMotion.refresh,
  curve: Curves.easeOutCubic,
  child: const Icon(FluentIcons.refresh, size: 12),
);

class NetworkPanel extends ConsumerWidget {
  const NetworkPanel({super.key, this.onManageFeeds});
  final VoidCallback? onManageFeeds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boot = ref.watch(networkBootProvider);
    final labels = AppLocalizations.of(context);
    if (boot == null) return InfoBar.warning(title: Text(labels.netError));
    return ListenableBuilder(
      listenable: boot,
      builder: (_, _) {
        if (boot.phase == BootPhase.failed) {
          return InfoBar.warning(
            title: Text(labels.netError),
            action: Button(onPressed: boot.retry, child: Text(labels.retry)),
          );
        }
        if (boot.profile == null) {
          return InfoBar.warning(title: Text(labels.netError));
        }
        return _NetworkControls(
          key: ObjectKey(boot),
          boot: boot,
          onManageFeeds: onManageFeeds,
        );
      },
    );
  }
}

class _NetworkControls extends ConsumerStatefulWidget {
  const _NetworkControls({
    super.key,
    required this.boot,
    required this.onManageFeeds,
  });
  final NetworkBoot boot;
  final VoidCallback? onManageFeeds;
  @override
  ConsumerState<_NetworkControls> createState() => _NetworkControlsState();
}

class _NetworkControlsState extends ConsumerState<_NetworkControls>
    with NetworkChecks {
  NetworkBoot get boot => widget.boot;
  NetworkProfile get profile => boot.profile!;
  AppLocalizations get l => AppLocalizations.of(context);
  NetworkMode? _pending;
  String? _error, _feedUrl;
  void _pickFeed(String url) => setState(() => _feedUrl = url);
  bool _preview = false, _saving = false;
  bool get disabled => _saving || boot.busy || boot.phase != BootPhase.ready;
  Map<String, String> _current = {};
  Timer? _timer;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    _syncGroups();
  }

  @override
  void didUpdateWidget(_NetworkControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (profile.active != null) _preview = false;
    _syncGroups();
  }

  String? _observingFeed;
  void _syncGroups() {
    if (_observingFeed != profile.address) {
      _observingFeed = profile.address;
      _current = {};
      _timer?.cancel();
      _timer = null;
    }
    if (profile.mode == NetworkMode.subscription &&
        profile.active?.policy?.proxyGroups.isNotEmpty == true) {
      if (_timer != null) return;
      _readGroups();
      _timer = Timer.periodic(const Duration(seconds: 5), (_) => _readGroups());
    } else {
      _timer?.cancel();
      _timer = null;
      _current = {};
    }
  }

  Future<void> _readGroups() async {
    if (_reading || boot.busy || profile.active?.policy == null) return;
    final route = boot.checkRoute;
    _reading = true;
    try {
      final result = await boot.groupStatus();
      if (mounted && route == boot.checkRoute && !mapEquals(result, _current)) {
        setState(() => _current = result);
      }
    } on Object {
      // A core change invalidates the live selection. Retry on the next sample.
    } finally {
      _reading = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function() action, {
    NetworkMode? pending,
  }) async {
    if (disabled) return;
    setState(() {
      _pending = pending;
      _saving = true;
      _error = null;
    });
    try {
      await action();
      if (mounted && _timer != null) unawaited(_readGroups());
    } on Object catch (error) {
      if (mounted) {
        _error = error is SubscriptionFailure ? error.code : 'failed';
      }
    } finally {
      if (mounted) {
        setState(() {
          _pending = null;
          _saving = false;
        });
      }
    }
  }

  void _switchMode(int index) {
    final target = _modes[index];
    setState(() {
      _error = null;
      _preview = target == NetworkMode.subscription && profile.active == null;
    });
    if (_preview || target == profile.mode) return;
    _run(
      () => boot.configure(profile.withSettings(mode: target)),
      pending: target,
    );
  }

  Widget? _override(Server? server) {
    final specific =
        server != null && server.routeOverride != NetworkRoute.inherit;
    if (!specific && profile.emby == NetworkRoute.inherit) return null;
    final mode = profile.resolve(
      specific ? server.routeOverride : profile.emby,
    );
    final name = networkLabel(l, mode);
    return Row(
      spacing: SealSpace.sm,
      children: [
        Expanded(
          child: Text(
            specific
                ? l.netServerSpecific(server.displayName, name)
                : l.netEmbySpecific(name),
            style: FluentTheme.of(context).typography.caption,
          ),
        ),
        Button(
          onPressed: disabled
              ? null
              : () => _run(
                  () => specific
                      ? ref
                            .read(serversProvider.notifier)
                            .put(
                              server.copyWith(
                                routeOverride: NetworkRoute.inherit,
                              ),
                            )
                      : boot.configure(
                          profile.withSettings(emby: NetworkRoute.inherit),
                        ),
                ),
          child: Text(l.netFollow),
        ),
      ],
    );
  }

  Widget _route(
    String label,
    NetworkRoute route,
    NetworkProfile Function(NetworkRoute next) update,
  ) => _setting(
    label,
    _Picker<NetworkRoute>(
      value: route,
      items: {
        for (final next in NetworkRoute.values)
          next: next == NetworkRoute.inherit
              ? l.netFollow
              : networkLabel(l, profile.resolve(next)),
      },
      onChanged: disabled
          ? null
          : (next) => _run(() => boot.configure(update(next))),
    ),
  );

  Widget _setting(String label, Widget control) {
    if (MediaQuery.textScalerOf(context).scale(14) > 17) {
      return InfoLabel(label: label, child: control);
    }
    return Row(
      spacing: SealSpace.sm,
      children: [
        Expanded(child: Text(label)),
        Expanded(child: control),
      ],
    );
  }

  Widget _toggle(
    String label,
    bool value,
    NetworkProfile Function(bool next) update,
  ) => Row(
    children: [
      Expanded(child: Text(label)),
      SettingsSwitch(
        semanticLabel: label,
        checked: value,
        onChanged: disabled
            ? null
            : (next) => _run(() => boot.configure(update(next))),
      ),
    ],
  );

  List<Widget> _routes() => [
    _route(
      l.proxyEmby,
      profile.emby,
      (next) => profile.withSettings(emby: next),
    ),
    _route(
      l.proxyOthers,
      profile.others,
      (next) => profile.withSettings(others: next),
    ),
  ];

  List<Widget> _direct() => [
    ..._routes(),
    const Divider(),
    _toggle(
      l.netIpv6,
      profile.ipv6,
      (next) => profile.withSettings(ipv6: next),
    ),
    _toggle(l.netDns, profile.dns, (next) => profile.withSettings(dns: next)),
    Hint(l.netRestartHint),
    const Divider(),
    Text(l.netChecks, style: FluentTheme.of(context).typography.bodyStrong),
    networkChecks(boot),
  ];

  double _checkTurns = 0;
  void _checkSystem() {
    _checkTurns++;
    _run(() => boot.refreshSystem());
  }

  List<Widget> _system() {
    final windows = boot.systemProxyState;
    final pending = windows != boot.appliedSystemProxy;
    final rules =
        windows?.bypass
            .split(';')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList() ??
        const [];
    return [
      if (pending && boot.isPlaying()) Hint(l.netWindowsPending),
      if (boot.systemUnavailable)
        InfoBar.warning(
          title: Text(l.netSystemError),
          content: Text(l.netWindowsHint),
        )
      else if (boot.systemOff)
        InfoBar.info(title: Text(pending ? l.netWindowsOff : l.netSystemOff))
      else ...[
        SelectableText(
          _systemAddress(systemExit(windows).proxy!),
          style: _digits,
        ),
        Text(
          [
            l.netBypassCount(rules.length),
            if (rules.any((s) => s.toLowerCase() == '<local>'))
              l.netLocalBypass,
          ].join(' · '),
        ),
      ],
      Wrap(
        spacing: SealSpace.sm,
        runSpacing: SealSpace.sm,
        children: [
          Button(
            onPressed: disabled ? null : _checkSystem,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.sm,
              children: [
                _refreshIcon(context, _checkTurns),
                Text(l.netRecheck),
              ],
            ),
          ),
          if (Platform.isWindows)
            Button(
              onPressed: disabled
                  ? null
                  : () => _run(() async {
                      final result = await Process.run('rundll32', [
                        'url.dll,FileProtocolHandler',
                        'ms-settings:network-proxy',
                      ]);
                      if (result.exitCode != 0) {
                        throw const ProcessException('rundll32', []);
                      }
                    }),
              child: Text(l.netWindowsSettings),
            ),
        ],
      ),
      const Divider(),
      ..._routes(),
      Hint(l.netScope),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mode = _preview ? NetworkMode.subscription : profile.mode;
    final override = _override(ref.watch(currentServerProvider));
    final header = <Widget>[
      _Status(boot: boot, current: _current),
      PanelSegments(
        labels: [for (final candidate in _modes) networkLabel(l, candidate)],
        icons: _modes.map(networkIcon).toList(),
        selected: _modes.indexOf(_pending ?? mode).clamp(0, 2),
        pending: _pending == null ? null : _modes.indexOf(_pending!),
        onChanged: disabled ? null : _switchMode,
      ),
    ];
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: SealSpace.md,
      children: [
        if (_error case final code?)
          InfoBar.warning(
            title: Text(networkNotice(l, code)),
            onClose: () => setState(() => _error = null),
          ),
        ?override,
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : SealMotion.short,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: ContentMotion(
            index: mode.index,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.sm,
              children: switch (mode) {
                NetworkMode.system => _system(),
                NetworkMode.subscription || NetworkMode.manual => _proxy(),
                NetworkMode.direct => _direct(),
              },
            ),
          ),
        ),
        if (mode != NetworkMode.system && boot.isPlaying()) ...[
          const Divider(),
          Row(
            spacing: SealSpace.sm,
            children: [
              Expanded(child: Text(_systemStatus(l, boot.systemProxyState))),
              Tooltip(
                message: l.netRecheck,
                child: IconButton(
                  onPressed: disabled ? null : _checkSystem,
                  icon: _refreshIcon(context, _checkTurns),
                ),
              ),
            ],
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final pin = box.maxHeight > MediaQuery.textScalerOf(context).scale(280);
        Widget column(List<Widget> children) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.md,
          children: children,
        );
        if (!box.hasBoundedHeight) return column([...header, body]);
        if (!pin) {
          return SingleChildScrollView(
            primary: false,
            child: column([...header, body]),
          );
        }
        return column([
          ...header,
          Flexible(
            child: SingleChildScrollView(
              key: ValueKey(mode),
              primary: false,
              child: body,
            ),
          ),
        ]);
      },
    );
  }
}

class _Picker<T> extends StatelessWidget {
  const _Picker({
    required this.value,
    required this.items,
    required this.onChanged,
  });
  final T value;
  final Map<T, String> items;
  final ValueChanged<T>? onChanged;
  @override
  Widget build(BuildContext context) => GlassCombo<T>(
    value: value,
    isExpanded: true,
    items: [
      for (final entry in items.entries)
        ComboBoxItem(
          value: entry.key,
          child: Text(
            entry.value,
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
  );
}
