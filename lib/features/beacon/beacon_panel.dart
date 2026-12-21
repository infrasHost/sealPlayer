import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/emby_client.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart' show describeError;
import '../../player/playback_logic.dart';
import '../../player/playback_session.dart';
import '../detail/detail_text.dart';
import 'beacon.dart';

String beaconMessage(BuildContext context, String code) {
  final (zh, en) = switch (code) {
    'invalid_address' => (
      '请填写一起看网站的首页地址，例如 https://beacon.example.com。',
      'Enter the home page address of your watch party site, such as https://beacon.example.com.',
    ),
    'web_only' => (
      '这个网站只支持网页登录，请联系管理员开通播放器登录。',
      'This site only supports web sign-in. Ask the site administrator to enable player sign-in.',
    ),
    'native_id' => (
      '没能自动设置登录方式，请向网站管理员索取播放器的应用编号，填在下方。',
      'Automatic setup failed. Ask the site administrator for the player app ID and enter it below.',
    ),
    'login_changed' => (
      '网站的登录方式有变，请离开房间后重新登录。',
      'Sign-in settings changed. Leave the room and sign in again.',
    ),
    'invalid_issuer' => (
      '登录网站和之前确认的不一致。请核对网址，或联系网站管理员。',
      'The sign-in site differs from the one you confirmed. Check the address or contact the site administrator.',
    ),
    'port_busy' => (
      '播放器暂时无法接收登录结果。请关闭其他登录窗口，稍后再试。',
      'The player cannot receive the sign-in result right now. Close other sign-in windows and try again.',
    ),
    'browser' || 'denied' || 'timeout' => (
      '登录还没完成，请重试并在浏览器中确认登录。',
      'Sign-in did not finish. Try again and confirm in your browser.',
    ),
    'invalid_access' => ('登录已过期，请重新登录。', 'Sign in again to renew your access.'),
    'leave_first' => ('请先离开当前房间。', 'Please leave the current room first.'),
    'account_restricted' => (
      '这个账号暂时无法使用一起看，请联系网站管理员。',
      'Contact the site administrator to restore access to watch parties.',
    ),
    'api_scope' => (
      '这个账号还不能在播放器里使用一起看。请联系网站管理员开通后重新登录。',
      'Ask the site administrator to enable watch parties for your account, then sign in again.',
    ),
    'invalid_session' => (
      '这台设备已离开房间。若房间仍在，请重新加入。',
      'This device has left the room. Join again if the room is still open.',
    ),
    'invalid_code' => (
      '请输入八位房间码或邀请链接。',
      'Enter an eight-character room code or an invitation link.',
    ),
    'different_instance' => (
      '邀请来自另一个网站，请切换到邀请中的网站后再加入。',
      'Switch to the site in the invitation before joining.',
    ),
    'invalid_password' => (
      '这个房间需要密码，请向房主确认后再输入。',
      'Check the room password with the host and try again.',
    ),
    'invalid_invite' => (
      '一次性邀请无效或已过期，请向房主索取新链接。',
      'This invitation is invalid or expired. Ask the host for a new link.',
    ),
    'network' || 'unavailable' => (
      '暂时无法连接一起看服务，请检查网络后重试。',
      'Cannot reach the watch party service. Check your connection and try again.',
    ),
    'denied_join' => (
      '这次申请没有通过，请联系房主。',
      'Your request was declined. Contact the host.',
    ),
    'retry_approval' => (
      '刚才断开了连接，正在重新查看审批结果。',
      'Reconnecting to check this request.',
    ),
    'request_closed' => ('申请已失效，请重新加入。', 'This request expired. Join again.'),
    'export' => ('保存诊断文件失败，请重试。', 'Could not save diagnostics. Try again.'),
    'locked' => ('房间已锁定，请联系房主解锁。', 'Ask the host to unlock the room.'),
    'room_full' => (
      '房间人数或设备已满，请稍后再加入。',
      'The room is full. Try joining later.',
    ),
    'not_found' => (
      '找不到房间或入房申请，请核对房间码后重新加入。',
      'Check the room code and try joining again.',
    ),
    'forbidden' => (
      '你没有这项权限，请联系房主。',
      'Ask the host for permission to do this.',
    ),
    'owner_required' => (
      '请先转让房主或解散房间。',
      'Transfer ownership or close the room first.',
    ),
    'missing_server' => (
      '暂时无法确认是哪台 Emby 服务器，请检查所选账号和线路。',
      'Could not identify the Emby server. Check your account and connection.',
    ),
    'wrong_server' => (
      '请回到房间，选择同一台 Emby 服务器上的账号。',
      'Return to the room and select an account on the same Emby server.',
    ),
    'bad_item' || 'no_media' => (
      '这个账号无法播放这部影片。请换用同一台服务器上的其他账号，或请房主换片。',
      'No playable version. Try another account on this server or ask the host to change media.',
    ),
    'unsupported_room' => (
      '播放器暂时只能一起看 Emby 影片。请加入选片方式为「同一 Emby 服务器」的房间。',
      'This player supports Emby videos. Join a room that uses the same Emby server.',
    ),
    'unsupported' => (
      '这个网站暂时无法连接播放器，请核对网址或联系网站管理员。',
      'Check the website address or ask its administrator about player support.',
    ),
    'storage' => (
      '无法在这台设备上保存登录信息，请稍后重试。',
      'Could not save your sign-in on this device. Try again later.',
    ),
    'rate_limited' => ('操作过于频繁，请稍后重试。', 'Too many attempts. Try again later.'),
    'stale_media' ||
    'stale_source' => ('房间已更新，请重新选择。', 'The room changed. Choose again.'),
    _ => ('这次操作没能完成，请稍后再试。', 'That did not work. Please try again later.'),
  };
  return detailText(context, zh, en);
}

String roomPlaybackMessage(BuildContext context, Object error) {
  if (error is EmbyApiException) {
    if (error.statusCode == 403 || error.statusCode == 404) {
      return beaconMessage(context, 'no_media');
    }
    if (error.statusCode == null ||
        error.statusCode == 401 ||
        error.badCertificate) {
      return describeError(AppLocalizations.of(context), error);
    }
  }
  return detailText(
    context,
    '暂时无法播放这部影片，请重试或切换线路。',
    'Cannot play this video right now. Try again or switch routes.',
  );
}

typedef BeaconPick = ({
  BaseItem item,
  Server server,
  PlaybackSelection selection,
});

Future<void> showBeacon(
  BuildContext context,
  WidgetRef ref,
  BaseItem item,
  PlaybackSelection selection,
  String? version,
) async {
  final server = ref.read(currentServerProvider);
  if (server == null) return;
  final pick = (
    item: item,
    server: server,
    selection: PlaybackSelection(
      sourceId: version,
      audioIndex: selection.audioIndex,
      subtitleIndex: selection.subtitleIndex,
    ),
  );
  await showDialog<void>(
    context: context,
    builder: (dialog) => ContentDialog(
      title: Text(detailText(context, '一起看', 'Watch together')),
      content: SingleChildScrollView(child: BeaconPanel(pick: pick)),
      actions: [
        Button(
          onPressed: () => Navigator.pop(dialog),
          child: Text(AppLocalizations.of(dialog).close),
        ),
      ],
    ),
  );
}

class VersionPicker extends StatelessWidget {
  const VersionPicker({
    super.key,
    required this.missing,
    required this.onSelected,
  });
  final VersionMissing missing;
  final ValueChanged<MediaSourceInfo>? onSelected;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420, maxHeight: 280),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.sm,
        children: [
          Text(
            detailText(
              context,
              '找不到房间里选的版本，请从下方选择其他版本。',
              'The selected version is unavailable. Choose another version below.',
            ),
          ),
          for (final (index, option) in missing.versions.indexed)
            Button(
              onPressed: onSelected == null ? null : () => onSelected!(option),
              child: Text(
                option.name?.isNotEmpty == true
                    ? option.name!
                    : detailText(
                        context,
                        '版本 ${index + 1}',
                        'Version ${index + 1}',
                      ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    ),
  );
}

class BeaconPanel extends ConsumerStatefulWidget {
  const BeaconPanel({super.key, this.pick, this.player});
  final BeaconPick? pick;
  final PlaybackSession? player;
  @override
  ConsumerState<BeaconPanel> createState() => _BeaconPanelState();
}

class _BeaconPanelState extends ConsumerState<BeaconPanel> {
  late final beacon = ref.read(beaconProvider);
  final _instance = TextEditingController(), _client = TextEditingController();
  final _code = TextEditingController(), _password = TextEditingController();
  String _buffer = 'independent';
  String? _account, _error;
  String? _registrationUrl;
  Invitation? _invitation;
  bool _customClient = false;
  bool _busy = false;
  bool _exported = false;
  String? _closing;
  (int, String, VersionMissing)? _missing;
  String t(String zh, String en) => detailText(context, zh, en);

  @override
  void initState() {
    super.initState();
    _instance.text = beacon.origin;
    _client.text = beacon.customClientId;
    _customClient = _client.text.isNotEmpty;
  }

  @override
  void dispose() {
    if (_busy && beacon.busy && (beacon.waiting || beacon.room == null)) {
      beacon.cancel();
    }
    for (final controller in [_instance, _client, _code, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || beacon.busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _closing = null;
    });
    try {
      await action();
    } on Object catch (e) {
      if (!mounted) return;
      if (e is BeaconError && e.code == 'cancelled') return;
      if (e is BeaconError && e.code == 'native_id') {
        _customClient = true;
        _registrationUrl = e.registrationUrl;
      }
      if (e is BeaconError && e.code == 'invalid_invite') _invitation = null;
      _error = e is EmbyApiException
          ? roomPlaybackMessage(context, e)
          : beaconMessage(context, e is BeaconError ? e.code : 'network');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(
    BeaconRoom room,
    Server server, {
    bool share = false,
    String? alternative,
  }) async {
    final revision = room.revision;
    _missing = null;
    final shareEpoch = share ? room.epoch : null;
    final lease = ref.container.listen(
      accountClientProvider(server.id),
      (_, _) {},
    );
    final client = lease.read();
    try {
      if (client == null || !client.credentials.isAuthenticated) {
        throw const BeaconError('wrong_server');
      }
      final serverId = await nativeServerId(client, server.nativeId);
      final pick = widget.pick;
      late final String id;
      late final PlaybackSelection selection;
      if (share) {
        if (pick == null ||
            !room.can('media.update') ||
            !room.publishing ||
            shareEpoch != room.epoch) {
          throw const BeaconError('forbidden');
        }
        id = pick.item.id;
        selection = pick.selection;
      } else {
        final media = room.media!;
        id = roomItem(media, serverId);
        final source = await matchEmby(
          client,
          serverId,
          media,
          alternative: alternative,
        );
        selection = PlaybackSelection(sourceId: source.id);
      }
      if (!mounted) return;
      if (beacon.room != room ||
          revision != room.revision ||
          !room.ready ||
          !identical(lease.read(), client)) {
        throw const BeaconError('stale_media');
      }
      final launch = (
        room: room,
        serverId: serverId,
        revision: revision,
        shareEpoch: shareEpoch,
      );
      final path = playPath(
        id,
        accountId: server.id,
        selection: selection,
        startTicks: share ? pick?.item.userData?.playbackPositionTicks ?? 0 : 0,
      );
      final router = GoRouter.of(context);
      if (pick != null) Navigator.of(context).pop();
      unawaited(router.push<void>(path, extra: launch));
    } on Object catch (e) {
      if (!mounted || beacon.room != room) return;
      if (revision != room.revision) throw const BeaconError('stale_media');
      if (room.ready && room.media != null && !share) {
        room.write('member.status', {'status': 'unmatched'}).ignore();
      }
      if (e is VersionMissing) {
        _missing = (revision, server.id, e);
      } else {
        rethrow;
      }
    } finally {
      lease.close();
    }
  }

  Future<void> _enter(bool create) async {
    final invitation = create
        ? null
        : _invitation ?? parseInvitation(_code.text, beacon.origin);
    _missing = null;
    _exported = false;
    await beacon.enter(
      invitation: invitation,
      password: _password.text,
      bufferPolicy: _buffer,
    );
    if (!mounted) return;
    _password.clear();
    _code.clear();
    _invitation = null;
    final active = beacon.room;
    if (active == null) return;
    if (create && widget.pick != null) {
      await _open(active, widget.pick!.server, share: true);
    }
    if (active.snapshot['mode'] != 'emby' && active.media != null) {
      await active.write('member.status', {'status': 'unmatched'});
    }
  }

  Future<bool> _confirmLogin(String instance, String issuer, String audience) =>
      _confirm(
        t('请确认登录网站', 'Check the sign-in site'),
        '${t('一起看网站', 'Watch party site')}\n$instance\n\n'
        '${t('你将在这里登录', 'You will sign in here')}\n$issuer\n\n'
        '${t('登录后允许播放器访问', 'The player will get access to')}\n$audience',
        t('在浏览器中继续', 'Continue in browser'),
      );

  Future<bool> _confirm(String title, String text, String action) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => ContentDialog(
            title: Text(title),
            content: SingleChildScrollView(child: SelectableText(text)),
            actions: [
              Button(
                onPressed: () => Navigator.pop(dialog),
                child: Text(AppLocalizations.of(dialog).cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _resetClient() {
    _client.clear();
    _password.clear();
    _customClient = false;
    _registrationUrl = null;
    _error = null;
  }

  void _paste(String value) {
    _invitation = null;
    if (value.contains('://')) {
      _password.clear();
      try {
        final invite = parseInvitation(value, _instance.text);
        _invitation = invite;
        _code.text = invite.code;
        if (!beacon.signedIn && invite.origin != _instance.text) {
          _instance.text = invite.origin;
          _resetClient();
        }
      } on BeaconError catch (e) {
        if (value.contains('#')) _code.clear();
        setState(() => _error = beaconMessage(context, e.code));
        return;
      }
    }
    setState(() => _error = null);
  }

  Future<void> _logout() async {
    final invite = _invitation;
    final switching =
        beacon.signedIn && invite != null && invite.origin != beacon.origin;
    if (switching &&
        !await _confirm(
          t('切换一起看网站', 'Switch watch party site'),
          t(
            '要退出 ${beacon.origin}，改到以下网站登录吗？\n\n${invite.origin}\n房间码 ${invite.code}',
            'Sign out of ${beacon.origin} and sign in here instead?\n\n${invite.origin}\nRoom code ${invite.code}',
          ),
          t('退出并切换', 'Sign out and switch'),
        )) {
      return;
    }
    await beacon.logout();
    if (!mounted) return;
    _password.clear();
    if (switching) {
      _instance.text = invite.origin;
      _resetClient();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: beacon,
    builder: (context, _) {
      final room = beacon.room;
      return ListenableBuilder(
        listenable: room ?? beacon,
        builder: (context, _) {
          final labels = AppLocalizations.of(context);
          final busy = _busy || beacon.busy;
          final invite = _invitation;
          final switching =
              beacon.signedIn &&
              invite != null &&
              invite.origin != beacon.origin;
          final issue =
              _error ??
              (beacon.notice == null
                  ? null
                  : beaconMessage(context, beacon.notice!));
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.md,
              children: [
                if (issue != null)
                  InfoBar(
                    title: Text(issue),
                    severity: InfoBarSeverity.warning,
                  ),
                if (room == null) ...[
                  if (!beacon.signedIn) ...[
                    TextBox(
                      enabled: !busy,
                      controller: _instance,
                      onChanged: (_) => setState(() {
                        if (_invitation != null || _code.text.contains('://')) {
                          _code.clear();
                        }
                        _invitation = null;
                        _resetClient();
                      }),
                      placeholder: t('一起看网站地址', 'Watch party website address'),
                    ),
                    Checkbox(
                      checked: _customClient,
                      onChanged: busy
                          ? null
                          : (value) => setState(() {
                              _customClient = value == true;
                              _error = null;
                            }),
                      content: Text(t('手动设置登录方式', 'Set up sign-in manually')),
                    ),
                    if (_customClient) ...[
                      TextBox(
                        enabled: !busy,
                        controller: _client,
                        onChanged: (_) => setState(() => _error = null),
                        placeholder: t(
                          '播放器应用编号（Client ID）',
                          'Player app ID (Client ID)',
                        ),
                      ),
                      SelectableText(
                        '${t('回调地址', 'Callback URL')}  http://127.0.0.1:$beaconPort/callback',
                        style: FluentTheme.of(context).typography.caption,
                      ),
                      if (_registrationUrl case final url?)
                        SelectableText('${t('登记说明', 'Registration')}  $url'),
                    ],
                    FilledButton(
                      onPressed:
                          busy || (_customClient && _client.text.trim().isEmpty)
                          ? null
                          : () => _run(
                              () => beacon.login(
                                _instance.text,
                                _customClient ? _client.text : '',
                                confirm: _confirmLogin,
                              ),
                            ),
                      child: Text(t('在浏览器中登录', 'Sign in with browser')),
                    ),
                  ] else ...[
                    Text(
                      beacon.origin,
                      style: FluentTheme.of(context).typography.bodyStrong,
                    ),
                    if (widget.pick case final pick?) ...[
                      Text(
                        pick.item.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(t('有人卡顿时怎么办', 'When someone is buffering')),
                      GlassCombo<String>(
                        value: _buffer,
                        isExpanded: true,
                        items: [
                          ComboBoxItem(
                            value: 'independent',
                            child: Text(t('各自缓冲', 'Others keep watching')),
                          ),
                          ComboBoxItem(
                            value: 'wait_all',
                            child: Text(t('等待所有人', 'Wait for everyone')),
                          ),
                          ComboBoxItem(
                            value: 'host_decides',
                            child: Text(t('房主决定', 'Host decides')),
                          ),
                        ],
                        onChanged: busy
                            ? null
                            : (value) => setState(() => _buffer = value!),
                      ),
                    ],
                    TextBox(
                      enabled: !busy,
                      controller: _password,
                      obscureText: true,
                      placeholder: t('房间密码（可选）', 'Room password (optional)'),
                    ),
                    if (widget.pick != null && beacon.supportsEmby)
                      FilledButton(
                        onPressed: busy ? null : () => _run(() => _enter(true)),
                        child: Text(
                          t('创建 Emby 房间并播放', 'Create Emby room and play'),
                        ),
                      ),
                  ],
                  TextBox(
                    enabled: !busy,
                    controller: _code,
                    placeholder: t('房间码或邀请链接', 'Room code or invitation link'),
                    onChanged: _paste,
                  ),
                  if (invite != null)
                    Text(
                      '${invite.invite == null ? t('邀请', 'Invitation') : t('一次性邀请', 'One-time invitation')} · ${invite.origin}',
                    ),
                  if (beacon.signedIn && !switching)
                    Button(
                      onPressed: busy || _code.text.trim().isEmpty
                          ? null
                          : () => _run(() => _enter(false)),
                      child: Text(t('加入房间', 'Join room')),
                    ),
                  if (beacon.configured)
                    HyperlinkButton(
                      onPressed: busy ? null : () => _run(_logout),
                      child: Text(
                        switching
                            ? t('切换到邀请中的网站', 'Switch to the invited site')
                            : t('退出登录', 'Sign out'),
                      ),
                    ),
                ] else
                  ..._room(room, busy),
                if (busy)
                  Wrap(
                    spacing: SealSpace.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const SizedBox.square(
                        dimension: 18,
                        child: ProgressRing(),
                      ),
                      if (beacon.approvalNumber case final number?)
                        Text(
                          t(
                            '正在等房主同意。申请号 $number，可发给房主核对。',
                            'Waiting for approval. Share request number $number with the host.',
                          ),
                        ),
                      if (beacon.busy)
                        Button(
                          onPressed: beacon.cancel,
                          child: Text(labels.cancel),
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      );
    },
  );

  Future<void> _export(BeaconRoom room) async {
    _exported = false;
    final json = const JsonEncoder.withIndent('  ').convert(room.diagnostics);
    if (!await _confirm(
          t('导出连接诊断', 'Export connection diagnostics'),
          json,
          t('确认导出 JSON', 'Save JSON'),
        ) ||
        !mounted) {
      return;
    }
    try {
      final target = await getSaveLocation(
        suggestedName: 'sealbeacon-diagnostics.json',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (target == null) return;
      await File(target.path).writeAsString(json, flush: true);
      _exported = true;
    } on Object {
      throw const BeaconError('export');
    }
  }

  Widget _diagnostics(BeaconRoom room, bool busy) {
    final data = room.diagnostics;
    String ms(String key) =>
        data[key] == null ? t('待采样', 'Pending') : '${data[key]} ms';
    return Expander(
      header: Text(t('连接诊断', 'Connection diagnostics')),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.sm,
        children: [
          Text(
            t('当前连接 ${data['transport']}', 'Connection: ${data['transport']}'),
          ),
          if ((room.caps['transports'] as List).contains('websocket'))
            Checkbox(
              checked: room.httpOnly,
              content: Text(t('仅使用 HTTP', 'HTTP only')),
              onChanged: busy
                  ? null
                  : (v) => room.reconnect(onlyHttp: v == true),
            ),
          Text(
            t(
              '恢复连接 ${data['reconnects']} 次 · 自动降级 ${data['downgrades']} 次',
              'Reconnects ${data['reconnects']} · Fallbacks ${data['downgrades']}',
            ),
          ),
          Text(
            t(
              '升级失败 ${data['upgradeFailures']} 次 · 写入重试 ${data['retries']} 次',
              'Failed upgrades ${data['upgradeFailures']} · Retries ${data['retries']}',
            ),
          ),
          Text(
            t(
              '校时采样 ${data['clockSamples']} / 3 · 最短往返 ${ms('clockRttMs')}',
              'Clock samples ${data['clockSamples']} / 3 · Best RTT ${ms('clockRttMs')}',
            ),
          ),
          Text(
            t(
              '最近事件时差 ${ms('lastDelayMs')}',
              'Last event delay ${ms('lastDelayMs')}',
            ),
          ),
          Text(
            t(
              '已应用 ${data['applied']} 条事件 · 纠偏 ${data['corrections']} 次',
              'Events ${data['applied']} · Corrections ${data['corrections']}',
            ),
          ),
          Button(
            onPressed: busy ? null : () => _run(() => _export(room)),
            child: Text(t('导出诊断', 'Export diagnostics')),
          ),
          if (_exported) Text(t('已保存诊断文件', 'Diagnostics saved')),
        ],
      ),
    );
  }

  List<Widget> _room(BeaconRoom room, bool busy) {
    final player = widget.player;
    final leader = room.publishing;
    final emby = room.snapshot['mode'] == 'emby';
    final owner = room.can('room.close');
    final closing = _closing == room.id;
    final disabled = busy || !room.ready;
    final error = player?.roomProblem ?? room.error;
    final buffering = room.devices
        .where(
          (d) =>
              d['client'] == 'player' &&
              d['online'] == true &&
              d['status'] == 'buffering',
        )
        .length;
    final mayLeave =
        !owner ||
        room.devices.any(
          (d) =>
              d['memberId'] == room.snapshot['memberId'] &&
              d['sessionId'] != room.id,
        );
    return [
      Row(
        children: [
          Expanded(
            child: SelectableText(
              room.code,
              style: FluentTheme.of(context).typography.subtitle,
            ),
          ),
          Tooltip(
            message: t('复制房间码', 'Copy room code'),
            child: IconButton(
              icon: const Icon(FluentIcons.copy),
              onPressed: () =>
                  _run(() => Clipboard.setData(ClipboardData(text: room.code))),
            ),
          ),
        ],
      ),
      if (!room.ready) ...[
        Text(t('连接断开了，正在重新连接…', 'Connection lost. Reconnecting…')),
        Button(
          onPressed: busy ? null : () => room.reconnect(),
          child: Text(t('立即重试', 'Retry now')),
        ),
      ] else if (room.source == null)
        Text(
          owner
              ? t(
                  '请选择主播放器，大家会跟着它的进度看。',
                  'Choose a player for everyone to follow.',
                )
              : t(
                  '正在等房主选择主播放器。',
                  'Waiting for the host to choose a lead player.',
                ),
        )
      else if (!room.sourceOnline)
        Text(
          t(
            '主播放器已离线。可以等它回来，也可以请房主换一台。',
            'The lead player is offline. Wait for it to reconnect or ask the host to choose another.',
          ),
        )
      else if (leader)
        Text(
          t(
            '这台设备是主播放器，大家会跟着你的进度看。',
            'Everyone follows playback on this device.',
          ),
        )
      else if (room.snapshot['awaitingPlayback'] == true)
        Text(t('正在等主播放器同步进度…', 'Waiting for the lead player to catch up…'))
      else if (player != null)
        Text(t('正在跟随主播放器。', 'Following the lead player.')),
      if (room.ready && room.upgradeFailed)
        Text(
          t(
            '已切换到备用连接，仍可一起看。网络恢复后会自动切回。',
            'You can keep watching on the backup connection. We’ll switch back automatically.',
          ),
        ),
      if (error != null && (room.ready || error == 'rate_limited'))
        Text(beaconMessage(context, error)),
      if (room.expires - room.now < 300000)
        Button(
          onPressed: busy
              ? null
              : () => _run(
                  () => beacon.login(beacon.origin, beacon.customClientId),
                ),
          child: Text(t('登录即将过期，点此重新登录', 'Sign in again to keep watching')),
        ),
      if (!emby && room.ready) Text(beaconMessage(context, 'unsupported_room')),
      if (emby && player == null) ...[
        if (room.media == null &&
            room.ready &&
            room.sourceOnline &&
            widget.pick == null)
          Text(
            leader && room.can('media.update')
                ? t(
                    '去影片详情页点「一起看」，就能分享选片。',
                    'Open a video and select Watch together to share it.',
                  )
                : t('正在等大家选片。', 'Waiting for someone to choose a video.'),
          ),
        if (room.media != null)
          Consumer(
            builder: (_, ref, _) =>
                _matching(room, disabled, ref.watch(visibleServersProvider)),
          ),
        if (widget.pick case final pick?
            when leader && room.can('media.update'))
          FilledButton(
            onPressed: disabled
                ? null
                : () => _run(() => _open(room, pick.server, share: true)),
            child: Text(
              t(
                '分享并播放 ${pick.item.displayTitle}',
                'Share and play ${pick.item.displayTitle}',
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      if (room.request case final Json action when player != null && leader)
        FilledButton(
          onPressed: !disabled && player.canAcceptRequest
              ? player.acceptRequest
              : null,
          child: Text(
            action['positionMs'] != null
                ? t(
                    '接受跳转至 ${formatPosition(action['positionMs'] / 1000)}',
                    'Seek to ${formatPosition(action['positionMs'] / 1000)}',
                  )
                : action['paused'] == true
                ? t('接受暂停请求', 'Accept pause')
                : t('接受播放请求', 'Accept play'),
          ),
        ),
      if (buffering > 0)
        Text(switch (room.policy) {
          'wait_all' => t(
            '有 $buffering 台设备还在缓冲，等大家准备好再继续。',
            'Waiting for everyone to be ready. Devices buffering: $buffering.',
          ),
          'host_decides' => t(
            '$buffering 台设备正在缓冲，由房主决定是否暂停。',
            '$buffering devices buffering. The host decides when to pause.',
          ),
          _ => t(
            '有 $buffering 台设备正在缓冲，其他人可以继续看。',
            'Devices buffering: $buffering. Everyone else can keep watching.',
          ),
        }),
      if (player?.waitingForGroup == true)
        Button(
          onPressed: disabled ? null : player!.togglePause,
          child: Text(t('保持暂停', 'Keep paused')),
        ),
      for (final device in room.devices) _device(room, device, disabled),
      _diagnostics(room, busy),
      if (mayLeave)
        Button(
          onPressed: busy ? null : () => _run(() => beacon.leave()),
          child: Text(t('离开房间', 'Leave room')),
        ),
      if (owner)
        Button(
          onPressed: busy
              ? null
              : () => closing
                    ? _run(() => beacon.leave(close: true))
                    : setState(() => _closing = room.id),
          child: Text(
            closing
                ? t('确认解散所有人的房间', 'Confirm closing for everyone')
                : t('解散房间', 'Close room'),
          ),
        ),
      if (owner && closing)
        Button(
          onPressed: () => setState(() => _closing = null),
          child: Text(AppLocalizations.of(context).cancel),
        ),
    ];
  }

  Widget _matching(BeaconRoom room, bool disabled, List<Server> servers) {
    final media = room.media!;
    final accounts = servers
        .where((s) => s.nativeId == null || s.nativeId == media['serverId'])
        .toList();
    if (accounts.isEmpty) {
      return Text(
        t(
          '没有匹配的账号。请在服务器设置中登录房主使用的 Emby 服务器。',
          'Sign in to the same Emby server in server settings.',
        ),
      );
    }
    final selected =
        accounts.where((s) => s.id == _account).firstOrNull ??
        accounts.where((s) => s.nativeId == media['serverId']).firstOrNull ??
        accounts.first;
    final route = selected.currentRoute.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        Text(
          media['title'] ??
              t(
                '已选好 Emby 影片，请选择播放账号。',
                'Choose an Emby account to play the selected video.',
              ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(t('Emby 账号', 'Emby account')),
        GlassCombo<String>(
          value: selected.id,
          isExpanded: true,
          items: [
            for (final s in accounts)
              ComboBoxItem(
                value: s.id,
                child: Text(
                  '${s.displayName} · ${s.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: disabled
              ? null
              : (v) => setState(() {
                  _account = v;
                  _missing = null;
                  _error = null;
                }),
        ),
        if (selected.routes.length > 1)
          Text(
            '${t('当前线路', 'Route')} · ${route.isEmpty ? selected.route + 1 : route}',
          ),
        if (_missing case (
          final revision,
          final account,
          final missing,
        ) when revision == room.revision && account == selected.id)
          VersionPicker(
            missing: missing,
            onSelected: disabled
                ? null
                : (v) => _run(() => _open(room, selected, alternative: v.id)),
          )
        else
          FilledButton(
            onPressed: disabled
                ? null
                : () => _run(() => _open(room, selected)),
            child: Text(t('匹配并播放', 'Match and play')),
          ),
      ],
    );
  }

  Widget _device(BeaconRoom room, Json device, bool disabled) {
    final id = device['sessionId'] as String;
    final source = id == room.source;
    final manager = device['client'] == 'manager';
    final online = device['online'] == true;
    final since = device['bufferingSinceMs'] as int? ?? room.now;
    final who = id == room.id
        ? t('本机', 'This device')
        : manager
        ? t('网页', 'Web')
        : t('播放器', 'Player');
    final number = id.substring(0, id.length.clamp(0, 4));
    final status = !online
        ? t('离线', 'Offline')
        : switch (device['status']) {
            'loading' => t('载入中', 'Loading'),
            'ready' => t('就绪', 'Ready'),
            'unmatched' => t('还没找到片源', 'Video not found'),
            'buffering' => t(
              '已缓冲 ${max(0, room.now - since) ~/ 1000} 秒',
              'Buffering for ${max(0, room.now - since) ~/ 1000}s',
            ),
            _ => t('在线', 'Online'),
          };
    return Row(
      children: [
        Expanded(
          child: Text(
            [
              '$who #$number',
              if (source) t('主播放器', 'Lead player'),
              status,
            ].join(' · '),
          ),
        ),
        if (!source && online && !manager && room.can('source.assign'))
          HyperlinkButton(
            onPressed: disabled ? null : () => _run(() => room.assign(id)),
            child: Text(t('设为主播放器', 'Make lead player')),
          ),
      ],
    );
  }
}
