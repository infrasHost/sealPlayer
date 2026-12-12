import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import 'servers.dart';

final appContainerProvider = Provider<ProviderContainer>(
  (ref) => ref.container,
);

/// Rows, drill-down routes and playback for one login share the same provider
/// state. A route change never changes the user's default server preference.
final accountContainerProvider = Provider.autoDispose
    .family<ProviderContainer, String>((ref, id) {
      final root = ref.container;
      final container = ProviderContainer(
        parent: root,
        overrides: [
          currentServerProvider.overrideWith(
            (r) => r.watch(savedAccountProvider(id)),
          ),
          embyProvider.overrideWith((r) => r.watch(accountClientProvider(id))),
        ],
      );
      ref.onDispose(container.dispose);
      return container;
    });

class AccountScope extends ConsumerWidget {
  const AccountScope({super.key, required this.accountId, required this.child});
  final String accountId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(savedAccountProvider(accountId));
    if (server == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(AppLocalizations.of(context).accountUnavailable),
            if (context.canPop())
              Button(
                onPressed: context.pop,
                child: Text(AppLocalizations.of(context).back),
              ),
          ],
        ),
      );
    }
    return UncontrolledProviderScope(
      key: ValueKey(accountId),
      container: ref.watch(accountContainerProvider(accountId)),
      child: MediaOrigin(id: accountId, child: child),
    );
  }
}

class MediaOrigin extends InheritedWidget {
  const MediaOrigin({super.key, required this.id, required super.child});
  final String? id;
  @override
  bool updateShouldNotify(MediaOrigin oldWidget) => oldWidget.id != id;
}

extension MediaNavigation on BuildContext {
  String _mediaPath(String path, {String? returnToSeries}) {
    final id = getInheritedWidgetOfExactType<MediaOrigin>()?.id;
    final uri = Uri.parse(path);
    return uri
        .replace(
          queryParameters: {
            ...uri.queryParameters,
            'account': ?id,
            'returnToSeries': ?returnToSeries,
          },
        )
        .toString();
  }

  Future<T?> pushMedia<T extends Object?>(
    String path, {
    Object? extra,
    String? returnToSeries,
  }) => push<T>(_mediaPath(path, returnToSeries: returnToSeries), extra: extra);

  void pushReplacementMedia(String path, {Object? extra}) =>
      pushReplacement(_mediaPath(path), extra: extra);
}
