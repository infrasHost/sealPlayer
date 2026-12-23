import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/storage/pref.dart';
import 'seerr_api.dart';
import 'seerr_auth.dart';
import 'seerr_models.dart';

final seerrApiProvider = Provider.autoDispose<SeerrApi>((ref) {
  final language = ref.watch(prefLocale.provider);
  final code = language.isEmpty
      ? PlatformDispatcher.instance.locale.languageCode
      : language;
  return SeerrApi(
    ref.watch(seerrClientProvider),
    language: code == 'zh' ? 'zh-CN' : 'en-US',
  );
}, dependencies: [seerrClientProvider]);

class SeerrSession {
  const SeerrSession({required this.user, required this.settings, this.api});
  // Riverpod can retain data after a failed reload. Never display a session
  // retained from a previous account or service.
  final SeerrApi? api;
  final SeerrUser user;
  final SeerrSettings settings;
}

final seerrSessionProvider = FutureProvider.autoDispose<SeerrSession>(
  (ref) async {
    final api = ref.watch(seerrApiProvider);
    final settings = await api.settings();
    if (!ref.mounted) throw StateError('Session changed');
    return SeerrSession(api: api, user: await api.me(), settings: settings);
  },
  dependencies: [seerrApiProvider],
  retry: (_, _) => null,
);

// A single revision refreshes mounted lists, counts and details together after a write.
final seerrRefreshProvider = StateProvider<int>((ref) => 0);

void refreshSeerr(WidgetRef ref) =>
    ref.read(seerrRefreshProvider.notifier).state++;

final seerrPendingProvider = FutureProvider.autoDispose<int>(
  (ref) {
    ref.watch(seerrRefreshProvider);
    return ref.watch(seerrApiProvider).pendingCount();
  },
  dependencies: [seerrApiProvider],
  retry: (_, _) => null,
);
