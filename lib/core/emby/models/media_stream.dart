import 'enums.dart';

/// A single audio / video / subtitle stream within a [MediaSourceInfo].
///
/// Field names mirror the Emby OpenAPI `MediaStream` schema (PascalCase in
/// JSON). Only the members we actually consume are modelled. StartupPayload
/// re-serialises every source through [toJson], so a field that is not
/// modelled here never reaches the player: keep the video metadata fields in
/// sync with `player/src/render_contract.cpp` and `videoDiagnostics()`.
class MediaStream {
  MediaStream({
    required this.index,
    required this.type,
    this.codec,
    this.language,
    this.displayTitle,
    this.realFrameRate,
    this.averageFrameRate,
    this.aspectRatio,
    this.bitRate,
    this.displayLanguage,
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
    this.bitDepth,
    this.level,
    this.codecTag,
    this.pixelFormat,
    this.colorPrimaries,
    this.colorSpace,
    this.colorTransfer,
    this.videoRange,
    this.videoType,
    this.profile,
    this.dvProfile,
    this.dvVersion,
    this.extendedVideoType,
    this.extendedVideoSubType,
    this.extendedVideoSubTypeDescription,
  });

  /// Stream index within the media source. Used to build subtitle URLs and to
  /// set `AudioStreamIndex` / `SubtitleStreamIndex`.
  final int index;
  final MediaStreamType type;
  final String? codec;
  final String? language;
  final String? displayTitle;
  final double? realFrameRate;
  final double? averageFrameRate;
  final String? aspectRatio;
  final int? bitRate;
  final String? displayLanguage;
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
  final int? bitDepth;
  final int? level;
  final String? codecTag;
  final String? pixelFormat;
  final String? colorPrimaries;
  final String? colorSpace;
  final String? colorTransfer;

  /// Dynamic range of a video stream. Real Emby servers report
  /// "SDR" / "HDR 10" / "DolbyVision" (not the short "DV" / "HLG" labels).
  /// The player uses it to pick its rendering policy.
  final String? videoRange;

  /// Emby's legacy video type, e.g. "HDR10" / "DolbyVision" / "SDR".
  final String? videoType;

  /// Codec profile, e.g. "Main 10" / "dvhe.05.06".
  final String? profile;

  /// Dolby Vision profile / version as reported by newer Emby servers.
  final String? dvProfile;
  final String? dvVersion;

  /// Emby's extended dynamic-range classification. This is what actually
  /// distinguishes a "pure" Dolby Vision stream (Profile 5, no HDR10
  /// baseline) from a DV stream with an HDR10-compatible base layer
  /// (e.g. `DoviProfile81` / "Profile 8.1 (HDR10 compatible)"). The player
  /// uses it to decide whether hardware decoding is safe by default.
  final String? extendedVideoType;
  final String? extendedVideoSubType;
  final String? extendedVideoSubTypeDescription;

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
      displayLanguage: json['DisplayLanguage']?.toString(),
      bitRate: _asInt(json['BitRate']),
      aspectRatio: json['AspectRatio']?.toString(),
      averageFrameRate: _asRate(json['AverageFrameRate']),
      realFrameRate: _asRate(json['RealFrameRate']),
      displayTitle: json['DisplayTitle'] as String?,
      title: json['Title'] as String?,
      isDefault: json['IsDefault'] as bool? ?? false,
      isForced: json['IsForced'] as bool? ?? false,
      isExternal: json['IsExternal'] as bool? ?? false,
      deliveryMethod: SubtitleDeliveryMethod.fromWire(
        json['DeliveryMethod'] as String?,
      ),
      deliveryUrl: json['DeliveryUrl'] as String?,
      path: json['Path'] as String?,
      channels: (json['Channels'] as num?)?.toInt(),
      height: (json['Height'] as num?)?.toInt(),
      width: (json['Width'] as num?)?.toInt(),
      bitDepth: _asInt(json['BitDepth']),
      level: _asInt(json['Level']),
      codecTag: json['CodecTag'] as String?,
      pixelFormat: json['PixelFormat'] as String?,
      colorPrimaries: json['ColorPrimaries'] as String?,
      colorSpace: json['ColorSpace'] as String?,
      colorTransfer: json['ColorTransfer'] as String?,
      videoRange: json['VideoRange'] as String?,
      videoType: json['VideoType'] as String?,
      profile: json['Profile'] as String?,
      dvProfile: json['DvProfile'] as String?,
      dvVersion: json['DvVersion'] as String?,
      extendedVideoType: json['ExtendedVideoType'] as String?,
      extendedVideoSubType: json['ExtendedVideoSubType'] as String?,
      extendedVideoSubTypeDescription:
          json['ExtendedVideoSubTypeDescription'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'Index': index,
    'Type': type.wire,
    if (codec != null) 'Codec': codec,
    if (language != null) 'Language': language,
    if (displayLanguage != null) 'DisplayLanguage': displayLanguage,
    if (bitRate != null) 'BitRate': bitRate,
    if (aspectRatio != null) 'AspectRatio': aspectRatio,
    if (averageFrameRate != null) 'AverageFrameRate': averageFrameRate,
    if (realFrameRate != null) 'RealFrameRate': realFrameRate,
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
    if (bitDepth != null) 'BitDepth': bitDepth,
    if (level != null) 'Level': level,
    if (codecTag != null) 'CodecTag': codecTag,
    if (pixelFormat != null) 'PixelFormat': pixelFormat,
    if (colorPrimaries != null) 'ColorPrimaries': colorPrimaries,
    if (colorSpace != null) 'ColorSpace': colorSpace,
    if (colorTransfer != null) 'ColorTransfer': colorTransfer,
    if (videoRange != null) 'VideoRange': videoRange,
    if (videoType != null) 'VideoType': videoType,
    if (profile != null) 'Profile': profile,
    if (dvProfile != null) 'DvProfile': dvProfile,
    if (dvVersion != null) 'DvVersion': dvVersion,
    if (extendedVideoType != null) 'ExtendedVideoType': extendedVideoType,
    if (extendedVideoSubType != null)
      'ExtendedVideoSubType': extendedVideoSubType,
    if (extendedVideoSubTypeDescription != null)
      'ExtendedVideoSubTypeDescription': extendedVideoSubTypeDescription,
  };
}

/// Emby sends `Level` / `BitDepth` as JSON numbers, but some servers serialise
/// them as strings. Accept both instead of throwing while parsing a source.
int? _asInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? _asRate(Object? value) {
  final rate = value is num
      ? value.toDouble()
      : value is String
      ? double.tryParse(value)
      : null;
  return rate != null && rate.isFinite && rate > 0 ? rate : null;
}
