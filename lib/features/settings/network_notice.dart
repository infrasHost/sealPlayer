import '../../core/l10n/app_localizations.dart';

/// Translate only local codes. Never display the input, even on an unknown error.
String networkNotice(AppLocalizations l, String code, {String? fallback}) {
  final http = RegExp(r'^http:([1-5]\d\d)$').firstMatch(code);
  if (http != null) return l.netSubHttp(int.parse(http[1]!));
  return switch (code) {
    'timeout' => l.netSubTimeout,
    'coreTimeout' =>
      l.localeName.startsWith('zh')
          ? '本机网络内核启动超时。请重试或更改连接方式。'
          : 'The local network core took too long to start. Retry or change the connection.',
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
    'ruleRejected' =>
      l.localeName.startsWith('zh')
          ? '当前规则拒绝访问测速地址。请更换测速地址或调整规则后重试。'
          : 'The policy rejected the test URL. Change the URL or policy and retry.',
    'ruleProbe' =>
      l.localeName.startsWith('zh')
          ? '按当前规则无法访问测速地址。请检查分流路径或更换测速地址。'
          : 'The test URL is unreachable under this policy. Check the route or change the URL.',
    'staleSelection' =>
      l.localeName.startsWith('zh')
          ? '正在使用的策略组选择已失效。请在「订阅」中手动更新并确认重置。'
          : 'A selection in use is no longer available. Refresh in Subscriptions to review the reset.',
    'save' => l.netSubSave,
    'address' => l.netSubAddress,
    'deferred' => l.netDeferred,
    'replaced' => l.netReplaced,
    'missing' => l.netMissingGroup,
    _ => fallback ?? l.netFailedKeep,
  };
}
