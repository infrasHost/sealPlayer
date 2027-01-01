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
import '../../core/router/window_chrome.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/section_rail.dart';
import '../home/home_page.dart' show resumeProvider;
import '../servers/server_dialog.dart';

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
        builder: (context) => ServerDialog(
          onClose: () => Navigator.pop(context),
          title: AppLocalizations.of(context).removeContinueFailed,
          content: Text(message),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context).close),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context).removeContinue;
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
              Flexible(
                child: Text(AppLocalizations.of(context).removedContinue),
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
            children: [
              const Icon(FluentIcons.remove, size: 14),
              Flexible(child: Text(label)),
            ],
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
  Widget build(BuildContext context) => ServerDialog(
    title: widget.title ?? AppLocalizations.of(context).directLink,
    onClose: () => Navigator.pop(context),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.md,
      children: [
        Text(
          AppLocalizations.of(context).directLinkHint,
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
                  ? AppLocalizations.of(context).copied
                  : AppLocalizations.of(context).copy,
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
          title: Text(AppLocalizations.of(context).directLinkWarning),
        ),
      ],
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
                  ? AppLocalizations.of(context).hide
                  : AppLocalizations.of(context).show,
            ),
          ],
        ),
      ),
      Button(
        onPressed: () => Navigator.pop(context),
        child: Text(AppLocalizations.of(context).close),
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
      message: AppLocalizations.of(context).directLink,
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

EmbyImage chapterArtwork(BaseItem item, int index) {
  final chapter = item.chapters[index];
  return EmbyImage(
    itemId: item.id,
    tag: chapter.imageTag,
    type: 'Chapter/${chapter.chapterIndex ?? index}',
    width: 440,
  );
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
    final height = 138 + MediaQuery.textScalerOf(context).scale(58);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(AppLocalizations.of(context).playerChapters),
        SizedBox(
          height: height,
          child: SectionRail(
            height: height,
            itemCount: item.chapters.length,
            itemBuilder: (context, index) {
              final chapter = item.chapters[index];
              final start = chapter.startPositionTicks;
              final callback = onStart;
              return HoverButton(
                onPressed: () => callback != null
                    ? callback(start)
                    : context.pushMedia(playPath(item.id, startTicks: start)),
                builder: (context, states) => FocusBorder(
                  focused: states.isFocused,
                  style: const FocusThemeData(
                    borderRadius: BorderRadius.all(
                      Radius.circular(SealRadius.md),
                    ),
                  ),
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
                                  chapterArtwork(item, index),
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
                                ? AppLocalizations.of(
                                    context,
                                  ).chapterNumber(index + 1)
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
    'Director' => AppLocalizations.of(context).director,
    'Writer' => AppLocalizations.of(context).writer,
    'Producer' => AppLocalizations.of(context).producer,
    _ => null,
  };
}

EmbyImage personArtwork(Person person) => EmbyImage(
  itemId: person.id,
  tag: person.primaryImageTag,
  width: 240,
  icon: FluentIcons.contact,
);

/// Cast and crew with the played role; tapping opens the person unless
/// [onPersonTap] handles it.
class PeopleSection extends StatelessWidget {
  const PeopleSection({super.key, required this.people, this.onPersonTap});

  final List<Person> people;
  final ValueChanged<Person>? onPersonTap;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    final height = 90 + MediaQuery.textScalerOf(context).scale(76);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(AppLocalizations.of(context).castCrew),
        SizedBox(
          height: height,
          child: SectionRail(
            height: height,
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
                  style: const FocusThemeData(
                    borderRadius: BorderRadius.all(
                      Radius.circular(SealRadius.md),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SealSpace.xs,
                    ),
                    child: SizedBox(
                      width: 120,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        spacing: SealSpace.xs,
                        children: [
                          SizedBox.square(
                            dimension: 90,
                            child: ClipOval(child: personArtwork(person)),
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
                              textAlign: TextAlign.center,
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
        SectionTitle(AppLocalizations.of(context).studios),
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
                WindowGlass(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SealSpace.lg,
                      vertical: SealSpace.sm,
                    ),
                    child: Text(name),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class DetailOverviewText extends StatelessWidget {
  const DetailOverviewText({
    super.key,
    required this.text,
    required this.expanded,
    required this.onToggle,
  });

  final String text;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final preview = text.characters.take(150).toString();
    final truncated = !expanded && preview != text;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: SealSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            truncated ? '$preview…' : text,
            onTap: truncated ? onToggle : null,
            style: const TextStyle(fontSize: 15, height: 1.55),
          ),
          if (preview != text)
            HyperlinkButton(
              onPressed: onToggle,
              child: Text(
                truncated ? l10n.overviewExpand : l10n.overviewCollapse,
              ),
            ),
        ],
      ),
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

Future<void> openExternalLink(BuildContext context, String url) async {
  if (await openExternalUrl(url)) return;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => ServerDialog(
      onClose: () => Navigator.pop(context),
      title: AppLocalizations.of(context).linkFailed,
      content: SelectableText(url),
      actions: [
        Button(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context).close),
        ),
      ],
    ),
  );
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
    await openExternalLink(context, url);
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
        SectionTitle(AppLocalizations.of(context).externalLinks),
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
                Button(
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
