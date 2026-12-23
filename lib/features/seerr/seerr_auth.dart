import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/servers/servers.dart';
import 'seerr_client.dart';

export 'seerr_client.dart' show SeerrPasswordRequired;

final seerrClientProvider = Provider<SeerrClient>((ref) {
  final target = ref.watch(currentServerProvider)?.seerrTarget;
  if (target == null) throw const SeerrException();
  return ref.watch(seerrSessionsProvider).client(target);
}, dependencies: [currentServerProvider]);

/// The initial /auth/me error is handled by the session page. Later failures
/// also need to bring that page back when a background refresh loses access.
final seerrPasswordRequiredProvider = Provider<bool>((ref) {
  final target = ref.watch(currentServerProvider)?.seerrTarget;
  if (target == null) return false;
  final required = ref.watch(seerrSessionsProvider).needsPassword(target);
  void changed() => ref.invalidateSelf();
  required.addListener(changed);
  ref.onDispose(() => required.removeListener(changed));
  return required.value;
}, dependencies: [currentServerProvider]);
