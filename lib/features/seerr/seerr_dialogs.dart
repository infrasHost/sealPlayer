import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../servers/server_dialog.dart';
import 'seerr_api.dart';
import 'seerr_models.dart';
import 'seerr_providers.dart';
import 'seerr_widgets.dart';

// Bind reads to the identity that opened this page. An old mounted provider
// must not replay its selection against a replacement server during teardown.
typedef SeerrDetailKey = ({SeerrApi api, int userId, SeerrType type, int id});

// A poster only has summary data. A dialog opened from the detail page shares
// its existing fetch, including the current account's season/request state.
final seerrDetailProvider = FutureProvider.autoDispose
    .family<SeerrMedia, SeerrDetailKey>(
      (ref, key) {
        ref.watch(seerrRefreshProvider);
        return key.api.detail(key.type, key.id);
      },
      dependencies: [seerrRefreshProvider],
      retry: (_, _) => null,
    );

final _servers = FutureProvider.autoDispose
    .family<List<SeerrService>, SeerrType>(
      (ref, type) {
        ref.watch(seerrRefreshProvider);
        return ref.watch(seerrApiProvider).services(type);
      },
      dependencies: [seerrApiProvider, seerrRefreshProvider],
      retry: (_, _) => null,
    );

final _configuration = FutureProvider.autoDispose
    .family<SeerrServiceDetails, (SeerrType, int)>(
      (ref, key) {
        ref.watch(seerrRefreshProvider);
        return ref.watch(seerrApiProvider).service(key.$1, key.$2);
      },
      dependencies: [seerrApiProvider, seerrRefreshProvider],
      retry: (_, _) => null,
    );

String seerrTitle(AppLocalizations l, SeerrMedia media) =>
    media.title.isNotEmpty
    ? media.title
    : media.originalTitle.isNotEmpty
    ? media.originalTitle
    : l.seerrDetailUntitled;

String seerrSeasonName(AppLocalizations l, int number) =>
    number == 0 ? l.seerrDetailSpecials : l.seerrDetailSeason(number);

extension SeerrRequestRules on SeerrSession {
  Iterable<SeerrSeason> visibleSeasons(SeerrMedia media) => media.seasons.where(
    (s) => s.seasonNumber > 0 || settings.enableSpecialEpisodes,
  );

  bool canRequestVersion(SeerrMedia media, bool is4k) {
    if (is4k && !settings.supports4k(media.type)) return false;
    if (!user.permissions.canRequest(media.type, is4k: is4k)) return false;
    final status = media.statusFor(is4k);
    if (media.type == SeerrType.movie) return status.canRequest;
    return status != SeerrStatus.available &&
        visibleSeasons(media).any((s) => _canPick(s, is4k));
  }
}

bool _canPick(SeerrSeason season, bool is4k) =>
    season.episodeCount > 0 && season.statusFor(is4k).canRequest;

Future<void> showSeerrRequest(
  BuildContext context,
  WidgetRef ref,
  SeerrMedia media, {
  bool is4k = false,
}) => _showRequest(context, ref, media, is4k);

Future<void> editSeerrRequest(
  BuildContext context,
  WidgetRef ref,
  SeerrRequest request,
) => _showRequest(context, ref, request.media, request.is4k, request: request);

void seerrRequestNotice(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  displayInfoBar(
    context,
    alignment: Alignment.bottomRight,
    builder: (_, _) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: InfoBar(
        title: Text(message),
        isLong: error,
        severity: error ? InfoBarSeverity.error : InfoBarSeverity.success,
      ),
    ),
  );
}

typedef _Outcome = ({String message, bool approvalFailed});

Future<void> _showRequest(
  BuildContext context,
  WidgetRef ref,
  SeerrMedia media,
  bool is4k, {
  SeerrRequest? request,
}) async {
  final session = ref.read(seerrSessionProvider).requireValue;
  if (request != null &&
      (!session.user.permissions.manageRequests ||
          request.status != SeerrStatus.pending)) {
    return;
  }
  final container = ProviderScope.containerOf(context, listen: false);
  final api = ref.read(seerrApiProvider);
  final outcome = await showDialog<_Outcome>(
    context: context,
    builder: (dialog) => UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) {
          final l = AppLocalizations.of(context);
          final title = request != null
              ? l.seerrReqEditTitle
              : media.type == SeerrType.tv
              ? l.seerrReqCreateTv
              : l.seerrReqCreateMovie;
          final provider = seerrDetailProvider((
            api: api,
            userId: session.user.id,
            type: media.type,
            id: media.tmdbId,
          ));
          final result = ref.watch(provider);
          final detail = result.value;
          if (detail == null ||
              !identical(api, ref.watch(seerrApiProvider)) ||
              request == null && !session.canRequestVersion(detail, is4k)) {
            void close() => Navigator.pop(dialog);
            return ServerDialog(
              title: title,
              onClose: close,
              content: result.hasError
                  ? InfoBar.error(title: Text(l.seerrLoadFailed), isLong: true)
                  : result.isLoading
                  ? const ProgressBar()
                  : Text(l.seerrReqUnavailable),
              actions: [
                Button(onPressed: close, child: Text(l.close)),
                if (result.hasError)
                  FilledButton(
                    onPressed: () => ref.invalidate(provider),
                    child: Text(l.retry),
                  ),
              ],
            );
          }
          return _RequestDialog(
            title: title,
            session: session,
            media: detail,
            request: request,
            is4k: is4k,
            retry: result.hasError ? () => ref.invalidate(provider) : null,
          );
        },
      ),
    ),
  );
  if (outcome == null ||
      !context.mounted ||
      !identical(api, ref.read(seerrApiProvider))) {
    return;
  }
  refreshSeerr(ref);
  seerrRequestNotice(context, outcome.message, error: outcome.approvalFailed);
}

class _RequestDialog extends ConsumerStatefulWidget {
  const _RequestDialog({
    required this.title,
    required this.session,
    required this.media,
    required this.request,
    required this.is4k,
    required this.retry,
  });
  final String title;
  final SeerrSession session;
  final SeerrMedia media;
  final SeerrRequest? request;
  final bool is4k;
  final VoidCallback? retry;

  @override
  ConsumerState<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends ConsumerState<_RequestDialog> {
  late bool _is4k = widget.is4k;
  bool _saving = false;
  String? _error;
  late var _selected = widget.request?.seasons.toSet() ?? _initialSelection();
  bool get _series => widget.media.type == SeerrType.tv;
  bool get _allowPartial =>
      widget.request != null || widget.session.settings.partialRequestsEnabled;
  Iterable<SeerrSeason> get _seasons =>
      widget.session.visibleSeasons(widget.media);
  Set<int> get _eligible => {
    for (final season in _seasons)
      if (_canPick(season, _is4k) ||
          widget.request?.seasons.contains(season.seasonNumber) == true)
        season.seasonNumber,
  };

  Set<int> _initialSelection() {
    final choices = _eligible;
    return !_allowPartial || choices.length == 1 ? choices : <int>{};
  }

  // All overrides belong to the selected server, including tag IDs.
  int? _serverId, _profileId, _languageId;
  String? _root;
  Set<int>? _tags;
  void _changeServer(int? id) {
    _serverId = id;
    _profileId = _languageId = null;
    _root = null;
    _tags = null;
    _error = null;
  }

  Future<void> _submit(
    SeerrRequestOptions? options, {
    bool approve = false,
  }) async {
    if (_saving) return;
    final api = ref.read(seerrApiProvider);
    final l = AppLocalizations.of(context);
    final request = widget.request;
    final seasons = _selected.toList()..sort();
    if (_series && seasons.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    var saved = false;
    String message;
    try {
      if (request == null) {
        await api.createRequest(
          widget.media,
          is4k: _is4k,
          seasons: seasons,
          options: options,
        );
        message = l.seerrReqSubmitted;
      } else {
        await api.editRequest(
          request,
          seasons: _series ? seasons : null,
          options: options,
        );
        saved = true;
        if (approve) await api.approve(request.id);
        message = approve ? l.seerrReqSavedAndApproved : l.seerrReqSaved;
      }
    } catch (_) {
      if (!mounted) return;
      if (saved) {
        Navigator.pop(context, (
          message: l.seerrReqApprovalFailed,
          approvalFailed: true,
        ));
      } else {
        setState(() {
          _saving = false;
          _error = request == null
              ? l.seerrReqSubmitFailed
              : l.seerrReqSaveFailed;
        });
      }
      return;
    }
    if (mounted) {
      Navigator.pop(context, (message: message, approvalFailed: false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final editing = widget.request != null;
    final permissions = widget.session.user.permissions;
    final advanced = permissions.advanced ? _advanced(l) : null;
    final disabled =
        _saving ||
        widget.retry != null ||
        advanced?.ready == false ||
        _series && _selected.isEmpty;
    final name = seerrTitle(l, widget.media);
    final switchable =
        !editing && widget.session.canRequestVersion(widget.media, !_is4k);
    final version = [
      if (widget.media.year.isNotEmpty) widget.media.year,
      if (!switchable) _is4k ? '4K' : l.seerrReqStandard,
    ].join(' · ');
    void close() => Navigator.pop(context);
    // Fluent handles Escape with Navigator.pop, bypassing PopScope.canPop.
    return FocusScope(
      autofocus: true,
      onKeyEvent: (_, event) =>
          _saving && event.logicalKey == LogicalKeyboardKey.escape
          ? KeyEventResult.handled
          : KeyEventResult.ignored,
      child: PopScope(
        canPop: !_saving,
        child: ServerDialog(
          title: widget.title,
          onClose: _saving ? null : close,
          content: AbsorbPointer(
            absorbing: _saving,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (widget.retry != null) SeerrRetry(widget.retry!),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (version.isNotEmpty)
                  Text(
                    version,
                    style: const TextStyle(color: SealColors.textSecondary),
                  ),
                if (switchable)
                  _field(
                    l.seerrReqResolution,
                    _is4k,
                    {false: l.seerrReqStandard, true: '4K'},
                    (value) {
                      _is4k = value;
                      _changeServer(null);
                      _selected = _initialSelection();
                    },
                  ),
                if (_series) ..._seasonPicker(l),
                if (advanced != null) ...[
                  Text(
                    l.seerrReqAdvanced,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  advanced.body,
                ],
              ],
            ),
          ),
          notice: _saving
              ? const ProgressBar()
              : _error == null
              ? null
              : InfoBar.error(title: Text(_error!), isLong: true),
          actions: [
            SeerrButton(label: l.cancel, onPressed: _saving ? null : close),
            SeerrButton(
              label: editing ? l.seerrReqSave : l.seerrReqSubmit,
              primary: !editing,
              onPressed: disabled ? null : () => _submit(advanced?.options),
            ),
            if (editing)
              SeerrButton(
                label: l.seerrReqSaveApprove,
                primary: true,
                onPressed: disabled
                    ? null
                    : () => _submit(advanced?.options, approve: true),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _seasonPicker(AppLocalizations l) {
    final eligible = _eligible;
    final all = eligible.every(_selected.contains);
    return [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          Text(
            l.seerrReqSelectSeasons,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (_allowPartial && eligible.length > 1)
            SeerrButton(
              label: all ? l.seerrReqClear : l.seerrReqSelectAll,
              onPressed: () =>
                  setState(() => _selected = all ? <int>{} : eligible),
            ),
        ],
      ),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final s in _seasons)
            _pick(
              label: seerrSeasonName(l, s.seasonNumber),
              selected: _selected.contains(s.seasonNumber),
              suffix:
                  !eligible.contains(s.seasonNumber) &&
                      s.statusFor(_is4k) != SeerrStatus.unknown
                  ? SeerrStatusBadge(s.statusFor(_is4k))
                  : Text(l.episodeCount(s.episodeCount)),
              onPressed: !_allowPartial || !eligible.contains(s.seasonNumber)
                  ? null
                  : () => setState(() => _toggle(_selected, s.seasonNumber)),
            ),
        ],
      ),
    ];
  }

  void _toggle(Set<int> values, int id) {
    if (!values.remove(id)) values.add(id);
  }

  Widget _pick({
    required String label,
    required bool selected,
    required VoidCallback? onPressed,
    Widget? suffix,
  }) => Semantics(
    selected: selected,
    button: true,
    enabled: onPressed != null,
    child: HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        final hot = states.isHovered || states.isPressed;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: states.isFocused
                  ? SealColors.accent
                  : selected
                  ? SealColors.glassBorder
                  : SealColors.divider,
            ),
            color: selected
                ? SealColors.glassSelected
                : hot && !states.isDisabled
                ? SealColors.glassHover
                : const Color(0x0DFFFFFF),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: states.isDisabled
                  ? SealColors.textFaint
                  : selected
                  ? SealColors.textPrimary
                  : SealColors.textSecondary,
            ),
            child: Wrap(
              spacing: 5,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (selected || states.isDisabled)
                  Icon(
                    selected ? FluentIcons.check_mark : FluentIcons.lock,
                    size: 11,
                  ),
                Text(label),
                ?suffix,
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _field<T>(
    String title,
    T? value,
    Map<T, String> values,
    ValueChanged<T> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 5,
    children: [
      Text(
        title,
        style: const TextStyle(color: SealColors.textSecondary, fontSize: 12),
      ),
      Tooltip(
        message: values[value] ?? '—',
        child: GlassCombo<T>(
          isExpanded: true,
          value: value,
          items: [
            for (final entry in values.entries)
              ComboBoxItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: values.length < 2 && values.containsKey(value)
              ? null
              : (next) {
                  if (next != null && mounted) setState(() => change(next));
                },
        ),
      ),
    ],
  );

  ({Widget body, SeerrRequestOptions? options, bool ready}) _advanced(
    AppLocalizations l,
  ) {
    Widget waiting(bool error, VoidCallback retry) => error
        ? SeerrRetry(retry, message: l.seerrReqServicesFailed)
        : const ProgressBar();
    final type = widget.media.type;
    final provider = _servers(type);
    final services = ref.watch(provider);
    if (!services.hasValue) {
      return (
        ready: false,
        options: null,
        body: waiting(services.hasError, () => ref.invalidate(provider)),
      );
    }
    final servers = services.requireValue.where((s) => s.is4k == _is4k);
    if (servers.isEmpty) {
      return (
        ready: !services.hasError,
        options: null,
        body: services.hasError
            ? waiting(true, () => ref.invalidate(provider))
            : Text(l.seerrReqNoServices),
      );
    }
    final previous = widget.request?.options;
    final id = _serverId ?? previous?.serverId;
    final server =
        servers.where((s) => s.id == id).firstOrNull ??
        servers.where((s) => s.isDefault).firstOrNull ??
        servers.first;
    final choice = _field(l.seerrReqService, server.id, {
      for (final s in servers) s.id: s.name,
    }, _changeServer);
    final detailsProvider = _configuration((type, server.id));
    final config = ref.watch(detailsProvider);
    if (!config.hasValue) {
      return (
        ready: false,
        options: null,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            choice,
            if (services.hasError)
              waiting(true, () => ref.invalidate(provider)),
            waiting(config.hasError, () => ref.invalidate(detailsProvider)),
          ],
        ),
      );
    }
    final details = config.requireValue;
    final defaults = details.server;
    final saved =
        previous?.serverId == server.id ||
            previous?.serverId == null && _serverId == null
        ? previous
        : null;
    final anime = widget.media.isAnime;
    final profile =
        _profileId ??
        saved?.profileId ??
        (anime ? defaults.activeAnimeProfileId : null) ??
        defaults.activeProfileId;
    final root =
        _root ??
        saved?.rootFolder ??
        (anime ? defaults.activeAnimeDirectory : null) ??
        defaults.activeDirectory;
    final language =
        _languageId ??
        saved?.languageProfileId ??
        (anime ? defaults.activeAnimeLanguageProfileId : null) ??
        defaults.activeLanguageProfileId;
    final tags =
        _tags ??
        saved?.tags?.toSet() ??
        (anime ? defaults.activeAnimeTags : defaults.activeTags).toSet();
    final options = SeerrRequestOptions(
      serverId: server.id,
      profileId: profile,
      rootFolder: root,
      languageProfileId: language,
      tags: tags.toList(),
    );
    final quality = _field(l.seerrReqQuality, profile, {
      for (final p in details.profiles) p.id: p.name,
    }, (id) => _profileId = id);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (services.hasError) waiting(true, () => ref.invalidate(provider)),
        if (config.hasError)
          waiting(true, () => ref.invalidate(detailsProvider)),
        LayoutBuilder(
          builder: (context, bounds) =>
              bounds.maxWidth >=
                  360 * MediaQuery.textScalerOf(context).scale(14) / 14
              ? Row(
                  spacing: 10,
                  children: [
                    Expanded(child: choice),
                    Expanded(child: quality),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [choice, quality],
                ),
        ),
        _field(l.seerrReqRoot, root, {
          for (final folder in details.rootFolders)
            folder.path: [
              folder.path,
              if (folder.freeSpace case final free?)
                l.offlineSpaceLeft(formatBytes(free)),
            ].join(' · '),
        }, (path) => _root = path),
        if (details.languageProfiles.isNotEmpty)
          _field(l.seerrReqLanguage, language, {
            for (final p in details.languageProfiles) p.id: p.name,
          }, (id) => _languageId = id),
        if (details.tags.isNotEmpty) ...[
          Text(
            l.libraryTags,
            style: const TextStyle(
              fontSize: 12,
              color: SealColors.textSecondary,
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in details.tags)
                _pick(
                  label: tag.name,
                  selected: tags.contains(tag.id),
                  onPressed: () =>
                      setState(() => _toggle(_tags ??= tags, tag.id)),
                ),
            ],
          ),
        ],
      ],
    );
    return (
      ready: !services.hasError && !config.hasError,
      options: options,
      body: body,
    );
  }
}
