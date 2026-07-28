import 'enums.dart';

/// A single audio / video / subtitle stream within a [MediaSourceInfo].
///
/// Field names mirror the Emby OpenAPI `MediaStream` schema (PascalCase in
/// JSON). Only the members we actually consume are modelled.
class MediaStream {
  MediaStream({
    required this.index,
    required this.type,
    this.codec,
    this.language,
    this.displayTitle,
    this.title,
    this.isDefault = false,
    this.isForced = false,
    this.isExternal = false,
    this.deliveryMethod,
    this.deliveryUrl,
    this.path,
    this.channels,
    this.height,
    this.width,
  });

  /// Stream index within the media source. Used to build subtitle URLs and to
  /// set `AudioStreamIndex` / `SubtitleStreamIndex`.
  final int index;
  final MediaStreamType type;
  final String? codec;
  final String? language;
  final String? displayTitle;
  final String? title;
  final bool isDefault;
  final bool isForced;
  final bool isExternal;

  /// Only meaningful for subtitle streams.
  final SubtitleDeliveryMethod? deliveryMethod;

  /// Server-provided (relative) delivery URL for external subtitles, if any.
  final String? deliveryUrl;
  final String? path;
  final int? channels;
  final int? height;
  final int? width;

  bool get isAudio => type == MediaStreamType.audio;
  bool get isSubtitle => type == MediaStreamType.subtitle;
  bool get isVideo => type == MediaStreamType.video;

  /// A human-friendly label for track menus.
  String get label {
    if (displayTitle != null && displayTitle!.isNotEmpty) return displayTitle!;
    if (title != null && title!.isNotEmpty) return title!;
    final parts = <String>[
      if (language != null && language!.isNotEmpty) language!,
      if (codec != null && codec!.isNotEmpty) codec!.toUpperCase(),
    ];
    return parts.isEmpty ? 'Track $index' : parts.join(' · ');
  }

  factory MediaStream.fromJson(Map<String, dynamic> json) {
    return MediaStream(
      index: (json['Index'] as num?)?.toInt() ?? -1,
      type: MediaStreamType.fromWire(json['Type'] as String?),
      codec: json['Codec'] as String?,
      language: json['Language'] as String?,
      displayTitle: json['DisplayTitle'] as String?,
      title: json['Title'] as String?,
      isDefault: json['IsDefault'] as bool? ?? false,
      isForced: json['IsForced'] as bool? ?? false,
      isExternal: json['IsExternal'] as bool? ?? false,
      deliveryMethod:
          SubtitleDeliveryMethod.fromWire(json['DeliveryMethod'] as String?),
      deliveryUrl: json['DeliveryUrl'] as String?,
      path: json['Path'] as String?,
      channels: (json['Channels'] as num?)?.toInt(),
      height: (json['Height'] as num?)?.toInt(),
      width: (json['Width'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'Index': index,
        'Type': type.wire,
        if (codec != null) 'Codec': codec,
        if (language != null) 'Language': language,
        if (displayTitle != null) 'DisplayTitle': displayTitle,
        if (title != null) 'Title': title,
        'IsDefault': isDefault,
        'IsForced': isForced,
        'IsExternal': isExternal,
        if (deliveryMethod != null) 'DeliveryMethod': deliveryMethod!.wire,
        if (deliveryUrl != null) 'DeliveryUrl': deliveryUrl,
        if (path != null) 'Path': path,
        if (channels != null) 'Channels': channels,
        if (height != null) 'Height': height,
        if (width != null) 'Width': width,
      };
}
