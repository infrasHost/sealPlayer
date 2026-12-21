String formatBytes(int bytes) {
  for (final unit in const {
    'TB': 1 << 40,
    'GB': 1 << 30,
    'MB': 1 << 20,
    'KB': 1 << 10,
  }.entries) {
    if (bytes >= unit.value) {
      return '${(bytes / unit.value).toStringAsFixed(1)} ${unit.key}';
    }
  }
  return '$bytes B';
}

String formatRate(int bytesPerSecond) => '${formatBytes(bytesPerSecond)}/s';
