/// Backup & restore of server profiles (with their access tokens) and,
/// optionally, the local preferences — to a local JSON file or a WebDAV
/// server (reference: 备份与还原 / WebDAV配置).
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'app_preferences.dart';
import 'server_profile.dart';

/// Where WebDAV backups go (reference: 修改WebDAV配置 — address, user,
/// password and the remote file path, default `/Hills/HillsBackup.json`).
class WebDavBackupConfig {
  const WebDavBackupConfig({
    this.serverAddress = '',
    this.username = '',
    this.password = '',
    this.filePath = defaultFilePath,
  });

  static const defaultFilePath = '/sealPlayer/sealPlayerBackup.json';

  final String serverAddress;
  final String username;
  final String password;

  /// Absolute path on the WebDAV server, including the file name.
  final String filePath;

  bool get isConfigured => serverAddress.trim().isNotEmpty;

  WebDavBackupConfig copyWith({
    String? serverAddress,
    String? username,
    String? password,
    String? filePath,
  }) =>
      WebDavBackupConfig(
        serverAddress: serverAddress ?? this.serverAddress,
        username: username ?? this.username,
        password: password ?? this.password,
        filePath: filePath ?? this.filePath,
      );

  Map<String, dynamic> toJson() => {
        'serverAddress': serverAddress,
        'username': username,
        'password': password,
        'filePath': filePath,
      };

  factory WebDavBackupConfig.fromJson(Map<String, dynamic> json) =>
      WebDavBackupConfig(
        serverAddress: json['serverAddress'] as String? ?? '',
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        filePath: json['filePath'] as String? ?? defaultFilePath,
      );

  /// First problem with the config, or null when usable (reference:
  /// `_validateWebDAVConfig`).
  WebDavConfigError? validate() {
    final address = serverAddress.trim();
    if (address.isEmpty) return WebDavConfigError.missingAddress;
    final uri = Uri.tryParse(address);
    if (uri == null || uri.host.isEmpty) {
      return WebDavConfigError.invalidAddress;
    }
    // WebDAV uses HTTP Basic auth, so the credentials would travel in plain
    // text over anything but HTTPS. Reject insecure / unknown schemes.
    if (uri.scheme == 'http') return WebDavConfigError.insecureScheme;
    if (uri.scheme != 'https') return WebDavConfigError.invalidAddress;
    if (filePath.trim().isEmpty) return WebDavConfigError.missingFilePath;
    return null;
  }

  /// [serverAddress] joined with [filePath].
  Uri get fileUri {
    final base = Uri.parse(serverAddress.trim());
    final path = filePath.trim();
    final segments = [
      ...base.pathSegments.where((s) => s.isNotEmpty),
      ...path.split('/').where((s) => s.isNotEmpty),
    ];
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      pathSegments: segments,
    );
  }
}

enum WebDavConfigError {
  missingAddress,
  invalidAddress,
  missingFilePath,

  /// A non-HTTPS (e.g. plain HTTP) address that would expose the Basic
  /// credentials in transit.
  insecureScheme,
}

/// One server inside a backup: the profile plus its access token (the token
/// is what the app persists instead of the password, so a restore on the same
/// device signs straight in; elsewhere Emby may ask for the password again).
class BackupServer {
  const BackupServer({required this.profile, this.token});

  final ServerProfile profile;
  final String? token;

  Map<String, dynamic> toJson() => {
        'profile': profile.toJson(),
        if (token != null) 'token': token,
      };

  factory BackupServer.fromJson(Map<String, dynamic> json) => BackupServer(
        profile: ServerProfile.fromJson(
          Map<String, dynamic>.from(json['profile'] as Map? ?? const {}),
        ),
        token: json['token'] as String?,
      );
}

/// The backup document. `preferences` is only present when the user chose
/// to back up the local settings as well (reference: 同时备份本机设置).
class AppBackup {
  const AppBackup({
    required this.createdAt,
    required this.servers,
    this.preferences,
  });

  static const format = 'sealPlayer-backup';
  static const currentVersion = 1;

  /// Local backups are named `sealPlayerBackup-<timestamp>.json`
  /// (reference: `HillsBackup-`).
  static const fileNamePrefix = 'sealPlayerBackup-';

  final DateTime createdAt;
  final List<BackupServer> servers;
  final AppPreferences? preferences;

  static String fileNameFor(DateTime time) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '$fileNamePrefix${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}.json';
  }

  Map<String, dynamic> toJson() => {
        'format': format,
        'version': currentVersion,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'servers': [for (final server in servers) server.toJson()],
        if (preferences != null) 'preferences': preferences!.toJson(),
      };

  /// Pretty-printed JSON, the on-disk / on-WebDAV form.
  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Parses [source]; throws [FormatException] when it is not a backup.
  static AppBackup decode(String source) {
    final Object? raw;
    try {
      raw = jsonDecode(source);
    } on FormatException {
      throw const FormatException('not a JSON document');
    }
    if (raw is! Map || raw['format'] != format || raw['servers'] is! List) {
      throw const FormatException('not a sealPlayer backup');
    }
    final version = raw['version'];
    if (version is! int || version > currentVersion) {
      throw FormatException('unsupported backup version $version');
    }
    return AppBackup(
      createdAt: DateTime.tryParse(raw['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      servers: [
        for (final server in raw['servers'] as List)
          if (server is Map)
            BackupServer.fromJson(Map<String, dynamic>.from(server)),
      ],
      preferences: raw['preferences'] is Map
          ? AppPreferences.fromJson(
              Map<String, dynamic>.from(raw['preferences'] as Map),
            )
          : null,
    );
  }
}

class WebDavException implements Exception {
  WebDavException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => 'WebDavException($statusCode): $message';
}

/// Minimal WebDAV file client: `PUT` (creating parent collections with
/// `MKCOL`) and `GET` of a single file with HTTP basic auth.
class WebDavBackupClient {
  WebDavBackupClient(
    this.config, {
    Dio? dio,
    bool ignoreCertificateErrors = false,
    String httpProxy = '',
  }) : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
            )) {
    _dio.options
      ..responseType = ResponseType.plain
      // WebDAV status codes are handled explicitly below.
      ..validateStatus = (_) => true;
    _dio.options.headers['User-Agent'] = 'SealPlayer';
    if (config.username.isNotEmpty || config.password.isNotEmpty) {
      _dio.options.headers['Authorization'] = 'Basic '
          '${base64Encode(utf8.encode('${config.username}:${config.password}'))}';
    }
    // 备份通道不复用 Emby 的证书豁免：无论调用方传入的
    // ignoreCertificateErrors 为何值，这里都刻意忽略它、不安装
    // badCertificateCallback，WebDAV 始终校验证书，避免把 Basic 凭据暴露给
    // 不可信证书。该参数仅为保持构造签名与 AppState 兼容而保留。
    // (The backup channel never reuses Emby's certificate exemption.)
    final adapter = _dio.httpClientAdapter;
    final proxy = httpProxy.trim();
    if (adapter is IOHttpClientAdapter && proxy.isNotEmpty) {
      adapter.createHttpClient = () {
        final client = HttpClient();
        final uri = Uri.tryParse(proxy);
        if (uri != null && uri.host.isNotEmpty) {
          final port = uri.hasPort ? uri.port : 8080;
          client.findProxy = (_) => 'PROXY ${uri.host}:$port';
        }
        return client;
      };
    }
  }

  final WebDavBackupConfig config;
  final Dio _dio;

  /// Writes [content] to the configured path, overwriting an existing file
  /// (reference: 相同文件路径下的备份将被覆盖).
  Future<void> upload(String content) async {
    final target = config.fileUri;
    await _ensureCollections(target);
    final response = await _request(
      'PUT',
      target,
      data: content,
      contentType: 'application/json; charset=utf-8',
    );
    _check(response, 'upload');
  }

  /// Reads the configured file back.
  Future<String> download() async {
    final response = await _request('GET', config.fileUri);
    _check(response, 'download');
    return response.data?.toString() ?? '';
  }

  /// `MKCOL` every collection between the server root and the file; servers
  /// answer 405 (already exists) or 301 for existing ones — both are fine.
  Future<void> _ensureCollections(Uri file) async {
    final base = Uri.parse(config.serverAddress.trim());
    final baseDepth = base.pathSegments.where((s) => s.isNotEmpty).length;
    final segments = file.pathSegments;
    for (var i = baseDepth + 1; i < segments.length; i++) {
      final dir = file.replace(pathSegments: segments.sublist(0, i));
      final response = await _request('MKCOL', dir);
      final status = response.statusCode ?? 0;
      if (status == 401 || status == 403) _check(response, 'mkcol');
    }
  }

  Future<Response<dynamic>> _request(
    String method,
    Uri uri, {
    Object? data,
    String? contentType,
  }) async {
    try {
      return await _dio.requestUri<dynamic>(
        uri,
        data: data,
        options: Options(method: method, contentType: contentType),
      );
    } on DioException catch (error) {
      throw WebDavException(error.message ?? error.type.name);
    }
  }

  void _check(Response<dynamic> response, String action) {
    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) return;
    throw WebDavException(
      switch (status) {
        401 || 403 => 'authentication failed',
        404 => 'file not found',
        _ => '$action failed',
      },
      statusCode: status,
    );
  }
}
