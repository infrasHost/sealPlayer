// Two search dialogs opened from the player: online subtitles, and the anime to take danmaku from.
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/content_placeholder.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref.dart';
import '../../core/storage/secret.dart';
import '../../core/theme/tokens.dart';
import '../danmaku/dandanplay.dart';
import '../player_prefs.dart';
import '../subtitles/online_subtitles.dart';

final secretOpenSubtitlesKey = Secret('openSubtitles.apiKey');
final secretAssrtToken = Secret('assrt.token');
final prefSubtitleProvider = Pref<String>('onlineSub.provider', 'assrt');
final prefSubtitleLanguage = Pref<String>('onlineSub.language', 'zh-CN');

const _languages = {'zh-CN': '简体中文', 'zh-TW': '繁體中文', 'en': 'English', 'ja': '日本語', 'ko': '한국어'};

String _message(AppLocalizations l10n, Object error) => switch (error) {
      SubtitleException(:final message) when message == 'rar' || message == '7z' => l10n.onlineSubArchive(message),
      SubtitleException(:final message) => message,
      _ => l10n.onlineSubFailed,
    };

/// Searches for a subtitle, downloads it, and pops with the path of the saved file.
class OnlineSubtitleDialog extends ConsumerStatefulWidget {
  const OnlineSubtitleDialog({super.key, required this.item, this.directory});
  final String? directory;
  final BaseItem item;

  @override
  ConsumerState<OnlineSubtitleDialog> createState() => _OnlineSubtitleDialogState();
}

class _OnlineSubtitleDialogState extends ConsumerState<OnlineSubtitleDialog> {
  late final _keyword = TextEditingController(text: subtitleKeyword(widget.item));
  late final _api = OnlineSubtitles(
    openSubtitlesKey: ref.read(secretOpenSubtitlesKey.provider),
    assrtToken: ref.read(secretAssrtToken.provider),
  );
  List<SubtitleResult>? _results;

  /// Files to choose from, after a result with more than one was opened.
  List<({String name, void Function() open})>? _choices;
  bool _busy = false;
  Object? _error;

  SubtitleProvider get _provider {
    final saved = SubtitleProvider.values.asNameMap()[ref.read(prefSubtitleProvider.provider)]!;
    final other = SubtitleProvider.values.firstWhere((p) => p != saved);
    // Whichever has a key; the saved one when both do.
    return _api.available(saved) || !_api.available(other) ? saved : other;
  }

  @override
  void initState() {
    super.initState();
    if (_api.available(_provider)) _search();
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on Object catch (error) {
      AppLog.error('online subtitles', error);
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search() => _run(() async {
        final results = await _api.search(
          _provider,
          _keyword.text.trim(),
          language: ref.read(prefSubtitleLanguage.provider),
        );
        if (mounted) {
          setState(() {
            _results = results;
            _choices = null;
          });
        }
      });

  void _choose(List<({String name, void Function() open})> choices) {
    if (!mounted) return;
    if (choices.length == 1) return choices.single.open();
    setState(() => _choices = choices);
  }

  Future<void> _openResult(SubtitleResult result) => _run(() async {
        final empty = AppLocalizations.of(context).onlineSubEmpty;
        final files = await _api.files(_provider, result);
        if (files.isEmpty) throw SubtitleException(empty);
        _choose([for (final file in files) (name: file.name, open: () => _download(file))]);
      });

  Future<void> _download(SubtitleFile file) => _run(() async {
        final empty = AppLocalizations.of(context).onlineSubEmpty;
        final subtitles = await _api.download(_provider, file);
        if (subtitles.isEmpty) throw SubtitleException(empty);
        final directory = widget.directory ?? subtitleFilesDir(ref.read(supportDirProvider));
        _choose([
          for (final subtitle in subtitles)
            (
              name: subtitle.name,
              open: () => Navigator.pop(context, saveSubtitle(directory, widget.item.id, subtitle.name, subtitle.bytes)),
            ),
        ]);
      });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = _provider;
    final ready = _api.available(provider);
    final choices = _choices;
    final results = _results;
    return ContentDialog(
      constraints: const BoxConstraints(maxWidth: 640, maxHeight: 620),
      title: Text(l10n.onlineSubTitle),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: [
              GlassCombo<SubtitleProvider>(
                value: provider,
                items: const [
                  ComboBoxItem(value: SubtitleProvider.assrt, child: Text('ASSRT')),
                  ComboBoxItem(value: SubtitleProvider.openSubtitles, child: Text('OpenSubtitles')),
                ],
                onChanged: (value) {
                  ref.read(prefSubtitleProvider.provider.notifier).set(value!.name);
                  setState(() => _results = _choices = null);
                },
              ),
              if (provider == SubtitleProvider.openSubtitles)
                GlassCombo<String>(
                  value: ref.watch(prefSubtitleLanguage.provider),
                  items: [for (final e in _languages.entries) ComboBoxItem(value: e.key, child: Text(e.value))],
                  onChanged: (value) => ref.read(prefSubtitleLanguage.provider.notifier).set(value!),
                ),
            ],
          ),
          const SizedBox(height: SealSpace.sm),
          Row(
            spacing: SealSpace.sm,
            children: [
              Expanded(
                child: TextBox(controller: _keyword, autofocus: true, onSubmitted: (_) => ready && !_busy ? _search() : null),
              ),
              FilledButton(onPressed: ready && !_busy ? _search : null, child: Text(l10n.navSearch)),
            ],
          ),
          const SizedBox(height: SealSpace.md),
          if (!ready)
            InfoBar(title: Text(l10n.onlineSubNeedsKey), severity: InfoBarSeverity.warning)
          else if (_error != null)
            InfoBar(title: Text(_message(l10n, _error!)), severity: InfoBarSeverity.error),
          Expanded(
            child: _busy
                ? const SkeletonLines()
                : choices != null
                    ? ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: SealSpace.sm),
                            child: Text(l10n.onlineSubPickFile, style: const TextStyle(color: SealColors.textSecondary)),
                          ),
                          for (final choice in choices)
                            ListTile.selectable(title: Text(choice.name), onPressed: choice.open),
                        ],
                      )
                    : results == null
                        ? const SizedBox.shrink()
                        : results.isEmpty
                            ? Center(child: Text(l10n.onlineSubNone))
                            : ListView.builder(
                                itemCount: results.length,
                                itemBuilder: (context, index) {
                                  final result = results[index];
                                  return ListTile.selectable(
                                    title: Text(result.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    subtitle: Text(
                                      [
                                        if (result.language.isNotEmpty) result.language,
                                        if (result.downloads > 0) l10n.onlineSubDownloads(result.downloads),
                                        if (result.detail.isNotEmpty) result.detail,
                                      ].join('  ·  '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onPressed: () => _openResult(result),
                                  );
                                },
                              ),
          ),
        ],
      ),
      actions: [
        if (choices != null) Button(onPressed: () => setState(() => _choices = null), child: Text(l10n.back)),
        Button(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
      ],
    );
  }
}

/// Searches dandanplay for an anime and pops with the one picked.
class DanmakuMatchDialog extends StatefulWidget {
  const DanmakuMatchDialog({super.key, required this.client, required this.keyword});
  final DandanplayClient client;
  final String keyword;

  @override
  State<DanmakuMatchDialog> createState() => _DanmakuMatchDialogState();
}

class _DanmakuMatchDialogState extends State<DanmakuMatchDialog> {
  late final _keyword = TextEditingController(text: widget.keyword);
  List<DanmakuAnime>? _results;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final results = await widget.client.searchAnime(_keyword.text.trim());
      if (mounted) setState(() => _results = results);
    } on Object catch (error) {
      AppLog.error('danmaku search', error);
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final results = _results;
    return ContentDialog(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 560),
      title: Text(l10n.danmakuChangeMatch),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: SealSpace.sm,
            children: [
              Expanded(child: TextBox(controller: _keyword, autofocus: true, onSubmitted: (_) => _search())),
              FilledButton(onPressed: _busy ? null : _search, child: Text(l10n.navSearch)),
            ],
          ),
          const SizedBox(height: SealSpace.md),
          if (_failed) InfoBar(title: Text(l10n.danmakuFailed), severity: InfoBarSeverity.error),
          Expanded(
            child: _busy
                ? const SkeletonLines()
                : results == null
                    ? const SizedBox.shrink()
                    : results.isEmpty
                        ? Center(child: Text(l10n.danmakuNotFound))
                        : ListView(
                            children: [
                              for (final anime in results)
                                ListTile.selectable(
                                  title: Text(anime.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(anime.type),
                                  onPressed: () => Navigator.pop(context, anime),
                                ),
                            ],
                          ),
          ),
        ],
      ),
      actions: [Button(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
    );
  }
}
