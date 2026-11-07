/// A live-TV channel (direct-stream playback for TV channels).
///
/// Emby channels have no episode list and no versions, so instead of the
/// detail page they get this small screen: the channel logo, its name and a
/// play button that starts the stream — through the channel's direct URL when
/// the user asked for it, otherwise through the server's channel endpoint.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/media_image.dart';
import 'widgets/page_header.dart';

class LiveChannelScreen extends StatefulWidget {
  const LiveChannelScreen({
    super.key,
    required this.item,
    required this.serverId,
  });

  final BaseItem item;
  final String serverId;

  @override
  State<LiveChannelScreen> createState() => _LiveChannelScreenState();
}

class _LiveChannelScreenState extends State<LiveChannelScreen> {
  bool _launching = false;

  Future<void> _play() async {
    final app = context.read<AppState>();
    final session = app.sessionFor(widget.serverId);
    final l10n = AppLocalizations.of(context);
    if (session == null || !session.isOnline || session.playback == null) {
      _message(l10n.staleCacheNotice);
      return;
    }
    setState(() => _launching = true);
    try {
      final prepared = await session.playback!.prepare(widget.item);
      final result = await session.playback!.playPrepared(
        prepared,
        selection: prepared.defaultSelection(app.preferences.player),
      );
      if (!result.ok && mounted) {
        _message(
          result.stderr.isNotEmpty
              ? result.stderr
              : 'Player exited with code ${result.exitCode}',
        );
      }
    } catch (error) {
      if (mounted) _message('${l10n.noPlayback}: $error');
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final app = context.watch<AppState>();
    final session = app.sessionFor(widget.serverId);
    final client = session?.client;
    final item = widget.item;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(title: l10n.liveTv, subtitle: item.name),
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 220,
                    height: 220,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(SealRadius.poster),
                      child: MediaImage(
                        url: client?.primaryImageUrl(item, maxHeight: 440),
                        headers: client?.imageHeaders ?? const {},
                        icon: Icons.live_tv_outlined,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    item.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('live-channel-play'),
                    onPressed: _launching ? null : _play,
                    icon: _launching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.play_arrow_rounded),
                    label: Text(l10n.play),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
