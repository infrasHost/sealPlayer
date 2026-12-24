import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_placeholder.dart';
import '../../core/widgets/skeleton.dart';
import '../servers/server_dialog.dart';
import 'seerr_dialogs.dart';
import 'seerr_models.dart';
import 'seerr_providers.dart';
import 'seerr_watch.dart';
import 'seerr_widgets.dart';

typedef _Filters = ({int page, String filter, SeerrType? type});

final _requests = FutureProvider.autoDispose
    .family<SeerrPageResult<SeerrRequest>, _Filters>(
      (ref, key) {
        ref.watch(seerrRefreshProvider);
        return ref
            .watch(seerrApiProvider)
            .requests(page: key.page, filter: key.filter, type: key.type);
      },
      dependencies: [seerrApiProvider, seerrRefreshProvider],
      retry: (_, _) => null,
    );

class SeerrRequestsView extends ConsumerStatefulWidget {
  const SeerrRequestsView({super.key});
  @override
  ConsumerState<SeerrRequestsView> createState() => _SeerrRequestsViewState();
}

class _SeerrRequestsViewState extends ConsumerState<SeerrRequestsView> {
  String _filter = 'all';
  SeerrType? _type;
  int _page = 1;

  void _go(int page) {
    setState(() => _page = page);
    seerrScrollToStart(context);
  }

  Widget _chips<T>(Map<T, String> labels, T current, ValueChanged<T> select) =>
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in labels.entries)
            Semantics(
              selected: item.key == current,
              child: HoverButton(
                onPressed: () => setState(() {
                  _page = 1;
                  select(item.key);
                }),
                builder: (_, states) {
                  final selected = item.key == current;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? SealColors.glassSelected
                          : states.isHovered || states.isPressed
                          ? SealColors.glassHover
                          : const Color(0x0DFFFFFF),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: states.isFocused
                            ? SealColors.accent
                            : selected
                            ? SealColors.glassBorder
                            : SealColors.divider,
                      ),
                    ),
                    child: Text(
                      item.value,
                      style: TextStyle(
                        fontSize: 12,
                        color: selected
                            ? SealColors.textPrimary
                            : SealColors.textSecondary,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final user = ref.watch(seerrSessionProvider).requireValue.user;
    final provider = _requests((page: _page, filter: _filter, type: _type));
    ref.listen(provider, (_, next) {
      // A deletion or approval can remove the last request on a filtered page.
      final pages = next.value?.totalPages;
      if (pages != null && pages < _page) _go(pages);
    });
    final result = ref.watch(provider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.lg,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 8,
          children: [
            _chips(
              {
                'all': l.libraryAll,
                'pending': l.seerrPending,
                'approved': l.seerrProcessing,
                'available': l.seerrAvailable,
                'declined': l.seerrDeclined,
                'failed': l.seerrFailed,
              },
              _filter,
              (filter) => _filter = filter,
            ),
            _chips<SeerrType?>(
              {
                null: l.seerrReqAllTypes,
                SeerrType.movie: l.seerrMovies,
                SeerrType.tv: l.seerrTv,
              },
              _type,
              (type) => _type = type,
            ),
          ],
        ),
        Text(
          user.permissions.manageRequests
              ? l.seerrReqScopeManage
              : user.permissions.viewRequests
              ? l.seerrReqScopeView
              : l.seerrReqScopeMine,
          style: const TextStyle(color: SealColors.textSecondary),
        ),
        if (result.hasError) SeerrRetry(() => ref.invalidate(provider)),
        if (result.hasValue || !result.hasError) ...[
          if (result.value?.results.isEmpty == true)
            SeerrMessage(
              title: l.seerrReqEmpty,
              description: l.seerrRequestEmptyHint,
            )
          else
            SeerrRequestGrid(requests: result.value?.results),
          if ((result.value?.totalPages ?? 0) > 1)
            SeerrPager(
              page: _page,
              totalPages: result.requireValue.totalPages,
              onPage: _go,
            ),
        ],
      ],
    );
  }
}

/// Both Discover and Requests use the same visibility and mutation rules.
class SeerrRequestGrid extends ConsumerWidget {
  const SeerrRequestGrid({super.key, required this.requests});
  final List<SeerrRequest>? requests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(seerrSessionProvider).requireValue.user;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = SealSpace.md;
        final width = box.maxWidth >= 720
            ? (box.maxWidth - gap) / 2
            : box.maxWidth;
        final rows = requests;
        final grid = Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            if (rows == null)
              for (var i = 0; i < 2; i++)
                SizedBox(
                  width: width,
                  child: const Padding(
                    padding: EdgeInsets.all(SealSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: SealSpace.md,
                      children: [
                        Row(
                          spacing: SealSpace.md,
                          children: [
                            SkeletonBox(
                              width: 66,
                              height: 99,
                              borderRadius: SealRadius.md,
                            ),
                            Expanded(child: SkeletonLines()),
                          ],
                        ),
                        SkeletonBox(width: 128, height: 36, borderRadius: 18),
                      ],
                    ),
                  ),
                )
            else
              for (final request in rows)
                if (user.permissions.viewRequests ||
                    request.requestedBy.id == user.id)
                  SizedBox(
                    key: ValueKey(request.id),
                    width: width,
                    child: _RequestCard(request: request, user: user),
                  ),
          ],
        );
        return rows == null ? SkeletonGroup(child: grid) : grid;
      },
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.request, required this.user});
  final SeerrRequest request;
  final SeerrUser user;
  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _busy = false;
  bool get _mine => widget.request.requestedBy.id == widget.user.id;
  bool get _manage => widget.user.permissions.manageRequests;

  Future<void> _run(Future<void> Function(int) action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(widget.request.id);
      if (!mounted) return;
      refreshSeerr(ref);
      seerrRequestNotice(context, success);
    } catch (_) {
      if (!mounted) return;
      seerrRequestNotice(
        context,
        AppLocalizations.of(context).seerrReqActionFailed,
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final l = AppLocalizations.of(context);
    final action = _manage ? l.seerrReqDelete : l.seerrReqCancel;
    final api = ref.read(seerrApiProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => ServerDialog(
        title: action,
        onClose: () => Navigator.pop(dialog),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(seerrTitle(l, widget.request.media)),
            Text(_manage ? l.seerrReqConfirmDelete : l.seerrReqConfirmCancel),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l.seerrReqKeep),
          ),
          SeerrButton(
            label: action,
            color: SeerrColors.danger,
            onPressed: () => Navigator.pop(dialog, true),
          ),
        ],
      ),
    );
    if (mounted &&
        confirmed == true &&
        identical(api, ref.read(seerrApiProvider))) {
      await _run(
        api.deleteRequest,
        _manage ? l.seerrReqDeleted : l.seerrReqCancelled,
      );
    }
  }

  Widget _actions(AppLocalizations l) {
    final request = widget.request;
    final pending = request.status == SeerrStatus.pending;
    final api = ref.read(seerrApiProvider);
    final approve = _manage && pending;
    final retry = _manage && request.status == SeerrStatus.failed;
    final actions = [
      if (request.media.statusFor(request.is4k).canWatch)
        SeerrButton(
          label: l.seerrWatch,
          primary: !approve && !retry,
          icon: FluentIcons.play_solid,
          onPressed: () =>
              watchInSeal(context, ref, request.media, is4k: request.is4k),
        ),
      if (approve) ...[
        SeerrButton(
          label: l.seerrReqApprove,
          primary: true,
          icon: FluentIcons.check_mark,
          onPressed: () => _run(api.approve, l.seerrReqApproved),
        ),
        SeerrButton(
          label: l.seerrReqDecline,
          icon: FluentIcons.chrome_close,
          onPressed: () => _run(api.decline, l.seerrReqDeclined),
        ),
        SeerrButton(
          label: l.seerrReqEdit,
          icon: FluentIcons.edit,
          onPressed: () => editSeerrRequest(context, ref, request),
        ),
      ],
      if (retry)
        SeerrButton(
          label: l.retry,
          primary: true,
          icon: FluentIcons.refresh,
          onPressed: () => _run(api.retry, l.seerrReqRetried),
        ),
      if (_manage)
        SeerrButton(label: l.seerrReqDelete, onPressed: _remove)
      else if (_mine && pending)
        SeerrButton(label: l.seerrReqCancel, onPressed: _remove),
    ];
    return actions.isEmpty
        ? Text(l.seerrReqNoActions, style: _caption)
        : Stack(
            alignment: Alignment.centerLeft,
            children: [
              Visibility(
                visible: !_busy,
                maintainSize: true,
                maintainState: true,
                maintainAnimation: true,
                child: Wrap(
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ),
              if (_busy)
                const Positioned.fill(child: Center(child: ProgressBar())),
            ],
          );
  }

  static const _caption = TextStyle(fontSize: 12, color: SealColors.textFaint);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final request = widget.request;
    final media = request.media;
    final user = request.requestedBy;
    final title = seerrTitle(l, media);
    final subtitle = [
      if (media.year.isNotEmpty) media.year,
      media.type == SeerrType.tv ? l.seerrTv : l.seerrMovie,
      if (request.seasons.isNotEmpty)
        request.seasons.map((n) => 'S$n').join(', '),
    ].join(' · ');
    void open() => openSeerrDetail(context, media);
    return Container(
      padding: const EdgeInsets.all(SealSpace.md),
      decoration: BoxDecoration(
        color: SealColors.glassTint,
        borderRadius: BorderRadius.circular(SealRadius.lg),
        border: Border.all(color: SealColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.md,
        children: [
          Tooltip(
            message: title,
            child: HoverButton(
              onPressed: open,
              builder: (_, states) => FocusBorder(
                focused: states.isFocused,
                style: const FocusThemeData(
                  borderRadius: BorderRadius.all(
                    Radius.circular(SealRadius.md),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: SealSpace.md,
                  children: [
                    SizedBox(
                      width: 66,
                      child: AspectRatio(
                        aspectRatio: 2 / 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(SealRadius.md),
                          child: SeerrImage(media.posterPath),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: SealColors.textPrimary,
                              decoration: states.isHovered
                                  ? TextDecoration.underline
                                  : null,
                            ),
                          ),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _caption,
                          ),
                          Row(
                            spacing: 6,
                            children: [
                              ClipOval(
                                child: SizedBox.square(
                                  dimension: 18,
                                  child: SeerrImage(user.avatar, avatar: true),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  [
                                    if (user.displayName.isNotEmpty)
                                      user.displayName,
                                    if (_mine) l.seerrReqMine,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: SealColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(l.seerrReqStatus, style: _caption),
                              SeerrStatusBadge(request.status),
                              if (request.is4k) const SeerrTag('4K'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _actions(l),
        ],
      ),
    );
  }
}
