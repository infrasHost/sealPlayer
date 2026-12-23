enum SeerrType {
  movie,
  tv;

  static SeerrType? parse(Object? value) => switch (value) {
    'movie' => movie,
    'tv' => tv,
    _ => null,
  };
}

/// The request-related bits in Seerr's server/lib/permissions.ts.
class SeerrPermissions {
  const SeerrPermissions(this.value);

  final int value;

  bool _has(int bits) => value > 0 && (value & bits) != 0;

  bool get admin => _has(2);
  bool get manageRequests => admin || _has(16);
  bool get viewRequests => manageRequests || _has(16384);
  bool get advanced => manageRequests || _has(8192);
  bool get viewRecent => admin || _has(67108864);

  // Seerr checks standard and 4K permissions independently.
  bool canRequest(SeerrType type, {bool is4k = false}) {
    final movie = type == SeerrType.movie;
    return admin ||
        (is4k
            ? _has(1024 | (movie ? 2048 : 4096))
            : _has(32 | (movie ? 262144 : 524288)));
  }

  bool autoApprove(SeerrType type, {bool is4k = false}) {
    final movie = type == SeerrType.movie;
    return manageRequests ||
        (is4k
            ? _has(32768 | (movie ? 65536 : 131072))
            : _has(128 | (movie ? 256 : 512)));
  }
}
