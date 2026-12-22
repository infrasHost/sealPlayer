/// Subset of Emby's BaseItemDto used for library browsing and detail views.
///
/// Emby returns these from /Users/{UserId}/Items and /Users/{UserId}/Views.
/// Only the fields the UI consumes are modelled; keys are PascalCase.
library;

import 'media_source_info.dart';
import 'media_stream.dart';

/// User playback progress on an item, if any.
class UserItemData {
  const UserItemData({
    this.playedPercentage,
    this.playbackPositionTicks = 0,
    this.played = false,
    this.isFavorite = false,
    this.unplayedItemCount,
    this.playCount = 0,
    this.lastPlayedDate,
  });

  final double? playedPercentage;
  final int playbackPositionTicks;
  final bool played;
  final bool isFavorite;
  final int? unplayedItemCount;
  final int playCount;
  final DateTime? lastPlayedDate;

  factory UserItemData.fromJson(Map<String, dynamic> json) => UserItemData(
        playedPercentage: (json['PlayedPercentage'] as num?)?.toDouble(),
        playbackPositionTicks:
            (json['PlaybackPositionTicks'] as num?)?.toInt() ?? 0,
        played: json['Played'] as bool? ?? false,
        isFavorite: json['IsFavorite'] as bool? ?? false,
        unplayedItemCount: (json['UnplayedItemCount'] as num?)?.toInt(),
        playCount: (json['PlayCount'] as num?)?.toInt() ?? 0,
        lastPlayedDate: json['LastPlayedDate'] is String
            ? DateTime.tryParse(json['LastPlayedDate'] as String)
            : null,
      );

  Map<String, dynamic> toJson() => {
        if (playedPercentage != null) 'PlayedPercentage': playedPercentage,
        'PlaybackPositionTicks': playbackPositionTicks,
        'Played': played,
        'IsFavorite': isFavorite,
        if (unplayedItemCount != null) 'UnplayedItemCount': unplayedItemCount,
        'PlayCount': playCount,
        if (lastPlayedDate != null)
          'LastPlayedDate': lastPlayedDate!.toIso8601String(),
      };
}

class ChapterInfo {
  const ChapterInfo({
    required this.startPositionTicks,
    this.name = '',
    this.imageTag,
    this.markerType = 'Chapter',
    this.chapterIndex,
  });

  final int startPositionTicks;
  final String name;
  final String? imageTag;
  final String markerType;
  final int? chapterIndex;

  factory ChapterInfo.fromJson(Map<String, dynamic> json) => ChapterInfo(
        startPositionTicks: (json['StartPositionTicks'] as num?)?.toInt() ?? 0,
        name: json['Name'] as String? ?? '',
        imageTag: json['ImageTag'] as String?,
        markerType: json['MarkerType'] as String? ?? 'Chapter',
        chapterIndex: (json['ChapterIndex'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'StartPositionTicks': startPositionTicks,
        'Name': name,
        if (imageTag != null) 'ImageTag': imageTag,
        'MarkerType': markerType,
        if (chapterIndex != null) 'ChapterIndex': chapterIndex,
      };
}

class ExternalUrl {
  const ExternalUrl({required this.name, required this.url});

  final String name;
  final String url;

  factory ExternalUrl.fromJson(Map<String, dynamic> json) => ExternalUrl(
        name: json['Name'] as String? ?? '',
        url: json['Url'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {'Name': name, 'Url': url};
}

/// A person credited on an item (actor, director, writer, ...).
class Person {
  const Person({
    required this.id,
    required this.name,
    this.role,
    this.type,
    this.primaryImageTag,
  });

  final String id;
  final String name;

  /// The character an actor plays, when [type] == "Actor".
  final String? role;

  /// "Actor", "Director", "Writer", "GuestStar", ...
  final String? type;
  final String? primaryImageTag;

  bool get hasPrimaryImage => primaryImageTag != null;

  /// The person as a browsable item (`Type: Person`), so the generic list
  /// screen can show everything they appear in.
  BaseItem toBaseItem() => BaseItem(
        id: id,
        name: name,
        type: 'Person',
        imageTags:
            primaryImageTag == null ? const {} : {'Primary': primaryImageTag!},
      );

  factory Person.fromJson(Map<String, dynamic> json) => Person(
        id: (json['Id'] as String?) ?? '',
        name: (json['Name'] as String?) ?? '',
        role: json['Role'] as String?,
        type: json['Type'] as String?,
        primaryImageTag: json['PrimaryImageTag'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'Id': id,
        'Name': name,
        if (role != null) 'Role': role,
        if (type != null) 'Type': type,
        if (primaryImageTag != null) 'PrimaryImageTag': primaryImageTag,
      };
}

/// A library item: movie, series, episode, folder/library view, etc.
class BaseItem {
  BaseItem({
    required this.id,
    required this.name,
    this.type,
    this.collectionType,
    this.overview,
    this.runTimeTicks,
    this.productionYear,
    this.indexNumber,
    this.parentIndexNumber,
    this.seriesName,
    this.seriesId,
    this.seasonId,
    this.seasonName,
    this.isFolder = false,
    this.imageTags = const {},
    this.backdropImageTags = const [],
    this.seriesPrimaryImageTag,
    this.parentLogoItemId,
    this.parentLogoImageTag,
    this.communityRating,
    this.officialRating,
    this.criticRating,
    this.premiereDate,
    this.genres = const [],
    this.studios = const [],
    this.studioIds = const [],
    this.people = const [],
    this.childCount,
    this.primaryImageAspectRatio,
    this.userData,
    this.dateCreated,
    this.taglines = const [],
    this.providerIds = const {},
    this.externalUrls = const [],
    this.chapters = const [],
    this.mediaSources = const [],
    this.trickplay = const {},
    this.mediaStreams = const [],
    this.path,
    this.container,
    this.size,
    this.parentBackdropItemId,
    this.channelNumber,
    this.currentProgram,
    this.startDate,
    this.endDate,
  });

  final String id;
  final String name;

  /// e.g. "Movie", "Series", "Season", "Episode", "Folder", "CollectionFolder".
  final String? type;

  /// For library views: "movies", "tvshows", "music", ...
  final String? collectionType;

  final String? overview;
  final int? runTimeTicks;
  final int? productionYear;

  /// Episode number within a season / season number.
  final int? indexNumber;
  final int? parentIndexNumber;
  final String? seriesName;

  /// For Episodes/Seasons: the owning series and season ids.
  final String? seriesId;
  final String? seasonId;
  final String? seasonName;

  final bool isFolder;

  /// Image kind -> tag (e.g. {"Primary": "abc123"}); tag is used for cache-safe
  /// image URLs.
  final Map<String, String> imageTags;
  final List<String> backdropImageTags;

  /// For Episodes: the parent series' primary image tag (so we can show a
  /// poster even though the episode itself only has a thumbnail).
  final String? seriesPrimaryImageTag;

  /// For Episodes: the ancestor (usually the series) that has a logo, and its
  /// cache tag. Emby supplies these instead of an own logo.
  final String? parentLogoItemId;
  final String? parentLogoImageTag;

  /// TMDB-style 0-10 rating, MPAA/age rating, and critic (Rotten Tomatoes) %.
  final double? communityRating;
  final String? officialRating;
  final double? criticRating;

  final DateTime? premiereDate;
  final List<String> genres;
  final List<String> studios;

  /// Ids matching [studios] by position (empty for entries without an Id).
  final List<String> studioIds;
  final List<Person> people;

  /// Number of children (episodes in a season, seasons in a series, ...).
  final int? childCount;
  final double? primaryImageAspectRatio;

  final UserItemData? userData;
  final DateTime? dateCreated;
  final List<String> taglines;
  final Map<String, String> providerIds;
  final List<ExternalUrl> externalUrls;
  final List<ChapterInfo> chapters;
  final List<MediaSourceInfo> mediaSources;
  final Map<String, dynamic> trickplay;
  final List<MediaStream> mediaStreams;
  final String? path;
  final String? container;
  final int? size;
  final String? parentBackdropItemId;

  /// Live TV: a channel's number and the programme on air now.
  final String? channelNumber;
  final BaseItem? currentProgram;

  /// Live TV: when a programme starts and ends.
  final DateTime? startDate;
  final DateTime? endDate;

  bool get hasPrimaryImage => imageTags.containsKey('Primary');
  String? get primaryImageTag => imageTags['Primary'];

  String? get logoImageTag => imageTags['Logo'];

  /// Where to fetch this item's logo: its own, else the inherited parent/series
  /// logo. The tag is also the cache version, so an image change gets a new URL.
  ({String itemId, String tag})? get logo {
    final own = logoImageTag;
    if (own != null) return (itemId: id, tag: own);
    final tag = parentLogoImageTag;
    if (tag == null) return null;
    final parent = parentLogoItemId ?? (type == 'Episode' ? seriesId : null);
    return parent == null ? null : (itemId: parent, tag: tag);
  }

  bool get hasBackdrop => backdropImageTags.isNotEmpty;
  String? get backdropImageTag =>
      backdropImageTags.isNotEmpty ? backdropImageTags.first : null;

  List<Person> get cast =>
      people.where((p) => p.type == 'Actor' || p.type == 'GuestStar').toList();
  List<Person> get directors =>
      people.where((p) => p.type == 'Director').toList();

  /// A display label combining series/season/episode context when present.
  String get displayTitle {
    if (type == 'Episode' && seriesName != null) {
      final s = parentIndexNumber;
      final e = indexNumber;
      final code = (s != null && e != null)
          ? 'S${s.toString().padLeft(2, '0')}E${e.toString().padLeft(2, '0')} '
          : '';
      return '$seriesName · $code$name';
    }
    return name;
  }

  factory BaseItem.fromJson(Map<String, dynamic> json) {
    final tags = <String, String>{};
    final rawTags = json['ImageTags'];
    if (rawTags is Map) {
      rawTags.forEach((k, v) {
        if (v is String) tags[k.toString()] = v;
      });
    }
    List<String> stringList(String key) =>
        (json[key] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    DateTime? parseDate(String key) {
      final v = json[key];
      return v is String ? DateTime.tryParse(v) : null;
    }

    return BaseItem(
      id: json['Id'] as String,
      name: (json['Name'] as String?) ?? '',
      type: json['Type'] as String?,
      collectionType: json['CollectionType'] as String?,
      overview: json['Overview'] as String?,
      runTimeTicks: (json['RunTimeTicks'] as num?)?.toInt(),
      productionYear: (json['ProductionYear'] as num?)?.toInt(),
      indexNumber: (json['IndexNumber'] as num?)?.toInt(),
      parentIndexNumber: (json['ParentIndexNumber'] as num?)?.toInt(),
      seriesName: json['SeriesName'] as String?,
      seriesId: json['SeriesId'] as String?,
      seasonId: json['SeasonId'] as String?,
      seasonName: json['SeasonName'] as String?,
      isFolder: json['IsFolder'] as bool? ?? false,
      imageTags: tags,
      backdropImageTags: stringList('BackdropImageTags'),
      seriesPrimaryImageTag: json['SeriesPrimaryImageTag'] as String?,
      parentLogoItemId: json['ParentLogoItemId'] as String?,
      parentLogoImageTag: json['ParentLogoImageTag'] as String?,
      communityRating: (json['CommunityRating'] as num?)?.toDouble(),
      officialRating: json['OfficialRating'] as String?,
      criticRating: (json['CriticRating'] as num?)?.toDouble(),
      premiereDate: parseDate('PremiereDate'),
      genres: stringList('Genres'),
      studios: (json['Studios'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((e) => (e['Name'] as String?) ?? '')
          .where((s) => s.isNotEmpty)
          .toList(),
      studioIds: (json['Studios'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .where((e) => ((e['Name'] as String?) ?? '').isNotEmpty)
          .map((e) => e['Id']?.toString() ?? '')
          .toList(),
      people: (json['People'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((e) => Person.fromJson(e))
          .toList(),
      childCount: (json['ChildCount'] as num?)?.toInt(),
      primaryImageAspectRatio:
          (json['PrimaryImageAspectRatio'] as num?)?.toDouble(),
      userData: json['UserData'] == null
          ? null
          : UserItemData.fromJson(json['UserData'] as Map<String, dynamic>),
      dateCreated: parseDate('DateCreated'),
      taglines: stringList('Taglines'),
      providerIds: (json['ProviderIds'] is Map)
          ? (json['ProviderIds'] as Map).map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const {},
      externalUrls: (json['ExternalUrls'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ExternalUrl.fromJson)
          .where((e) => e.url.isNotEmpty)
          .toList(),
      chapters: (json['Chapters'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ChapterInfo.fromJson)
          .toList(),
      trickplay: json['Trickplay'] is Map<String, dynamic> ? json['Trickplay'] : const {},
      mediaSources: (json['MediaSources'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(MediaSourceInfo.fromJson)
          .toList(),
      mediaStreams: (json['MediaStreams'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(MediaStream.fromJson)
          .toList(),
      path: json['Path'] as String?,
      container: json['Container'] as String?,
      size: (json['Size'] as num?)?.toInt(),
      parentBackdropItemId: json['ParentBackdropItemId'] as String?,
      channelNumber: json['ChannelNumber'] as String?,
      currentProgram: json['CurrentProgram'] is Map && (json['CurrentProgram'] as Map)['Id'] is String
          ? BaseItem.fromJson((json['CurrentProgram'] as Map).cast<String, dynamic>())
          : null,
      startDate: parseDate('StartDate'),
      endDate: parseDate('EndDate'),
    );
  }

  Map<String, dynamic> toJson() => {
        'Id': id,
        'Name': name,
        if (type != null) 'Type': type,
        if (collectionType != null) 'CollectionType': collectionType,
        if (overview != null) 'Overview': overview,
        if (runTimeTicks != null) 'RunTimeTicks': runTimeTicks,
        if (productionYear != null) 'ProductionYear': productionYear,
        if (indexNumber != null) 'IndexNumber': indexNumber,
        if (parentIndexNumber != null) 'ParentIndexNumber': parentIndexNumber,
        if (seriesName != null) 'SeriesName': seriesName,
        if (seriesId != null) 'SeriesId': seriesId,
        if (seasonId != null) 'SeasonId': seasonId,
        if (seasonName != null) 'SeasonName': seasonName,
        'IsFolder': isFolder,
        'ImageTags': imageTags,
        'BackdropImageTags': backdropImageTags,
        if (seriesPrimaryImageTag != null)
          'SeriesPrimaryImageTag': seriesPrimaryImageTag,
        if (parentLogoItemId != null) 'ParentLogoItemId': parentLogoItemId,
        if (parentLogoImageTag != null)
          'ParentLogoImageTag': parentLogoImageTag,
        if (communityRating != null) 'CommunityRating': communityRating,
        if (officialRating != null) 'OfficialRating': officialRating,
        if (criticRating != null) 'CriticRating': criticRating,
        if (premiereDate != null)
          'PremiereDate': premiereDate!.toIso8601String(),
        'Genres': genres,
        'Studios': [
          for (var i = 0; i < studios.length; i++)
            {
              'Name': studios[i],
              if (i < studioIds.length && studioIds[i].isNotEmpty)
                'Id': studioIds[i],
            },
        ],
        'People': people.map((e) => e.toJson()).toList(),
        if (childCount != null) 'ChildCount': childCount,
        if (primaryImageAspectRatio != null)
          'PrimaryImageAspectRatio': primaryImageAspectRatio,
        if (userData != null) 'UserData': userData!.toJson(),
        if (dateCreated != null) 'DateCreated': dateCreated!.toIso8601String(),
        'Taglines': taglines,
        'ProviderIds': providerIds,
        'ExternalUrls': externalUrls.map((e) => e.toJson()).toList(),
        'Chapters': chapters.map((e) => e.toJson()).toList(),
        if (trickplay.isNotEmpty) 'Trickplay': trickplay,
        'MediaSources': mediaSources.map((e) => e.toJson()).toList(),
        'MediaStreams': mediaStreams.map((e) => e.toJson()).toList(),
        if (path != null) 'Path': path,
        if (container != null) 'Container': container,
        if (size != null) 'Size': size,
        if (parentBackdropItemId != null)
          'ParentBackdropItemId': parentBackdropItemId,
      };
}

/// Paged result of an items query: {Items, TotalRecordCount}.
class ItemsResult {
  const ItemsResult({required this.items, this.totalRecordCount = 0});

  final List<BaseItem> items;
  final int totalRecordCount;

  factory ItemsResult.fromJson(Map<String, dynamic> json) => ItemsResult(
        items: (json['Items'] as List<dynamic>? ?? [])
            .map((e) => BaseItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        totalRecordCount: (json['TotalRecordCount'] as num?)?.toInt() ?? 0,
      );
}
