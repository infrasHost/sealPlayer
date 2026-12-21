// Panels that slide over the right edge of the player and change settings while the
// picture stays visible: subtitle style and danmaku.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/storage/pref.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/seal_slider.dart';
import '../../features/servers/server_dialog.dart';
import '../../features/settings/settings_widgets.dart';
import '../danmaku/dandanplay.dart';
import '../danmaku/danmaku_overlay.dart';
import '../danmaku/danmaku_stage.dart';
import '../playback_session.dart';
import '../player_prefs.dart';

class SidePanel extends StatelessWidget {
  const SidePanel({
    super.key,
    required this.title,
    required this.onClose,
    required this.children,
  });
  final String title;
  final VoidCallback onClose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return WindowGlass(
      radius: SealRadius.menu,
      blur: false,
      child: SizedBox(
        width: 340,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                spacing: SealSpace.sm,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: FluentTheme.of(context).typography.bodyStrong,
                    ),
                  ),
                  PanelCloseButton(onPressed: onClose),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: SealSpace.sm),
                // Fade only the scrolling content. The last row clears the fade at rest.
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) =>
                      const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [SealColors.accent, Colors.transparent],
                      ).createShader(
                        Rect.fromLTWH(
                          0,
                          bounds.bottom - SealSpace.lg,
                          bounds.width,
                          SealSpace.lg,
                        ),
                      ),
                  child: ListView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: children,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PrefText extends ConsumerStatefulWidget {
  const PrefText(this.pref, this.placeholder, {super.key, this.maxLines = 1});
  final Pref<String> pref;
  final String placeholder;
  final int maxLines;

  @override
  ConsumerState<PrefText> createState() => _PrefTextState();
}

class _PrefTextState extends ConsumerState<PrefText> {
  late final _controller = TextEditingController(
    text: ref.read(widget.pref.provider),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(widget.pref.provider, (_, value) {
      if (_controller.text != value) _controller.text = value;
    });
    return TextBox(
      controller: _controller,
      maxLines: widget.maxLines,
      decoration: WidgetStateProperty.resolveWith(
        (states) => serverFieldDecoration
            .resolve(states)
            .copyWith(borderRadius: BorderRadius.circular(SealRadius.md)),
      ),
      foregroundDecoration: serverFieldForegroundDecoration,
      placeholder: widget.placeholder,
      onChanged: ref.read(widget.pref.provider.notifier).set,
    );
  }
}

/// A labelled slider bound to a numeric setting.
class PrefSlider extends ConsumerWidget {
  const PrefSlider({
    super.key,
    required this.label,
    required this.pref,
    required this.min,
    required this.max,
    this.divisions,
    this.format,
  });

  final String label;
  final Pref<double> pref;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double value)? format;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(pref.provider).clamp(min, max);
    final shown =
        format?.call(value) ??
        value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);
    return Padding(
      padding: const EdgeInsets.only(top: SealSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                shown,
                style: const TextStyle(
                  color: SealColors.textSecondary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SealSlider(
            semanticLabel: '$label $shown',
            min: min,
            max: max,
            divisions: divisions,
            value: value,
            onChanged: (v) => ref.read(pref.provider.notifier).set(v),
          ),
        ],
      ),
    );
  }
}

class PrefSwitch extends ConsumerWidget {
  const PrefSwitch({super.key, required this.label, required this.pref});
  final String label;
  final Pref<bool> pref;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: SealSpace.md),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        SettingsSwitch(
          semanticLabel: label,
          checked: ref.watch(pref.provider),
          onChanged: (v) => ref.read(pref.provider.notifier).set(v),
        ),
      ],
    ),
  );
}

/// A swatch that opens a colour picker. The setting holds ARGB.
class PrefColor extends ConsumerStatefulWidget {
  const PrefColor({
    super.key,
    required this.label,
    required this.pref,
    this.onMenu,
  });
  final ValueChanged<bool>? onMenu;
  final String label;
  final Pref<int> pref;

  @override
  ConsumerState<PrefColor> createState() => _PrefColorState();
}

class _PrefColorState extends ConsumerState<PrefColor> {
  final _flyout = FlyoutController();

  @override
  void dispose() {
    _flyout.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(ref.watch(widget.pref.provider));
    return Padding(
      padding: const EdgeInsets.only(top: SealSpace.md),
      child: Row(
        children: [
          Expanded(child: Text(widget.label)),
          FlyoutTarget(
            controller: _flyout,
            child: Button(
              onPressed: () async {
                final notify = widget.onMenu;
                notify?.call(true);
                try {
                  await _flyout.showFlyout<void>(
                    placementMode: FlyoutPlacementMode.leftCenter,
                    builder: (context) => FlyoutContent(
                      child: ColorPicker(
                        color: color,
                        isMoreButtonVisible: false,
                        isColorChannelTextInputVisible: false,
                        isAlphaTextInputVisible: false,
                        onChanged: (c) => ref
                            .read(widget.pref.provider.notifier)
                            .set(c.toARGB32()),
                      ),
                    ),
                  );
                } finally {
                  notify?.call(false);
                }
              },
              child: Container(
                width: 44,
                height: 18,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(SealRadius.sm),
                  border: Border.all(color: SealColors.divider),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SealSpace.xl),
    child: Text(
      text,
      style: const TextStyle(color: SealColors.textSecondary, fontSize: 12),
    ),
  );
}

class SubtitleStylePanel extends ConsumerWidget {
  const SubtitleStylePanel({
    super.key,
    required this.session,
    required this.onClose,
    required this.onMenu,
  });
  final ValueChanged<bool> onMenu;
  final PlaybackSession session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    String seconds(double v) => '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)} s';
    return SidePanel(
      title: l10n.subStyleTitle,
      onClose: onClose,
      children: [
        Text(
          l10n.subStyleAssNote,
          style: const TextStyle(color: SealColors.textSecondary, fontSize: 12),
        ),
        Padding(
          padding: const EdgeInsets.only(top: SealSpace.md),
          child: Row(
            children: [
              Expanded(child: Text(l10n.subStyleDelay)),
              IconButton(
                icon: const Icon(FluentIcons.remove, size: 12),
                onPressed: () => session.setSubDelay(session.subDelay - 0.1),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  seconds(session.subDelay),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(FluentIcons.add, size: 12),
                onPressed: () => session.setSubDelay(session.subDelay + 0.1),
              ),
            ],
          ),
        ),
        ...subtitleStyleControls(context, ref, onMenu: onMenu),
      ],
    );
  }
}

List<Widget> subtitleStyleControls(
  BuildContext context,
  WidgetRef ref, {
  ValueChanged<bool>? onMenu,
}) {
  final l10n = AppLocalizations.of(context);
  return [
    PrefSlider(
      label: l10n.subStyleFontSize,
      pref: prefSubFontSize,
      min: 20,
      max: 100,
      divisions: 80,
    ),
    PrefSlider(
      label: l10n.subStyleScale,
      pref: prefSubScale,
      min: 0.5,
      max: 3,
      divisions: 25,
    ),
    PrefSlider(
      label: l10n.subStylePosition,
      pref: prefSubPos,
      min: 0,
      max: 150,
      divisions: 150,
    ),
    PrefSlider(
      label: l10n.subStyleSecondPosition,
      pref: prefSecondarySubPos,
      min: 0,
      max: 150,
      divisions: 150,
    ),
    Padding(
      padding: const EdgeInsets.only(top: SealSpace.md),
      child: InfoLabel(
        label: l10n.subStyleFont,
        child: PrefText(prefSubFont, l10n.subStyleFontHint),
      ),
    ),
    PrefSwitch(label: l10n.subStyleBold, pref: prefSubBold),
    PrefColor(onMenu: onMenu, label: l10n.subStyleColor, pref: prefSubColor),
    PrefSlider(
      label: l10n.subStyleBorder,
      pref: prefSubBorderSize,
      min: 0,
      max: 12,
      divisions: 24,
    ),
    PrefColor(
      onMenu: onMenu,
      label: l10n.subStyleBorderColor,
      pref: prefSubBorderColor,
    ),
    PrefSlider(
      label: l10n.subStyleShadow,
      pref: prefSubShadow,
      min: 0,
      max: 20,
      divisions: 40,
    ),
    PrefColor(
      onMenu: onMenu,
      label: l10n.subStyleShadowColor,
      pref: prefSubShadowColor,
    ),
    Padding(
      padding: const EdgeInsets.only(top: SealSpace.lg),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Button(
          onPressed: () {
            for (final pref in subtitleStylePrefs) {
              ref.read(pref.provider.notifier).set(pref.fallback);
            }
          },
          child: Text(l10n.subStyleReset),
        ),
      ),
    ),
  ];
}

class DanmakuPanel extends ConsumerWidget {
  const DanmakuPanel({
    super.key,
    required this.loader,
    required this.onClose,
    required this.onMatch,
  });
  final DanmakuLoader loader;
  final VoidCallback onClose;

  /// Opens the search for another anime.
  final VoidCallback onMatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = switch (loader.status) {
      DanmakuStatus.off => l10n.danmakuOff,
      DanmakuStatus.noSources => l10n.danmakuNoSources,
      DanmakuStatus.needsCredentials => l10n.danmakuNeedsCredentials,
      DanmakuStatus.loading => l10n.danmakuLoading,
      DanmakuStatus.loaded => l10n.danmakuLoaded(
        loader.matched ?? '',
        loader.comments.length,
      ),
      DanmakuStatus.notFound => l10n.danmakuNotFound,
      DanmakuStatus.failed => l10n.danmakuFailed,
    };
    return SidePanel(
      title: l10n.danmaku,
      onClose: onClose,
      children: [
        PrefSwitch(label: l10n.danmakuShow, pref: prefDanmakuOn),
        const SizedBox(height: SealSpace.sm),
        Text(
          status,
          style: const TextStyle(color: SealColors.textSecondary, fontSize: 12),
        ),
        if (loader.client != null &&
            !const {
              DanmakuStatus.off,
              DanmakuStatus.noSources,
              DanmakuStatus.needsCredentials,
            }.contains(loader.status))
          Align(
            alignment: Alignment.centerLeft,
            child: HyperlinkButton(
              onPressed: onMatch,
              child: Text(l10n.danmakuChangeMatch),
            ),
          ),
        ...danmakuAppearance(l10n),
        _Heading(l10n.danmakuBlock),
        ...danmakuBlocking(l10n, ref),
      ],
    );
  }
}

List<Widget> danmakuAppearance(AppLocalizations l10n) {
  String percent(double v) => '${(v * 100).round()}%';
  return [
    PrefSlider(
      label: l10n.danmakuOpacity,
      pref: prefDanmakuOpacity,
      min: 0.1,
      max: 1,
      divisions: 18,
      format: percent,
    ),
    PrefSlider(
      label: l10n.danmakuSize,
      pref: prefDanmakuScale,
      min: 0.5,
      max: 2.5,
      divisions: 20,
      format: percent,
    ),
    PrefSlider(
      label: l10n.danmakuSpeed,
      pref: prefDanmakuSpeed,
      min: 0.3,
      max: 3,
      divisions: 27,
      format: percent,
    ),
    PrefSlider(
      label: l10n.danmakuArea,
      pref: prefDanmakuArea,
      min: 0.25,
      max: 1,
      divisions: 3,
      format: percent,
    ),
    PrefSlider(
      label: l10n.danmakuMax,
      pref: prefDanmakuMax,
      min: 10,
      max: 300,
      divisions: 29,
    ),
    PrefSlider(
      label: l10n.danmakuOffset,
      pref: prefDanmakuOffset,
      min: -30,
      max: 30,
      divisions: 120,
      format: (v) => '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)} s',
    ),
    PrefSwitch(label: l10n.subStyleBold, pref: prefDanmakuBold),
    PrefSwitch(label: l10n.danmakuOutline, pref: prefDanmakuOutline),
  ];
}

List<Widget> danmakuBlocking(AppLocalizations l10n, WidgetRef ref) => [
  PrefSwitch(label: l10n.danmakuBlockScroll, pref: prefDanmakuBlockScroll),
  PrefSwitch(label: l10n.danmakuBlockTop, pref: prefDanmakuBlockTop),
  PrefSwitch(label: l10n.danmakuBlockBottom, pref: prefDanmakuBlockBottom),
  PrefSwitch(label: l10n.danmakuBlockColored, pref: prefDanmakuBlockColored),
  Padding(
    padding: const EdgeInsets.only(top: SealSpace.md),
    child: InfoLabel(
      label: l10n.danmakuKeywords,
      child: PrefText(
        prefDanmakuKeywords,
        l10n.danmakuKeywordsHint,
        maxLines: 3,
      ),
    ),
  ),
  if (danmakuPatterns(ref.watch(danmakuFilterProvider).keywords).invalid)
    InfoBar(
      title: Text(l10n.danmakuBadRegex),
      severity: InfoBarSeverity.warning,
    ),
];
