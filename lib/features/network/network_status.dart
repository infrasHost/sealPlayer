part of 'network_panel.dart';

const _digits = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

String _systemAddress(Map<String, Object?> proxy) {
  // Only show the parsed host and port. Windows can supply credentials too.
  return Uri(
    host: proxy['server'] as String,
    port: proxy['port'] as int,
  ).authority;
}

String _systemStatus(
  AppLocalizations l,
  WindowsProxy? windows, {
  bool active = false,
}) {
  try {
    final proxy = systemExit(windows).proxy;
    if (proxy == null) return active ? l.netSystemOff : l.netWindowsOff;
    return l.netWindowsAddress(_systemAddress(proxy));
  } on FormatException {
    return l.netWindowsUnavailable;
  }
}

String networkStatus(
  AppLocalizations l,
  NetworkBoot? boot, [
  Map<String, String> current = const {},
]) {
  final p = boot?.profile;
  if (boot == null || p == null || boot.phase != BootPhase.ready) {
    return l.netStopped;
  }
  return switch (p.mode) {
    NetworkMode.direct => l.netDirect,
    NetworkMode.system => _systemStatus(
      l,
      boot.appliedSystemProxy,
      active: true,
    ),
    NetworkMode.subscription when p.ruleMode =>
      '${l.netProxyShort} · ${l.netByRules}',
    _ => [
      '${l.netProxyShort} · ${p.selected}',
      ?current[p.selected],
    ].join(' → '),
  };
}

Color networkColor(NetworkBoot? boot) {
  if (boot == null || boot.phase != BootPhase.ready) return SealColors.star;
  if (boot.busy ||
      boot.profile?.mode == NetworkMode.system &&
          (boot.systemUnavailable ||
              boot.appliedSystemProxy != boot.systemProxyState)) {
    return SealColors.ratingStar;
  }
  return SealColors.success;
}

Color _delayColor(int value) => switch (value) {
  < 0 => SealColors.textSecondary,
  < 150 => SealColors.success,
  > 400 => SealColors.ratingStar,
  _ => SealColors.textPrimary,
};

class _Status extends StatelessWidget {
  const _Status({required this.boot, required this.current});
  final NetworkBoot boot;
  final Map<String, String> current;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = networkStatus(l, boot, current);
    final monitor = boot.monitor;
    final typography = FluentTheme.of(context).typography;
    return Container(
      padding: const EdgeInsets.all(SealSpace.md),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(SealRadius.lg),
        border: Border.all(color: SealColors.divider),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: SealSpace.sm,
        children: [
          Row(
            spacing: SealSpace.sm,
            children: [
              Container(
                height: 8,
                width: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: networkColor(boot),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: text,
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typography.bodyStrong,
                      ),
                    ),
                    Text(
                      boot.busy
                          ? l.netSwitching
                          : boot.phase == BootPhase.ready
                          ? l.netReadyVersion(coreVersion)
                          : l.netStopped,
                      style: typography.caption?.copyWith(
                        color: SealColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (boot.busy && !MediaQuery.disableAnimationsOf(context))
                const SizedBox.square(
                  dimension: 14,
                  child: ProgressRing(strokeWidth: 1.8),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _Latency(key: ValueKey(boot.checkRoute), boot: boot),
              ),
              const SizedBox(
                height: 46,
                child: Divider(direction: Axis.vertical),
              ),
              Expanded(
                child: ObserveNetwork(monitor, (context) {
                  final rate =
                      monitor.online &&
                          !monitor.unavailable &&
                          monitor.total != null
                      ? monitor.history.lastOrNull
                      : null;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(l.netRate, style: typography.caption),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '↓ ${rate == null ? '—' : formatRate(rate.down)}',
                          style: _digits.copyWith(
                            fontSize: 13,
                            color: SealColors.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '↑ ${rate == null ? '—' : formatRate(rate.up)}',
                          style: _digits.copyWith(
                            fontSize: 13,
                            color: SealColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Latency extends StatefulWidget {
  const _Latency({super.key, required this.boot});
  final NetworkBoot boot;
  @override
  State<_Latency> createState() => _LatencyState();
}

class _LatencyState extends State<_Latency> {
  static final _cache =
      Expando<({Record route, DateTime started, Future<int> result})>();
  NetworkBoot get boot => widget.boot;
  late final route = boot.checkRoute;
  Timer? _timer;
  int? _delay;
  bool _testing = false;
  double _turns = 0;

  @override
  void initState() {
    super.initState();
    final last = _cache[boot];
    if (last != null &&
        last.route == route &&
        DateTime.now().difference(last.started) < const Duration(seconds: 10)) {
      _listen(last.result);
    } else {
      _timer = Timer(const Duration(milliseconds: 150), _test);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _test({bool manual = false}) {
    if (_testing ||
        boot.busy ||
        boot.phase != BootPhase.ready ||
        route != boot.checkRoute) {
      return;
    }
    final previous = _cache[boot];
    final now = DateTime.now();
    if (previous != null &&
        previous.route == route &&
        now.difference(previous.started) < const Duration(seconds: 1)) {
      return;
    }
    _timer?.cancel();
    if (manual) _turns++;
    final result = _measure(boot);
    _cache[boot] = (route: route, started: now, result: result);
    _listen(result);
  }

  Future<void> _listen(Future<int> result) async {
    setState(() => _testing = true);
    final delay = await result;
    if (mounted && route == boot.checkRoute) {
      setState(() {
        _delay = delay;
        _testing = false;
      });
    }
  }

  static Future<int> _measure(NetworkBoot boot) async {
    final p = boot.profile!;
    try {
      if (p.mode == NetworkMode.subscription &&
          !p.ruleMode &&
          p.active != null) {
        await boot.measure([p.selected]);
        return boot.delays[p.selected] ?? -1;
      }
      return await boot.probeCurrentLatency();
    } on Object {
      return -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = boot.profile!;
    final node = p.mode == NetworkMode.subscription && !p.ruleMode;
    final testing = _testing || node && boot.measuring.contains(p.selected);
    final delay = node ? boot.delays[p.selected] ?? _delay : _delay;
    return Tooltip(
      message: l.netLatency,
      child: HoverButton(
        key: const Key('networkLatency'),
        onPressed: testing || boot.busy || (node && boot.measuring.isNotEmpty)
            ? null
            : () => _test(manual: true),
        builder: (context, states) => Container(
          padding: const EdgeInsets.all(SealSpace.xs),
          decoration: BoxDecoration(
            color: states.isHovered || states.isFocused
                ? SealColors.glassHover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(SealRadius.md),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: SealSpace.xs,
                children: [
                  Flexible(
                    child: Text(
                      l.netPing,
                      style: FluentTheme.of(context).typography.caption,
                    ),
                  ),
                  _refreshIcon(context, _turns),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  testing
                      ? l.netMeasuring
                      : delay != null && delay < 0
                      ? l.netTimedOut
                      : l.netDelayMs(delay?.toString() ?? '—'),
                  style: _digits.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: testing || delay == null
                        ? SealColors.textSecondary
                        : _delayColor(delay),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
