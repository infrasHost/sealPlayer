// Choosing version, audio and subtitles before playback, plus the technical cards for every
// version and track. The choice travels with the play action; only the version is remembered.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/emby/models/media_stream.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart' show SectionTitle, pageInset;
import '../../player/playback_logic.dart';
import 'detail_text.dart';

/// The selection for one item, read by the play buttons. Persists only the version;
/// audio and subtitles start from the source's defaults on every visit.
final detailSelectionProvider =
    NotifierProvider.autoDispose.family<DetailSelection, PlaybackSelection, String>(DetailSelection.new);

class DetailSelection extends Notifier<PlaybackSelection> {
  DetailSelection(this.itemId);
  final String itemId;

  @override
  PlaybackSelection build() => PlaybackSelection(sourceId: ref.read(stateBoxProvider).get('version.$itemId') as String?);

  void _set(PlaybackSelection value) => state = value;

  void chooseSource(String sourceId) {
    ref.read(stateBoxProvider).put('version.$itemId', sourceId);
    // Stream indexes only make sense inside one version, so the tracks go back to defaults.
    _set(PlaybackSelection(sourceId: sourceId));
  }

  void chooseAudio(int index) => _set(PlaybackSelection(
        sourceId: state.sourceId,
        audioIndex: index,
        subtitleIndex: state.subtitleIndex,
        secondaryIndex: state.secondaryIndex,
      ));

  /// Passing an index used as the secondary line clears the secondary.
  void chooseSubtitle(int index) => _set(PlaybackSelection(
        sourceId: state.sourceId,
        audioIndex: state.audioIndex,
        subtitleIndex: index,
        secondaryIndex: state.secondaryIndex == index ? null : state.secondaryIndex,
      ));

  /// -1 turns the second line off. The line the new secondary takes over is cleared,
  /// but a still-defaulted primary stays on its default.
  void chooseSecondary(int index) => _set(PlaybackSelection(
        sourceId: state.sourceId,
        audioIndex: state.audioIndex,
        subtitleIndex: index >= 0 && state.subtitleIndex == index ? null : state.subtitleIndex,
        secondaryIndex: index,
      ));
}

/// A compact row of version, audio and subtitle menus shown beside the play button.
/// A series has no tracks of its own, so it shows nothing.
class PlaybackSelectors extends ConsumerWidget {
  const PlaybackSelectors({super.key, required this.item});
  final BaseItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (item.mediaSources.isEmpty || item.type == 'Series') return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final selection = ref.watch(detailSelectionProvider(item.id));
    final source = chooseSource(item.mediaSources, selection.sourceId);
    final audio = audioStreams(source);
    final subtitles = subtitleStreams(source);
    final tracks = resolveSelection(source, selection);
    final controller = ref.read(detailSelectionProvider(item.id).notifier);

    MenuFlyoutItem choice(String text, bool selected, VoidCallback onPressed) => MenuFlyoutItem(
          leading: Icon(FluentIcons.check_mark, size: 12, color: selected ? null : const Color(0x00000000)),
          text: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: onPressed,
        );

    String labelOf(List<MediaStream> streams, int? index, String fallback) =>
        streams.where((s) => s.index == index).firstOrNull?.label ?? fallback;

    return Wrap(
      spacing: SealSpace.sm,
      runSpacing: SealSpace.sm,
      children: [
        if (item.mediaSources.length > 1)
          _SelectMenu(
            icon: FluentIcons.switch_widget,
            tooltip: l10n.playerVersion,
            label: _sourceTitle(context, source, item.mediaSources.indexOf(source)),
            items: () => [
              for (final (index, option) in item.mediaSources.indexed)
                choice(
                  _sourceTitle(context, option, index),
                  option.id == source.id,
                  () => controller.chooseSource(option.id),
                ),
            ],
          ),
        if (audio.length > 1)
          _SelectMenu(
            icon: FluentIcons.music_note,
            tooltip: l10n.mediaAudio,
            label: labelOf(audio, tracks.audio, l10n.mediaAudio),
            items: () => [
              for (final stream in audio) choice(stream.label, stream.index == tracks.audio, () => controller.chooseAudio(stream.index)),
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
              choice(l10n.playerSubtitleOff, tracks.subtitle == null, () => controller.chooseSubtitle(-1)),
              for (final stream in subtitles)
                choice(stream.label, stream.index == tracks.subtitle, () => controller.chooseSubtitle(stream.index)),
            ],
          ),
        if (subtitles.length > 1)
          _SelectMenu(
            icon: FluentIcons.subscript,
            tooltip: l10n.playerSecondSubtitle,
            label: tracks.secondary == null
                ? l10n.playerSubtitleOff
                : labelOf(subtitles, tracks.secondary, l10n.playerSecondSubtitle),
            items: () => [
              choice(l10n.playerSubtitleOff, tracks.secondary == null, () => controller.chooseSecondary(-1)),
              for (final stream in subtitles)
                if (stream.index != tracks.subtitle)
                  choice(stream.label, stream.index == tracks.secondary, () => controller.chooseSecondary(stream.index)),
            ],
          ),
      ],
    );
  }
}

class _SelectMenu extends StatefulWidget {
  const _SelectMenu({required this.icon, required this.tooltip, required this.label, required this.items});
  final IconData icon;
  final String tooltip;
  final String label;
  final List<MenuFlyoutItemBase> Function() items;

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
  Widget build(BuildContext context) => FlyoutTarget(
        controller: _controller,
        child: Tooltip(
          message: widget.tooltip,
          child: Button(
            onPressed: () => _controller.showFlyout<void>(
              placementMode: FlyoutPlacementMode.topLeft,
              builder: (context) => MenuFlyout(items: widget.items()),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.sm,
              children: [
                Icon(widget.icon, size: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const Icon(FluentIcons.chevron_down, size: 10),
              ],
            ),
          ),
        ),
      );
}

/// Every version and every track of the item as cards; clicking one selects it.
/// The selected version, audio and subtitle lines carry the same badge.
class PlaybackTechCards extends ConsumerWidget {
  const PlaybackTechCards({super.key, required this.item});
  final BaseItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (item.mediaSources.isEmpty || item.type == 'Series') return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final selection = ref.watch(detailSelectionProvider(item.id));
    final source = chooseSource(item.mediaSources, selection.sourceId);
    final tracks = resolveSelection(source, selection);
    final videos = source.mediaStreams.where((s) => s.isVideo).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(l10n.sectionMediaInfo),
        for (final (index, option) in item.mediaSources.indexed) ...[
          if (index > 0) const Padding(
            padding: EdgeInsets.fromLTRB(pageInset, SealSpace.sm, pageInset, 0),
            child: Divider(),
          ),
          _SubTitle(_sourceTitle(context, option, index)),
          _TrackCard(
            selected: option.id == source.id,
            badge: option.id == source.id,
            title: _sourceTitle(context, option, index),
            facts: _sourceFacts(l10n, option),
          ),
          if (videos.isNotEmpty) ...[
            _SubTitle(l10n.mediaVideo),
            for (final stream in videos)
              _TrackCard(title: stream.label, facts: _videoFacts(stream)),
          ],
          if (option.audioStreams.isNotEmpty) ...[
            _SubTitle(l10n.mediaAudio),
            for (final stream in option.audioStreams)
              _TrackCard(
                selected: option.id == source.id && stream.index == tracks.audio,
                badge: option.id == source.id && stream.index == tracks.audio,
                title: stream.label,
                facts: _audioFacts(stream),
              ),
          ],
          if (option.subtitleStreams.isNotEmpty) ...[
            _SubTitle(l10n.mediaSubtitles),
            if (option.id == source.id)
              _TrackCard(
                selected: tracks.subtitle == null,
                title: l10n.playerSubtitleOff,
                facts: const [],
              ),
            for (final stream in option.subtitleStreams)
              _TrackCard(
                selected: option.id == source.id && stream.index == tracks.subtitle,
                badge: option.id == source.id && stream.index == tracks.subtitle,
                title: stream.label,
                facts: _subtitleFacts(context, stream),
              ),
            if (option.subtitleStreams.length > 1) ...[
              _SubTitle(l10n.playerSecondSubtitle),
              if (option.id == source.id)
                _TrackCard(
                  selected: tracks.secondary == null,
                  title: l10n.playerSubtitleOff,
                  facts: const [],
                ),
              for (final stream in option.subtitleStreams)
                if (stream.index != tracks.subtitle)
                  _TrackCard(
                    selected: option.id == source.id && stream.index == tracks.secondary,
                    badge: option.id == source.id && stream.index == tracks.secondary,
                    title: stream.label,
                    facts: _subtitleFacts(context, stream),
                  ),
            ],
          ],
        ],
      ],
    );
  }
}

/// The version's own name, or what it shows when the server left it unnamed. Never a URL.
String _sourceTitle(BuildContext context, MediaSourceInfo source, int index) {
  final name = source.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  final video = source.mediaStreams.where((s) => s.isVideo).firstOrNull;
  final facts = [
    if (video?.width != null && video?.height != null) '${video!.width}×${video.height}',
    if (video?.codec != null) video!.codec!.toUpperCase(),
  ];
  return facts.isEmpty ? detailText(context, '版本 ${index + 1}', 'Version ${index + 1}') : facts.join(' ');
}

class _SubTitle extends StatelessWidget {
  const _SubTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(pageInset, SealSpace.md, pageInset, SealSpace.sm),
        child: Text(text, style: const TextStyle(color: SealColors.textSecondary, fontWeight: FontWeight.w600)),
      );
}

/// One line of technical facts. Cards never select; the menus above do. [badge] marks the
/// choice in use, [selected] only tints the line.
class _TrackCard extends StatelessWidget {
  const _TrackCard({required this.title, required this.facts, this.selected = false, this.badge = false});
  final bool selected;
  final bool badge;
  final String title;
  final List<String> facts;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, SealSpace.sm),
        padding: const EdgeInsets.all(SealSpace.md),
        decoration: BoxDecoration(
          color: selected ? SealColors.accentMuted.withValues(alpha: .18) : SealColors.card,
          border: Border.all(color: selected ? SealColors.accent : SealColors.divider),
          borderRadius: BorderRadius.circular(SealRadius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (facts.isNotEmpty)
                    Text(
                      facts.join('  ·  '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: SealColors.textSecondary),
                    ),
                ],
              ),
            ),
            if (badge)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: SealSpace.sm, vertical: 2),
                decoration: BoxDecoration(color: SealColors.accent, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  detailText(context, '当前选择版本', 'Current selection'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0B1230)),
                ),
              ),
          ],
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
      if (source.bitrate != null) '${(source.bitrate! / 1e6).toStringAsFixed(1)} Mbps',
      if (source.audioStreams.isNotEmpty) '${source.audioStreams.length} ${l10n.mediaAudio}',
      if (source.subtitleStreams.isNotEmpty) '${source.subtitleStreams.length} ${l10n.mediaSubtitles}',
    ];

List<String> _videoFacts(MediaStream stream) => [
      if (stream.width != null && stream.height != null) '${stream.width}×${stream.height}',
      if (stream.codec != null) stream.codec!.toUpperCase(),
      if (stream.profile != null) stream.profile!,
      if (stream.bitDepth != null) '${stream.bitDepth}-bit',
      if (stream.videoRange != null && stream.videoRange != 'SDR') stream.videoRange!,
      if (stream.videoType != null && stream.videoType != stream.videoRange) stream.videoType!,
      if (stream.pixelFormat != null) stream.pixelFormat!,
      if (stream.colorSpace != null) stream.colorSpace!,
      if (stream.colorTransfer != null) stream.colorTransfer!,
      if (stream.colorPrimaries != null) stream.colorPrimaries!,
    ];

List<String> _audioFacts(MediaStream stream) => [
      if (stream.codec != null) stream.codec!.toUpperCase(),
      if (stream.channels != null) '${stream.channels} ch',
      if (stream.language != null && stream.language!.isNotEmpty) stream.language!,
    ];

List<String> _subtitleFacts(BuildContext context, MediaStream stream) => [
      if (stream.codec != null) stream.codec!.toUpperCase(),
      if (stream.language != null && stream.language!.isNotEmpty) stream.language!,
      if (stream.isDefault) detailText(context, '默认', 'Default'),
      if (stream.isForced) detailText(context, '强制', 'Forced'),
      if (stream.isExternal) detailText(context, '外挂', 'External'),
    ];
