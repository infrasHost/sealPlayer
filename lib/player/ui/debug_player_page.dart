// Bare player page: plays a path or URL through the real video pipeline and shows mpv's
// view of it. Serves the manual checks in docs/smoke.md, and the play button until the
// real player page of phase 3 replaces it.
import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/log/app_log.dart';
import '../../core/router/router.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/seal_slider.dart';
import '../mpv/mpv_player.dart';

const _host = MethodChannel('sealplayer/video_host');

// Lets a test URL carrying credentials be played without showing it in the text box.
final _envUrl = Platform.environment['SPIKE_URL'];

const _shown = [
  'hwdec-current',
  'video-params/primaries',
  'video-params/gamma',
  'video-params/colormatrix',
  'video-target-params/primaries',
  'video-target-params/gamma',
  'video-target-params/max-luma',
  'display-fps',
  'estimated-vf-fps',
  'frame-drop-count',
  'current-vo',
];

class DebugPlayerPage extends StatefulWidget {
  const DebugPlayerPage({super.key, this.url, this.startSeconds = 0});

  /// Plays this at once and hides the address box. Null in the debug entry.
  final String? url;
  final double startSeconds;

  @override
  State<DebugPlayerPage> createState() => _DebugPlayerPageState();
}

class _DebugPlayerPageState extends State<DebugPlayerPage> {
  final _path = TextEditingController();
  final _props = <String, String?>{};
  MpvPlayer? _player;
  StreamSubscription<MpvEvent>? _events;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_source != null) _open();
  }

  String? get _source => widget.url ?? _envUrl;

  void _leave() => context.canPop() ? context.pop() : context.go(AppDestination.home.path);

  Future<void> _open() async {
    await _close();
    try {
      final hwnd = await _host.invokeMethod<int>('create');
      final player = MpvPlayer({
        'wid': '$hwnd',
        'vo': 'gpu-next',
        'gpu-api': 'd3d11',
        'gpu-context': 'd3d11',
        'hwdec': 'auto-safe',
        'target-colorspace-hint': 'yes',
        'osc': 'no',
        'input-default-bindings': 'no',
        'input-vo-keyboard': 'no',
        'input-cursor': 'no',
        'cursor-autohide': 'no',
        'keep-open': 'yes',
        'start': widget.url != null ? '${widget.startSeconds}' : Platform.environment['SPIKE_START'] ?? '0',
      });
      _events = player.events.listen((event) {
        if (!mounted) return;
        if (event is MpvPropertyChange) setState(() => _props[event.name] = event.value);
        if (event is MpvEndFile && event.reason == 4) {
          setState(() => _error = 'playback error ${event.error}');
        }
      });
      for (final name in ['time-pos', 'duration', 'pause', ..._shown]) {
        player.observe(name);
      }
      player.command(['loadfile', _path.text.isEmpty ? _source ?? '' : _path.text]);
      setState(() {
        _player = player;
        _error = null;
      });
    } catch (e) {
      // The video window may already exist; without this the page would stay opaque over it.
      await _host.invokeMethod<void>('destroy');
      if (mounted) setState(() => _error = AppLog.redactSecrets('$e'));
    }
  }

  /// [leaving] is true from dispose, where setState is not allowed.
  Future<void> _close({bool leaving = false}) async {
    final player = _player;
    if (player == null) return;
    _player = null;
    if (!leaving) setState(_props.clear);
    await _events?.cancel();
    await player.dispose();
    await _host.invokeMethod<void>('destroy');
  }

  double _number(String name) => double.tryParse(_props[name] ?? '') ?? 0;

  @override
  Widget build(BuildContext context) {
    final playing = _player != null;
    final duration = _number('duration');
    // Transparent while playing, so the video window behind the app shows through.
    return ColoredBox(
      color: playing ? const Color(0x00000000) : SealColors.background,
      child: Column(
        children: [
          Container(
            color: SealColors.scrim,
            padding: const EdgeInsets.all(SealSpace.md),
            child: Row(
              spacing: SealSpace.sm,
              children: [
                IconButton(
                  icon: const Icon(FluentIcons.back),
                  onPressed: _leave,
                ),
                if (widget.url == null) ...[
                  Expanded(
                    child: TextBox(
                      controller: _path,
                      placeholder: 'File path or URL',
                      onSubmitted: (_) => _open(),
                    ),
                  ),
                  FilledButton(onPressed: _open, child: const Text('Open')),
                  Button(onPressed: playing ? _close : null, child: const Text('Close')),
                ],
              ],
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                margin: const EdgeInsets.all(SealSpace.md),
                padding: const EdgeInsets.all(SealSpace.sm),
                color: SealColors.scrim,
                child: Text(
                  [
                    if (_error != null) 'ERROR: $_error',
                    for (final name in _shown) '$name: ${_props[name] ?? '-'}',
                  ].join('\n'),
                  style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
                ),
              ),
            ),
          ),
          if (playing)
            Container(
              color: SealColors.scrim,
              padding: const EdgeInsets.all(SealSpace.md),
              child: Row(
                spacing: SealSpace.md,
                children: [
                  IconButton(
                    icon: Icon(_props['pause'] == 'yes' ? FluentIcons.play : FluentIcons.pause),
                    onPressed: () => _player?.command(['cycle', 'pause']),
                  ),
                  // Repaints the overlay every frame, to expose flicker or dropped frames.
                  const SizedBox.square(dimension: 20, child: ProgressRing(strokeWidth: 2)),
                  Expanded(
                    child: SealSlider(
                      semanticLabel: 'Position',
                      max: duration > 0 ? duration : 1,
                      value: _number('time-pos').clamp(0, duration > 0 ? duration : 1),
                      onChanged: (v) => _player?.commandAsync(['seek', '$v', 'absolute']),
                    ),
                  ),
                  Text('${_number('time-pos').toStringAsFixed(1)} / ${duration.toStringAsFixed(1)}'),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _close(leaving: true);
    _path.dispose();
    super.dispose();
  }
}
