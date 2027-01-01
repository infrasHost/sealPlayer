import 'package:fluent_ui/fluent_ui.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart' show SectionTitle;
import '../../core/widgets/media_title.dart';
import '../../core/widgets/section_rail.dart';
import '../detail/detail_sections.dart'
    show DetailOverviewText, openExternalLink;
import 'seerr_dialogs.dart';
import 'seerr_models.dart';
import 'seerr_widgets.dart';

String seerrDate(AppLocalizations l, String day) =>
    DateFormat.yMMMd(l.localeName).format(DateTime.parse('${day}T00:00:00Z'));

class SeerrDetailInfo extends StatefulWidget {
  const SeerrDetailInfo({
    super.key,
    required this.media,
    this.seasons,
    this.openLink = openExternalLink,
  });
  final Future<void> Function(BuildContext, String) openLink;
  final SeerrMedia media;
  final Widget? seasons;

  @override
  State<SeerrDetailInfo> createState() => _SeerrDetailInfoState();
}

class _SeerrDetailInfoState extends State<SeerrDetailInfo> {
  bool _fullOverview = false;
  bool _fullCrew = false;

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    final l = AppLocalizations.of(context);
    final groups = [
      if (media.tagline case final tagline?)
        Text(
          tagline,
          style: const TextStyle(
            fontSize: 18,
            fontStyle: FontStyle.italic,
            color: SealColors.textSecondary,
          ),
        ),
      if (media.overview.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.seerrDetailOverview,
              style: FluentTheme.of(context).typography.subtitle,
            ),
            DetailOverviewText(
              text: media.overview,
              expanded: _fullOverview,
              onToggle: () => setState(() => _fullOverview = !_fullOverview),
            ),
          ],
        ),
      if (media.crew.isNotEmpty || media.createdBy.isNotEmpty) _crew(l),
      if (media.keywords.isNotEmpty)
        Semantics(
          label: l.seerrDetailKeywords,
          child: Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: [for (final keyword in media.keywords) SeerrTag(keyword)],
          ),
        ),
    ];
    final facts = _Facts(media, widget.openLink);
    return LayoutBuilder(
      builder: (context, box) {
        if (groups.isEmpty && widget.seasons == null) {
          return Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: facts,
            ),
          );
        }
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final stacked = box.maxWidth < 720 * scale.clamp(1, 1.5);
        final main = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.lg,
          children: [...groups, if (stacked) facts, ?widget.seasons],
        );
        // Keep the season list mounted when the facts move between columns.
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SealSpace.xl,
          children: [
            Expanded(child: main),
            if (!stacked)
              SizedBox(width: (box.maxWidth / 4).clamp(248, 320), child: facts),
          ],
        );
      },
    );
  }

  Widget _crew(AppLocalizations l) {
    final media = widget.media;
    // Preserve billing order within each job, including people with several jobs.
    final people = {
      for (final name in media.createdBy) (name: name, job: 'Creator'),
      for (final job in [
        'Creator',
        'Director',
        'Writer',
        'Screenplay',
        'Story',
        'Producer',
        'Executive Producer',
        'Editor',
      ])
        ...media.crew.where((member) => member.job == job),
      ...media.crew,
    };
    return LayoutBuilder(
      builder: (context, box) {
        final columns =
            (box.maxWidth / MediaQuery.textScalerOf(context).scale(160))
                .floor()
                .clamp(1, 3);
        final width = (box.maxWidth - SealSpace.lg * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.sm,
          children: [
            Wrap(
              spacing: SealSpace.lg,
              runSpacing: SealSpace.md,
              children: [
                for (final member in _fullCrew ? people : people.take(6))
                  SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          seerrJobLabel(l, member.job),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          member.name,
                          style: const TextStyle(
                            color: SealColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (people.length > 6)
              Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  expanded: _fullCrew,
                  child: HyperlinkButton(
                    onPressed: () => setState(() => _fullCrew = !_fullCrew),
                    child: Text(
                      _fullCrew ? l.overviewCollapse : l.seerrDetailFullCrew,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts(this.media, this.openLink);
  final Future<void> Function(BuildContext, String) openLink;
  final SeerrMedia media;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tv = media.type == SeerrType.tv;
    String dollars(num amount) => NumberFormat.currency(
      locale: l.localeName,
      symbol: r'US$',
      decimalDigits: amount == amount.truncate() ? 0 : 2,
    ).format(amount);
    String airing(SeerrEpisode episode) => [
      [
        if (episode.seasonNumber case final number?) seerrSeasonName(l, number),
        if (episode.episodeNumber > 0)
          l.seerrDetailEpisode(episode.episodeNumber),
        if (episode.name.isNotEmpty) episode.name,
      ].join(' · '),
      if (episode.airDate.isNotEmpty) seerrDate(l, episode.airDate),
    ].where((line) => line.isNotEmpty).join('\n');
    final rows = <String, String>{
      if (media.originalTitle.isNotEmpty &&
          media.originalTitle != seerrTitle(l, media))
        l.seerrDetailOriginalTitle: media.originalTitle,
      if (media.releaseStatus case final status?)
        (tv ? l.seerrDetailAirStatus : l.seerrDetailReleaseStatus):
            seerrReleaseLabel(l, status),
      if (media.releaseDate.isNotEmpty)
        (tv ? l.seerrDetailFirstAirDate : l.seerrDetailReleaseDate): seerrDate(
          l,
          media.releaseDate,
        ),
      if (media.lastAirDate.isNotEmpty)
        l.seerrDetailLastAirDate: seerrDate(l, media.lastAirDate),
      if (media.numberOfEpisodes case final count?)
        l.seerrDetailTotalEpisodes: l.episodeCount(count),
      if (media.networks.isNotEmpty)
        l.seerrDetailNetworks: media.networks.join('\n'),
      if (media.revenue case final amount?)
        l.seerrDetailRevenue: dollars(amount),
      if (media.budget case final amount?) l.seerrDetailBudget: dollars(amount),
      l.seerrDetailOriginalLanguage: ?media.originalLanguage,
      if (media.productionCountries.isNotEmpty)
        l.seerrDetailCountries: media.productionCountries.join('\n'),
      if (media.productionCompanies.isNotEmpty)
        l.seerrDetailCompanies: media.productionCompanies.join('\n'),
      l.seerrDetailCollection: ?media.collection,
      if (media.streaming case final streaming?)
        '${l.seerrDetailStreaming} (${streaming.region})': streaming.providers
            .join('\n'),
      if (media.lastEpisodeToAir case final episode?)
        l.seerrDetailLatestEpisode: airing(episode),
      if (media.nextEpisodeToAir case final episode?)
        l.playerNextEpisode: airing(episode),
    };
    final score = mediaMetadata(
      rating: media.rating,
      style: const TextStyle(
        color: SealColors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    );
    Widget link(String name, String url) => Tooltip(
      message: url,
      child: SeerrButton(
        label: name,
        icon: FluentIcons.link,
        onPressed: () => openLink(context, url),
      ),
    );
    final links = Wrap(
      alignment: WrapAlignment.center,
      spacing: SealSpace.sm,
      runSpacing: SealSpace.sm,
      children: [
        link('TMDB', media.tmdbUrl),
        if (media.imdbUrl case final url?) link('IMDb', url),
      ],
    );
    if (score == null && rows.isEmpty) {
      return Align(alignment: Alignment.centerLeft, child: links);
    }
    return WindowGlass(
      radius: SealRadius.lg,
      blur: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SealSpace.md,
          vertical: SealSpace.xs,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final stacked =
                box.maxWidth < MediaQuery.textScalerOf(context).scale(212);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (score != null) _row('TMDB', score, stacked),
                for (final row in rows.entries)
                  _row(
                    row.key,
                    Text(
                      row.value,
                      textAlign: stacked ? TextAlign.start : TextAlign.end,
                      style: const TextStyle(color: SealColors.textSecondary),
                    ),
                    stacked,
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: SealSpace.sm),
                  child: links,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _row(String label, Widget value, bool stacked) {
    final title = Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w600),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: SealSpace.sm),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SealColors.divider)),
      ),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: SealSpace.xs,
              children: [title, value],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: SealSpace.sm,
              children: [
                Expanded(flex: 2, child: title),
                Expanded(
                  flex: 3,
                  child: Align(alignment: Alignment.centerRight, child: value),
                ),
              ],
            ),
    );
  }
}

class SeerrCastRail extends StatelessWidget {
  const SeerrCastRail(this.cast, {super.key});
  final List<SeerrCastMember> cast;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        AppLocalizations.of(context).seerrDetailCast,
        horizontalPadding: 0,
      ),
      SectionRail(
        key: const PageStorageKey('cast'),
        padding: EdgeInsets.zero,
        height: 90 + MediaQuery.textScalerOf(context).scale(76),
        itemCount: cast.length,
        itemWidth: 120,
        arrows: RailArrows.onHover,
        itemBuilder: (context, index) {
          final person = cast[index];
          return Tooltip(
            message: [person.name, ?person.character].join('\n'),
            child: Column(
              spacing: SealSpace.xs,
              children: [
                SizedBox.square(
                  dimension: 90,
                  child: ClipOval(
                    child: SeerrImage(
                      person.profilePath,
                      fallbackIcon: FluentIcons.contact,
                    ),
                  ),
                ),
                Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (person.character case final role?)
                  Text(
                    role,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: SealColors.textSecondary,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ],
  );
}
