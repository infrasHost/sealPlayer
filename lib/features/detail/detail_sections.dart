// Reusable detail-page sections that a page wires in with callbacks.
//
// The sections own presentation and the small default actions; the page owns
// routing and refreshing its item after a write.
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/emby_client.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/emby/ticks.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/section_rail.dart';
import '../home/home_page.dart' show resumeProvider;
import 'detail_text.dart';

// --- Continue Watching -----------------------------------------------------

/// Drops [item] from Continue Watching. The server keeps the progress; only the
/// row entry is hidden. The home row is refreshed here, [onRemoved] lets the
/// page reload its own item data.
class RemoveFromContinueWatchingButton extends ConsumerStatefulWidget {
  const RemoveFromContinueWatchingButton({
    super.key,
    required this.item,
    this.onRemoved,
  });

  final BaseItem item;
  final VoidCallback? onRemoved;

  @override
  ConsumerState<RemoveFromContinueWatchingButton> createState() =>
      _RemoveFromContinueWatchingButtonState();
}

class _RemoveFromContinueWatchingButtonState
    extends ConsumerState<RemoveFromContinueWatchingButton> {
  var _busy = false;
  var _done = false;

  Future<void> _remove() async {
    if (_busy || _done) return;
    final client = ref.read(embyProvider);
    if (client == null) return;
    // Captured before the await: the State's ref is unusable once this page is
    // popped, but the home row must still be refreshed.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _busy = true);
    try {
      await client.hideFromResume(widget.item.id);
      try {
        final server = container.read(currentServerProvider);
        // Same key cachedItems uses for the home row, so the stale entry cannot
        // flash back before the refetch.
        if (server != null) {
          await container.read(cacheBoxProvider).delete('${server.id}|resume');
        }
      } on Object {
        // The server list and cache box are not open in tests and early startup;
        // the provider still refetches.
      }
      container.invalidate(resumeProvider);
      widget.onRemoved?.call();
      if (mounted) {
        setState(() {
          _busy = false;
          _done = true;
        });
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final message = describeError(AppLocalizations.of(context), error);
      await showDialog<void>(
        context: context,
        builder: (context) => ContentDialog(
          title: Text(detailText(context, '移除失败', 'Could not remove')),
          content: Text(message),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context),
              child: Text(detailText(context, '关闭', 'Close')),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = detailText(
      context,
      '从继续观看中移除',
      'Remove from Continue Watching',
    );
    if (_done) {
      return Tooltip(
        message: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: SealSpace.sm),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: SealSpace.sm,
            children: [
              const Icon(
                FluentIcons.check_mark,
                size: 14,
                color: SealColors.success,
              ),
              Text(
                detailText(
                  context,
                  '已从继续观看中移除',
                  'Removed from Continue Watching',
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Tooltip(
      message: label,
      child: Button(
        onPressed: _busy ? null : _remove,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: SealSpace.sm,
            children: [const Icon(FluentIcons.remove, size: 14), Text(label)],
          ),
        ),
      ),
    );
  }
}

// --- Direct links ----------------------------------------------------------

/// The address a configured external player can open, for one version.
String directLinkFor(
  EmbyClient client,
  String itemId,
  MediaSourceInfo source,
) => client.buildStreamUrl(itemId, source);

/// What the masked field shows: scheme and host only, never userinfo, path,
/// query or fragment (any of them may carry a token or signature).
String maskUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null ||
      uri.host.isEmpty ||
      (uri.scheme != 'http' && uri.scheme != 'https')) {
    return '••••••••••••';
  }
  final origin = uri.hasPort
      ? '${uri.scheme}://${uri.host}:${uri.port}'
      : '${uri.scheme}://${uri.host}';
  final hasTail = uri.path.isNotEmpty || uri.hasQuery || uri.hasFragment;
  return hasTail ? '$origin/••••••••' : origin;
}

/// A dimmed, barrier-dismissible dialog with a masked read-only field, a reveal
/// toggle, copy of the full address, and what holding the link means.
Future<void> showDirectLinkDialog(
  BuildContext context, {
  required String url,
  String? title,
}) => showDialog<void>(
  context: context,
  barrierDismissible: true,
  builder: (_) => _DirectLinkDialog(url: url, title: title),
);

class _DirectLinkDialog extends StatefulWidget {
  const _DirectLinkDialog({required this.url, this.title});

  final String url;
  final String? title;

  @override
  State<_DirectLinkDialog> createState() => _DirectLinkDialogState();
}

class _DirectLinkDialogState extends State<_DirectLinkDialog> {
  late final TextEditingController _field;
  var _revealed = false;
  var _copied = false;

  @override
  void initState() {
    super.initState();
    _field = TextEditingController(text: maskUrl(widget.url));
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _revealed = !_revealed;
      _field.text = _revealed ? widget.url : maskUrl(widget.url);
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.url));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => ContentDialog(
    title: Text(
      widget.title ?? detailText(context, '播放直链', 'Playback direct link'),
    ),
    content: SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.md,
        children: [
          Text(
            detailText(
              context,
              '可在外部播放器中打开这个版本。默认只显示地址来源。',
              'This version can be opened in an external player. Only the address origin is shown by default.',
            ),
            style: const TextStyle(color: SealColors.textSecondary),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: SealSpace.sm,
            children: [
              Expanded(
                child: TextBox(controller: _field, readOnly: true, maxLines: 3),
              ),
              Tooltip(
                message: _copied
                    ? detailText(context, '已复制', 'Copied')
                    : detailText(context, '复制', 'Copy'),
                child: IconButton(
                  icon: Icon(
                    _copied ? FluentIcons.check_mark : FluentIcons.copy,
                    size: 16,
                  ),
                  onPressed: _copy,
                ),
              ),
            ],
          ),
          InfoBar.warning(
            title: Text(
              detailText(
                context,
                '链接内含访问令牌或签名，拿到它的人无需登录即可访问；服务器地址或令牌变化后链接失效。',
                'The link contains an access token or signature. Anyone who has it can open the file without '
                    'signing in, and it stops working when the server address or token changes.',
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      Button(
        onPressed: _toggle,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: SealSpace.sm,
          children: [
            Icon(_revealed ? FluentIcons.hide : FluentIcons.view, size: 14),
            Text(
              _revealed
                  ? detailText(context, '隐藏', 'Hide')
                  : detailText(context, '显示', 'Show'),
            ),
          ],
        ),
      ),
      Button(
        onPressed: () => Navigator.pop(context),
        child: Text(detailText(context, '关闭', 'Close')),
      ),
    ],
  );
}

/// Opens the direct-link dialog for [url]; disabled while it is null (before a
/// version is selected).
class DirectLinkButton extends StatelessWidget {
  const DirectLinkButton({super.key, required this.url, this.title});

  final String? url;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final value = url;
    return Tooltip(
      message: detailText(context, '播放直链', 'Playback direct link'),
      child: IconButton(
        icon: const Icon(FluentIcons.link, size: 16),
        onPressed: value == null
            ? null
            : () => showDirectLinkDialog(context, url: value, title: title),
      ),
    );
  }
}

// --- Chapters --------------------------------------------------------------

String _chapterTime(int ticks) {
  final duration = ticksToDuration(ticks);
  final minutes = duration.inMinutes % 60;
  final seconds = duration.inSeconds % 60;
  final hh = duration.inHours;
  return hh > 0
      ? '$hh:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}'
      : '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Chapter thumbnails; [onStart] receives the chapter's start ticks. Without it
/// the player opens at that chapter.
class ChaptersSection extends StatelessWidget {
  const ChaptersSection({super.key, required this.item, this.onStart});

  final BaseItem item;
  final ValueChanged<int>? onStart;

  @override
  Widget build(BuildContext context) {
    if (item.chapters.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(detailText(context, '章节', 'Chapters')),
        SizedBox(
          height: 196,
          child: SectionRail(
            height: 196,
            itemCount: item.chapters.length,
            itemBuilder: (context, index) {
              final chapter = item.chapters[index];
              final start = chapter.startPositionTicks;
              final imageIndex = chapter.chapterIndex ?? index;
              final callback = onStart;
              return HoverButton(
                onPressed: () => callback != null
                    ? callback(start)
                    : context.pushMedia(playPath(item.id, startTicks: start)),
                builder: (context, states) => FocusBorder(
                  focused: states.isFocused,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SealSpace.xs,
                    ),
                    child: SizedBox(
                      width: 220,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: SealSpace.xs,
                        children: [
                          SizedBox(
                            height: 138,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                SealRadius.md,
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  EmbyImage(
                                    itemId: item.id,
                                    tag: chapter.imageTag,
                                    type: 'Chapter/$imageIndex',
                                    width: 440,
                                  ),
                                  Align(
                                    alignment: Alignment.bottomLeft,
                                    child: Container(
                                      margin: const EdgeInsets.all(
                                        SealSpace.sm,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: SealSpace.sm,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: SealColors.scrim,
                                        borderRadius: BorderRadius.circular(
                                          SealRadius.sm,
                                        ),
                                      ),
                                      child: Text(
                                        _chapterTime(start),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Text(
                            chapter.name.isEmpty
                                ? detailText(
                                    context,
                                    '章节 ${index + 1}',
                                    'Chapter ${index + 1}',
                                  )
                                : chapter.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// --- People ----------------------------------------------------------------

String? _roleOf(BuildContext context, Person person) {
  final role = person.role?.trim();
  if (role != null && role.isNotEmpty) return role;
  return switch (person.type) {
    'Director' => detailText(context, '导演', 'Director'),
    'Writer' => detailText(context, '编剧', 'Writer'),
    'Producer' => detailText(context, '制片', 'Producer'),
    _ => null,
  };
}

/// Cast and crew with the played role; tapping opens the person unless
/// [onPersonTap] handles it.
class PeopleSection extends StatelessWidget {
  const PeopleSection({super.key, required this.people, this.onPersonTap});

  final List<Person> people;
  final ValueChanged<Person>? onPersonTap;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(detailText(context, '演职员', 'Cast & crew')),
        SizedBox(
          height: 250,
          child: SectionRail(
            height: 250,
            itemCount: people.length,
            itemBuilder: (context, index) {
              final person = people[index];
              final role = _roleOf(context, person);
              final callback = onPersonTap;
              return HoverButton(
                onPressed: () => callback != null
                    ? callback(person)
                    : openItem(context, person.toBaseItem()),
                builder: (context, states) => FocusBorder(
                  focused: states.isFocused,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SealSpace.xs,
                    ),
                    child: SizedBox(
                      width: 120,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: SealSpace.xs,
                        children: [
                          SizedBox(
                            height: 180,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                SealRadius.md,
                              ),
                              child: EmbyImage(
                                itemId: person.id,
                                tag: person.primaryImageTag,
                                width: 240,
                                icon: FluentIcons.contact,
                              ),
                            ),
                          ),
                          Text(
                            person.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (role != null)
                            Text(
                              role,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: SealColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// --- Studios ---------------------------------------------------------------

/// Studio names only.
class StudiosSection extends StatelessWidget {
  const StudiosSection({super.key, required this.studios});

  final List<String> studios;

  @override
  Widget build(BuildContext context) {
    final names = [
      for (final name in studios) name.trim(),
    ].where((name) => name.isNotEmpty).toSet().toList();
    if (names.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(detailText(context, '工作室', 'Studios')),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            pageInset,
            0,
            pageInset,
            SealSpace.lg,
          ),
          child: Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: [
              for (final name in names)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SealSpace.md,
                    vertical: SealSpace.xs,
                  ),
                  decoration: BoxDecoration(
                    color: SealColors.surfaceHigh,
                    border: Border.all(color: SealColors.divider),
                    borderRadius: BorderRadius.circular(SealRadius.sm),
                  ),
                  child: Text(
                    name,
                    style: const TextStyle(color: SealColors.textSecondary),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// --- External links --------------------------------------------------------

/// Only plain web links leave the app; anything else stays put.
bool isSafeExternalUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null &&
      uri.host.isNotEmpty &&
      (uri.scheme == 'http' || uri.scheme == 'https');
}

/// Opens [url] in the default browser. Never logs the address.
Future<bool> openExternalUrl(String url) async {
  if (!isSafeExternalUrl(url)) return false;
  try {
    await Process.start('explorer.exe', [
      url.trim(),
    ], mode: ProcessStartMode.detached);
    return true;
  } on Object {
    return false;
  }
}

/// Links that came with the item, filtered to http(s).
class ExternalLinksSection extends StatelessWidget {
  const ExternalLinksSection({super.key, required this.links, this.onOpen});

  final List<ExternalUrl> links;
  final Future<void> Function(String url)? onOpen;

  Future<void> _open(BuildContext context, String url) async {
    final handler = onOpen;
    if (handler != null) {
      await handler(url);
      return;
    }
    if (await openExternalUrl(url)) return;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(detailText(context, '无法打开链接', 'Could not open link')),
        content: SelectableText(url),
        actions: [
          Button(
            onPressed: () => Navigator.pop(context),
            child: Text(detailText(context, '关闭', 'Close')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final safe = [
      for (final link in links)
        if (isSafeExternalUrl(link.url)) link,
    ];
    if (safe.isEmpty) return const SizedBox.shrink();
    String label(ExternalUrl link) {
      final name = link.name.trim();
      return name.isNotEmpty ? name : Uri.parse(link.url.trim()).host;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(detailText(context, '外部链接', 'External links')),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            pageInset,
            0,
            pageInset,
            SealSpace.lg,
          ),
          child: Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: [
              for (final link in safe)
                HyperlinkButton(
                  onPressed: () => _open(context, link.url.trim()),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: SealSpace.sm,
                    children: [
                      const Icon(FluentIcons.link, size: 14),
                      Text(label(link)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
