// Choosing version, audio and subtitles before playback, plus the technical cards for every
// version and track. The choice travels with the play action; only the version is remembered.
import '../../core/widgets/glass_menu.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/emby/models/media_stream.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/section_rail.dart';
import '../../core/widgets/media.dart' show SectionTitle, pageInset;
import '../../player/playback_logic.dart';
import '../../player/player_prefs.dart' show versionKey;
import '../../core/servers/servers.dart';
import 'detail_text.dart';

/// The selection for one item, read by the play buttons. Persists only the version;
/// audio and subtitles start from the source's defaults on every visit.
final detailSelectionProvider = NotifierProvider.autoDispose
    .family<DetailSelection, PlaybackSelection, String>(
      DetailSelection.new,
      dependencies: [currentServerProvider],
    );

class DetailSelection extends Notifier<PlaybackSelection> {
  DetailSelection(this.itemId);
  final String itemId;

  @override
  PlaybackSelection build() => PlaybackSelection(
    sourceId:
        ref
                .read(stateBoxProvider)
                .get(versionKey(ref.watch(currentServerProvider)?.id, itemId))
            as String?,
  );

  void _set(PlaybackSelection value) => state = value;

  void chooseSource(String sourceId) {
    ref
        .read(stateBoxProvider)
        .put(versionKey(ref.read(currentServerProvider)?.id, itemId), sourceId);
    // Stream indexes only make sense inside one version, so the tracks go back to defaults.
    _set(PlaybackSelection(sourceId: sourceId));
  }

  void chooseAudio(int index) => _set(
    PlaybackSelection(
      sourceId: state.sourceId,
      audioIndex: index,
      subtitleIndex: state.subtitleIndex,
    ),
  );

  void chooseSubtitle(int index) => _set(
    PlaybackSelection(
      sourceId: state.sourceId,
      audioIndex: state.audioIndex,
      subtitleIndex: index,
    ),
  );
}

/// A compact row of version, audio and subtitle menus shown beside the play button.
/// A series has no tracks of its own, so it shows nothing.
class PlaybackSelectors extends ConsumerWidget {
  const PlaybackSelectors({super.key, required this.item});
  final BaseItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (item.type == 'Series') return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    if (item.mediaSources.isEmpty) {
      return _selectorLayout([
        _SelectMenu(
          icon: FluentIcons.switch_widget,
          tooltip: l10n.playerVersion,
          label: '—',
        ),
        _SelectMenu(
          icon: FluentIcons.music_note,
          tooltip: l10n.mediaAudio,
          label: '—',
        ),
      ]);
    }
    final selection = ref.watch(detailSelectionProvider(item.id));
    final source = chooseSource(item.mediaSources, selection.sourceId);
    final audio = audioStreams(source);
    final subtitles = subtitleStreams(source);
    final tracks = resolveSelection(source, selection);
    final controller = ref.read(detailSelectionProvider(item.id).notifier);

    MenuFlyoutItem choice(String text, bool selected, VoidCallback onPressed) =>
        MenuFlyoutItem(
          selected: selected,
          leading: Icon(
            FluentIcons.check_mark,
            size: 12,
            color: selected ? null : const Color(0x00000000),
          ),
          text: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: onPressed,
        );

    String labelOf(List<MediaStream> streams, int? index, String fallback) =>
        streams.where((s) => s.index == index).firstOrNull?.label ?? fallback;

    return _selectorLayout([
      _SelectMenu(
        icon: FluentIcons.switch_widget,
        tooltip: l10n.playerVersion,
        label: _sourceTitle(context, source, item.mediaSources.indexOf(source)),
        items: item.mediaSources.length < 2
            ? null
            : () => [
                for (final (index, option) in item.mediaSources.indexed)
                  choice(
                    _sourceTitle(context, option, index),
                    option.id == source.id,
                    () => controller.chooseSource(option.id),
                  ),
              ],
      ),
      _SelectMenu(
        icon: FluentIcons.music_note,
        tooltip: l10n.mediaAudio,
        label: labelOf(audio, tracks.audio, audio.firstOrNull?.label ?? '—'),
        items: audio.length < 2
            ? null
            : () => [
                for (final stream in audio)
                  choice(
                    stream.label,
                    stream.index == tracks.audio,
                    () => controller.chooseAudio(stream.index),
                  ),
              ],
      ),
      if (subtitles.isNotEmpty)
        _SelectMenu(
          icon: FluentIcons.closed_caption,
          tooltip: l10n.mediaSubtitles,
          label: tracks.subtitle == null
              ? l10n.playerSubtitleOff
              : labelOf(subtitles, tracks.subtitle, l10n.mediaSubtitles),
          items: () => [
            choice(
              l10n.playerSubtitleOff,
              tracks.subtitle == null,
              () => controller.chooseSubtitle(-1),
            ),
            for (final stream in subtitles)
              choice(
                stream.label,
                stream.index == tracks.subtitle,
                () => controller.chooseSubtitle(stream.index),
              ),
          ],
        ),
    ]);
  }
}

Widget _selectorLayout(List<Widget> menus) => LayoutBuilder(
  builder: (context, box) {
    if (box.maxWidth <
        730 * (MediaQuery.textScalerOf(context).scale(14) / 14)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          for (final menu in menus)
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: menu,
              ),
            ),
        ],
      );
    }
    return Row(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, menu) in menus.indexed)
          Expanded(flex: i == 0 ? 3 : 2, child: menu),
      ],
    );
  },
);

String sourceSummary(MediaSourceInfo source) {
  final video = source.mediaStreams.where((s) => s.isVideo).firstOrNull;
  return [
    if (video?.height != null) '${video!.height}p',
    if (video?.codec != null) video!.codec!.toUpperCase(),
    if (source.size != null) _size(source.size!),
    if (source.bitrate != null)
      '${(source.bitrate! / 1e6).toStringAsFixed(1)} Mbps',
    if (source.container != null) source.container!.toUpperCase(),
  ].join('  ·  ');
}

class _SelectMenu extends StatefulWidget {
  const _SelectMenu({
    required this.icon,
    required this.tooltip,
    required this.label,
    this.items,
  });
  final IconData icon;
  final String tooltip;
  final String label;
  final List<MenuFlyoutItemBase> Function()? items;

  @override
  State<_SelectMenu> createState() => _SelectMenuState();
}

class _SelectMenuState extends State<_SelectMenu> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: SealSpace.xs,
    children: [
      Text(
        widget.tooltip,
        style: const TextStyle(color: SealColors.textSecondary, fontSize: 13),
      ),
      FlyoutTarget(
        controller: _controller,
        child: Button(
          onPressed: widget.items == null
              ? null
              : () => _controller.showFlyout<void>(
                  placementMode: FlyoutPlacementMode.bottomLeft,
                  builder: (context) => GlassMenu(items: widget.items!()),
                ),
          child: Row(
            spacing: SealSpace.sm,
            children: [
              Icon(widget.icon, size: 13),
              Expanded(
                child: Text(
                  widget.label,
                  textAlign: TextAlign.start,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.items == null
                        ? SealColors.textSecondary
                        : null,
                  ),
                ),
              ),
              if (widget.items != null)
                const Icon(FluentIcons.chevron_down, size: 10),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Read-only technical details. The selectors above change the active tracks.
/// The selected version, audio and subtitle lines carry the same badge.
class PlaybackTechCards extends ConsumerWidget {
  const PlaybackTechCards({super.key, required this.item});
  final BaseItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (item.mediaSources.isEmpty || item.type == 'Series') {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final selection = ref.watch(detailSelectionProvider(item.id));
    final source = chooseSource(item.mediaSources, selection.sourceId);
    final tracks = resolveSelection(source, selection);

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth - 2 * pageInset).clamp(1.0, 288.0);
        final height =
            68 + 19 * MediaQuery.textScalerOf(context).scale(14) * 1.43;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(l10n.sectionMediaInfo),
            for (final (index, option) in item.mediaSources.indexed)
              Builder(
                builder: (context) {
                  final current = option.id == source.id;
                  final videos = option.mediaStreams
                      .where((s) => s.isVideo)
                      .toList();
                  final video = videos.length == 1
                      ? videos.single
                      : videos.where((s) => s.isDefault).singleOrNull;
                  final facts = _sourceFacts(l10n, option);
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(
                      pageInset,
                      0,
                      pageInset,
                      SealSpace.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: SealSpace.md,
                      children: [
                        Wrap(
                          spacing: SealSpace.md,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _sourceTitle(context, option, index),
                              style: FluentTheme.of(
                                context,
                              ).typography.bodyStrong,
                            ),
                            if (current) _selectionBadge(context),
                          ],
                        ),
                        if (facts.isNotEmpty)
                          Text(
                            facts.join('  ·  '),
                            style: const TextStyle(
                              color: SealColors.textSecondary,
                            ),
                          ),
                        for (final (name, icon, streams) in [
                          (l10n.mediaVideo, FluentIcons.video, videos),
                          (
                            l10n.mediaAudio,
                            FluentIcons.music_note,
                            option.audioStreams,
                          ),
                          (
                            l10n.mediaSubtitles,
                            FluentIcons.closed_caption,
                            option.subtitleStreams,
                          ),
                        ])
                          if (streams.isNotEmpty) ...[
                            Text(
                              name,
                              style: FluentTheme.of(
                                context,
                              ).typography.bodyStrong,
                            ),
                            SectionRail(
                              key: ValueKey(
                                'tracks-${option.id}-${streams.first.type.wire}',
                              ),
                              height: height,
                              padding: EdgeInsets.zero,
                              itemCount: streams.length,
                              itemBuilder: (_, i) {
                                final stream = streams[i];
                                final selected =
                                    current &&
                                    (stream.isVideo
                                        ? identical(stream, video)
                                        : stream.isAudio
                                        ? stream.index == tracks.audio
                                        : stream.index == tracks.subtitle ||
                                              stream.index == tracks.secondary);
                                return SizedBox(
                                  key: ValueKey(
                                    'track-${option.id}-${stream.type.wire}-${stream.index}',
                                  ),
                                  width: width,
                                  child: _TrackCard(
                                    title: name,
                                    icon: icon,
                                    stream: stream,
                                    selected: selected,
                                  ),
                                );
                              },
                            ),
                          ],
                        if (current &&
                            option.subtitleStreams.isNotEmpty &&
                            tracks.subtitle == null)
                          Text(
                            '${l10n.mediaSubtitles}: ${l10n.playerSubtitleOff}',
                          ),
                        if (current && option.subtitleStreams.length > 1)
                          Text(
                            '${l10n.playerSecondSubtitle}: ${option.subtitleStreams.where((s) => s.index == tracks.secondary).firstOrNull?.label ?? l10n.playerSubtitleOff}',
                          ),
                      ],
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

/// The version's own name, or what it shows when the server left it unnamed. Never a URL.
String _sourceTitle(BuildContext context, MediaSourceInfo source, int index) {
  final name = source.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  final video = source.mediaStreams.where((s) => s.isVideo).firstOrNull;
  final facts = [
    if (video?.width != null && video?.height != null)
      '${video!.width}×${video.height}',
    if (video?.codec != null) video!.codec!.toUpperCase(),
  ];
  return facts.isEmpty
      ? detailText(context, '版本 ${index + 1}', 'Version ${index + 1}')
      : facts.join(' ');
}

Widget _selectionBadge(BuildContext context) => DecoratedBox(
  decoration: const ShapeDecoration(
    color: SealColors.glassHover,
    shape: StadiumBorder(),
  ),
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        const Icon(FluentIcons.check_mark, size: 10),
        Text(
          detailText(context, '当前选择', 'Current selection'),
          style: const TextStyle(fontSize: 12),
        ),
      ],
    ),
  ),
);

class _TrackCard extends StatelessWidget {
  const _TrackCard({
    required this.title,
    required this.icon,
    required this.stream,
    required this.selected,
  });
  final String title;
  final IconData icon;
  final MediaStream stream;
  final bool selected;
  @override
  Widget build(BuildContext context) => WindowGlass(
    radius: 16,
    blur: false,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(icon, size: 16),
                  Text(
                    title,
                    style: FluentTheme.of(context).typography.bodyStrong,
                  ),
                ],
              ),
              if (selected) _selectionBadge(context),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              child: SelectableText(
                _trackDetails(context, stream),
                style: const TextStyle(fontSize: 14, height: 1.43),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

String _size(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(2)} GB';
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

List<String> _sourceFacts(AppLocalizations l10n, MediaSourceInfo source) => [
  if (source.container != null) source.container!.toUpperCase(),
  if (source.size != null) _size(source.size!),
  if (source.bitrate != null)
    '${(source.bitrate! / 1e6).toStringAsFixed(1)} Mbps',
  if (source.audioStreams.isNotEmpty)
    '${source.audioStreams.length} ${l10n.mediaAudio}',
  if (source.subtitleStreams.isNotEmpty)
    '${source.subtitleStreams.length} ${l10n.mediaSubtitles}',
];

/// Only presentation fields belong here, never raw JSON, paths or URLs.
String _trackDetails(BuildContext context, MediaStream s) {
  final fps = s.averageFrameRate ?? s.realFrameRate;
  final rows = [
    ('类型', 'Type', s.type.wire),
    ('索引', 'Index', s.index >= 0 ? s.index : null),
    ('显示标题', 'Display title', s.displayTitle),
    ('标题', 'Title', s.title),
    ('显示语言', 'Display language', s.displayLanguage),
    ('语言', 'Language', s.language),
    ('编码器', 'Codec', s.codec),
    (
      '码率',
      'Bitrate',
      s.bitRate == null
          ? null
          : '${(s.bitRate! / 1e6).toStringAsFixed(1)} Mbps',
    ),
    ('动态范围', 'Dynamic range', s.videoRange),
    ('位深度', 'Bit depth', s.bitDepth),
    ('像素格式', 'Pixel format', s.pixelFormat),
    ('宽度', 'Width', s.width),
    ('高度', 'Height', s.height),
    ('长宽比', 'Aspect ratio', s.aspectRatio),
    ('帧率', 'Frame rate', fps),
    ('配置', 'Profile', s.profile),
    ('视频类型', 'Video type', s.videoType != s.videoRange ? s.videoType : null),
    ('色彩空间', 'Color space', s.colorSpace),
    ('传递特性', 'Transfer', s.colorTransfer),
    ('原色', 'Primaries', s.colorPrimaries),
    ('声道数', 'Channels', s.channels),
    ('默认', 'Default', s.isDefault),
    ('外部', 'External', s.isExternal),
    if (s.isSubtitle && s.isForced) ('强制', 'Forced', true),
  ];
  return [
    for (final (zh, en, value) in rows)
      if (value != null && '$value'.trim().isNotEmpty)
        '${detailText(context, zh, en)}: $value',
  ].join('\n');
}
