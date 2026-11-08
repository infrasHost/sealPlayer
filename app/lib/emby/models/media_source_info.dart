import 'enums.dart';
import 'media_stream.dart';

/// A single playable source for an item (subset of Emby's MediaSourceInfo).
///
/// The server decides compatibility for us: we read the `Supports*` flags and
/// the pre-built URLs rather than computing anything client-side.
class MediaSourceInfo {
  MediaSourceInfo({
    required this.id,
    this.container,
    this.path,
    this.protocol,
    this.name,
    this.runTimeTicks,
    this.bitrate,
    this.size,
    this.supportsDirectPlay = false,
    this.supportsDirectStream = false,
    this.supportsTranscoding = false,
    this.directStreamUrl,
    this.etag,
    this.transcodingUrl,
    this.transcodingSubProtocol,
    this.transcodingContainer,
    this.addApiKeyToDirectStreamUrl = false,
    this.requiresOpening = false,
    this.openToken,
    this.requiresClosing = false,
    this.liveStreamId,
    this.defaultAudioStreamIndex,
    this.defaultSubtitleStreamIndex,
    this.mediaStreams = const [],
  });

  final String id;
  final String? container;
  final String? path;
  final MediaProtocol? protocol;
  final String? name;
  final int? runTimeTicks;
  final int? bitrate;
  final int? size;

  final bool supportsDirectPlay;
  final bool supportsDirectStream;
  final bool supportsTranscoding;

  /// Server-provided direct-stream URL (may be relative or absolute).
  final String? directStreamUrl;

  /// Entity tag of the original file. The reference player appends it as
  /// `Tag=<ETag>` to the self-built Static=true URL (protocol §5.1).
  final String? etag;

  /// Server-provided transcoding URL (relative path, params already baked in).
  final String? transcodingUrl;

  /// `"hls"` or `"http"` when transcoding.
  final String? transcodingSubProtocol;
  final String? transcodingContainer;

  /// If true, the token must be appended to [directStreamUrl].
  final bool addApiKeyToDirectStreamUrl;

  final bool requiresOpening;
  final String? openToken;
  final bool requiresClosing;
  final String? liveStreamId;

  final int? defaultAudioStreamIndex;
  final int? defaultSubtitleStreamIndex;

  final List<MediaStream> mediaStreams;

  /// Preferred play method given the server's `Supports*` flags.
  PlayMethod get preferredPlayMethod {
    if (supportsDirectPlay) return PlayMethod.directPlay;
    if (supportsDirectStream) return PlayMethod.directStream;
    return PlayMethod.transcode;
  }

  bool get isHls => (transcodingSubProtocol ?? '').toLowerCase() == 'hls';

  /// True for a `.strm` item: the file on the server only points at another
  /// media URL. The server may expose that URL as [directStreamUrl], which is
  /// the "直链" the user can switch to.
  bool get isStrm {
    if ((container ?? '').toLowerCase() == 'strm') return true;
    return (path ?? '').toLowerCase().endsWith('.strm');
  }

  List<MediaStream> get audioStreams =>
      mediaStreams.where((s) => s.type == MediaStreamType.audio).toList();

  List<MediaStream> get subtitleStreams =>
      mediaStreams.where((s) => s.type == MediaStreamType.subtitle).toList();

  factory MediaSourceInfo.fromJson(Map<String, dynamic> json) {
    final streams = (json['MediaStreams'] as List<dynamic>? ?? [])
        .map((e) => MediaStream.fromJson(e as Map<String, dynamic>))
        .toList();
    return MediaSourceInfo(
      id: json['Id'] as String,
      container: json['Container'] as String?,
      path: json['Path'] as String?,
      protocol: MediaProtocol.fromWire(json['Protocol'] as String?),
      name: json['Name'] as String?,
      runTimeTicks: (json['RunTimeTicks'] as num?)?.toInt(),
      bitrate: (json['Bitrate'] as num?)?.toInt(),
      size: (json['Size'] as num?)?.toInt(),
      supportsDirectPlay: json['SupportsDirectPlay'] as bool? ?? false,
      supportsDirectStream: json['SupportsDirectStream'] as bool? ?? false,
      supportsTranscoding: json['SupportsTranscoding'] as bool? ?? false,
      directStreamUrl: json['DirectStreamUrl'] as String?,
      etag: json['ETag'] as String?,
      transcodingUrl: json['TranscodingUrl'] as String?,
      transcodingSubProtocol: json['TranscodingSubProtocol'] as String?,
      transcodingContainer: json['TranscodingContainer'] as String?,
      addApiKeyToDirectStreamUrl:
          json['AddApiKeyToDirectStreamUrl'] as bool? ?? false,
      requiresOpening: json['RequiresOpening'] as bool? ?? false,
      openToken: json['OpenToken'] as String?,
      requiresClosing: json['RequiresClosing'] as bool? ?? false,
      liveStreamId: json['LiveStreamId'] as String?,
      defaultAudioStreamIndex:
          (json['DefaultAudioStreamIndex'] as num?)?.toInt(),
      defaultSubtitleStreamIndex:
          (json['DefaultSubtitleStreamIndex'] as num?)?.toInt(),
      mediaStreams: streams,
    );
  }

  Map<String, dynamic> toJson() => {
        'Id': id,
        if (container != null) 'Container': container,
        if (path != null) 'Path': path,
        if (protocol != null) 'Protocol': protocol!.wire,
        if (name != null) 'Name': name,
        if (runTimeTicks != null) 'RunTimeTicks': runTimeTicks,
        if (bitrate != null) 'Bitrate': bitrate,
        if (size != null) 'Size': size,
        'SupportsDirectPlay': supportsDirectPlay,
        'SupportsDirectStream': supportsDirectStream,
        'SupportsTranscoding': supportsTranscoding,
        if (directStreamUrl != null) 'DirectStreamUrl': directStreamUrl,
        if (etag != null) 'ETag': etag,
        if (transcodingUrl != null) 'TranscodingUrl': transcodingUrl,
        if (transcodingSubProtocol != null)
          'TranscodingSubProtocol': transcodingSubProtocol,
        if (transcodingContainer != null)
          'TranscodingContainer': transcodingContainer,
        'AddApiKeyToDirectStreamUrl': addApiKeyToDirectStreamUrl,
        'RequiresOpening': requiresOpening,
        if (openToken != null) 'OpenToken': openToken,
        'RequiresClosing': requiresClosing,
        if (liveStreamId != null) 'LiveStreamId': liveStreamId,
        if (defaultAudioStreamIndex != null)
          'DefaultAudioStreamIndex': defaultAudioStreamIndex,
        if (defaultSubtitleStreamIndex != null)
          'DefaultSubtitleStreamIndex': defaultSubtitleStreamIndex,
        'MediaStreams': mediaStreams.map((e) => e.toJson()).toList(),
      };
}
