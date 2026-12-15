import '../../core/l10n/app_localizations.dart';

/// Translate only local codes. Never display the input, even on an unknown error.
String networkNotice(AppLocalizations l, String code, {String? fallback}) {
  final http = RegExp(r'^http:([1-5]\d\d)$').firstMatch(code);
  if (http != null) return l.netSubHttp(int.parse(http[1]!));
  return switch (code) {
    'timeout' => l.netSubTimeout,
    'tls' => l.netSubTls,
    'download' => l.netSubDownload,
    'route' => l.netSubRoute,
    'system' => l.netSystemError,
    'selection' => l.netNeedNode,
    'playing' => l.netPlaying,
    'geo' =>
      l.localeName.startsWith('zh')
          ? '此规则需要地理数据，请先在「高级」中更新 GeoIP 和 GeoSite。'
          : 'Update GeoIP and GeoSite in Advanced before using this policy.',
    'redirect' => l.netSubRedirect,
    'size' => l.netSubSize,
    'encoding' => l.netSubEncoding,
    'document' => l.netSubDocument,
    'nodes' => l.netSubNodes,
    'duplicate' => l.netSubDuplicate,
    'full' => l.netSubFull,
    'probe' => l.netSubProbe,
    'save' => l.netSubSave,
    'address' => l.netSubAddress,
    'deferred' => l.netDeferred,
    'replaced' => l.netReplaced,
    'missing' => l.netMissingGroup,
    _ => fallback ?? l.netFailedKeep,
  };
}
