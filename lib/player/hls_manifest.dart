// Rewrites the resource references of one HLS playlist to caller-owned handles.
//
// Nothing is fetched here. The callback returns the handle for a resolved target;
// playlist targets are marked `true` so the caller can run [rewriteHls] on them again.

/// Thrown when [rewriteHls] meets something it cannot rewrite faithfully.
///
/// Messages are fixed and never contain a URI from the input.
class HlsFormatException implements Exception {
  const HlsFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

const _notHls = 'not an HLS playlist';
const _unknownTag = 'unsupported HLS tag';
const _malformedTag = 'malformed HLS tag';
const _missingAttribute = 'missing HLS attribute';
const _missingUri = 'missing URI attribute';
const _badUri = 'malformed URI';
const _badScheme = 'unsupported URI scheme';
const _badUserInfo = 'unsupported URI userinfo';
const _badFragment = 'unsupported URI fragment';
const _badHost = 'missing URI host';
const _badKeyMethod = 'unsupported key method';
const _badKeyFormat = 'unsupported key format';

final _attributeName = RegExp(r'^[A-Z0-9-]+$');
final _lineBreak = RegExp(r'\r\n|\n|\r');

/// Tags that carry no attribute value.
const _plainTags = {
  '#EXT-X-DISCONTINUITY',
  '#EXT-X-ENDLIST',
  '#EXT-X-INDEPENDENT-SEGMENTS',
  '#EXT-X-I-FRAMES-ONLY',
};

/// Tags whose value is not rewritten here but which must not be empty.
const _valueTags = {
  '#EXT-X-VERSION',
  '#EXT-X-TARGETDURATION',
  '#EXT-X-MEDIA-SEQUENCE',
  '#EXT-X-DISCONTINUITY-SEQUENCE',
  '#EXT-X-PLAYLIST-TYPE',
  '#EXT-X-BYTERANGE',
  '#EXTINF',
  '#EXT-X-PROGRAM-DATE-TIME',
  '#EXT-X-START',
  '#EXT-X-BITRATE',
  '#EXT-X-SERVER-CONTROL',
  '#EXT-X-PART-INF',
  '#EXT-X-SKIP',
};

/// Tags whose attributes can contain a URI.
const _uriTags = {
  '#EXT-X-KEY',
  '#EXT-X-SESSION-KEY',
  '#EXT-X-MAP',
  '#EXT-X-MEDIA',
  '#EXT-X-I-FRAME-STREAM-INF',
  '#EXT-X-SESSION-DATA',
  '#EXT-X-RENDITION-REPORT',
  '#EXT-X-PART',
  '#EXT-X-PRELOAD-HINT',
  '#EXT-X-DATERANGE',
};

/// Rewrites every resource URI in an HLS playlist.
///
/// [base] is the URI the playlist was fetched from; relative and query-only
/// references are resolved against it. Each resolved URI is passed to [handle]
/// and its result replaces the reference. `playlist` is `true` for targets that
/// are playlists and `false` for segments, keys and other resources.
///
/// Only `#EXTM3U` playlists over HTTP(S) without userinfo or fragment are
/// accepted. Unknown tags, variables and unsupported key methods are rejected
/// rather than played incorrectly.
String rewriteHls(
  String text,
  Uri base,
  String Function(Uri target, bool playlist) handle,
) {
  _validateUri(base);
  if (base.host.isEmpty) throw const HlsFormatException(_badHost);

  final body = text.startsWith('﻿') ? text.substring(1) : text;
  final newline = body.contains('\r\n') ? '\r\n' : '\n';
  final lines = body.split(_lineBreak);
  if (lines.isEmpty || lines.first.trim() != '#EXTM3U') {
    throw const HlsFormatException(_notHls);
  }

  var master = false;
  for (final line in lines.skip(1)) {
    final tag = line.trim();
    if (tag == '#EXT-X-STREAM-INF' ||
        tag.startsWith('#EXT-X-STREAM-INF:') ||
        tag == '#EXT-X-I-FRAME-STREAM-INF' ||
        tag.startsWith('#EXT-X-I-FRAME-STREAM-INF:')) {
      master = true;
      break;
    }
  }

  final out = <String>['#EXTM3U'];
  var pendingVariant = false;
  for (var index = 1; index < lines.length; index++) {
    final raw = lines[index];
    final line = raw.trim();
    if (line.isEmpty) {
      out.add(raw);
      continue;
    }
    if (!line.startsWith('#')) {
      final target = _resolve(line, base);
      if (master) {
        if (!pendingVariant) throw const HlsFormatException(_malformedTag);
        pendingVariant = false;
      }
      out.add(handle(target, master));
      continue;
    }
    if (!line.startsWith('#EXT')) {
      out.add(raw);
      continue;
    }
    if (line == '#EXTM3U') {
      out.add(line);
      continue;
    }

    final colon = line.indexOf(':');
    final name = colon < 0 ? line : line.substring(0, colon);
    if (name == '#EXT-X-DEFINE') throw const HlsFormatException(_unknownTag);
    if (name == '#EXT-X-STREAM-INF') {
      if (pendingVariant) throw const HlsFormatException(_malformedTag);
      _requireValue(line, colon);
      pendingVariant = true;
      out.add(line);
      continue;
    }
    if (_plainTags.contains(name)) {
      out.add(line);
      continue;
    }
    if (_valueTags.contains(name)) {
      _requireValue(line, colon);
      out.add(line);
      continue;
    }

    if (!_uriTags.contains(name)) throw const HlsFormatException(_unknownTag);
    final attributes = colon < 0
        ? null
        : _parseAttributes(line.substring(colon + 1));
    if (attributes == null) throw const HlsFormatException(_malformedTag);
    switch (name) {
      case '#EXT-X-KEY':
      case '#EXT-X-SESSION-KEY':
        out.add(_rewriteKey(line, attributes, base, handle));
        break;
      case '#EXT-X-MAP':
        _requireAttribute(attributes, 'URI', _missingUri);
        out.add(
          _rewriteUris(line, attributes, base, handle, const {'URI': false}),
        );
        break;
      case '#EXT-X-MEDIA':
        out.add(_rewriteMedia(line, attributes, base, handle));
        break;
      case '#EXT-X-I-FRAME-STREAM-INF':
        _requireAttribute(attributes, 'URI', _missingUri);
        out.add(
          _rewriteUris(line, attributes, base, handle, const {'URI': true}),
        );
        break;
      case '#EXT-X-SESSION-DATA':
        _requireAttribute(attributes, 'DATA-ID', _missingAttribute);
        final hasUri = _attribute(attributes, 'URI') != null;
        final hasValue = _attribute(attributes, 'VALUE') != null;
        if (hasUri == hasValue) throw const HlsFormatException(_malformedTag);
        out.add(
          hasUri
              ? _rewriteUris(line, attributes, base, handle, const {
                  'URI': false,
                })
              : line,
        );
        break;
      case '#EXT-X-RENDITION-REPORT':
        _requireAttribute(attributes, 'URI', _missingUri);
        out.add(
          _rewriteUris(line, attributes, base, handle, const {'URI': true}),
        );
        break;
      case '#EXT-X-PART':
        _requireAttribute(attributes, 'URI', _missingUri);
        out.add(
          _rewriteUris(line, attributes, base, handle, const {'URI': false}),
        );
        break;
      case '#EXT-X-PRELOAD-HINT':
        _requireAttribute(attributes, 'URI', _missingUri);
        final type = _attribute(attributes, 'TYPE');
        if (type == null || (type.value != 'PART' && type.value != 'MAP')) {
          throw const HlsFormatException(_malformedTag);
        }
        out.add(
          _rewriteUris(line, attributes, base, handle, const {'URI': false}),
        );
        break;
      case '#EXT-X-DATERANGE':
        // Asset lists are themselves external loading programs, not media bytes.
        if (_attribute(attributes, 'X-ASSET-URI') != null ||
            _attribute(attributes, 'X-ASSET-LIST') != null) {
          throw const HlsFormatException(_unknownTag);
        }
        _requireAttribute(attributes, 'ID', _missingAttribute);
        _requireAttribute(attributes, 'START-DATE', _missingAttribute);
        out.add(line);
        break;
      default:
        throw const HlsFormatException(_unknownTag);
    }
  }
  if (pendingVariant) throw const HlsFormatException(_malformedTag);
  return out.join(newline);
}

void _requireValue(String line, int colon) {
  if (colon < 0 || colon == line.length - 1) {
    throw const HlsFormatException(_malformedTag);
  }
}

String _rewriteKey(
  String line,
  List<_Attribute> attributes,
  Uri base,
  String Function(Uri, bool) handle,
) {
  final method = _attribute(attributes, 'METHOD');
  if (method == null || method.value.isEmpty) {
    throw const HlsFormatException(_malformedTag);
  }
  final uri = _attribute(attributes, 'URI');
  if (method.value == 'NONE') {
    if (uri != null) throw const HlsFormatException(_malformedTag);
    return line;
  }
  if (method.value != 'AES-128') throw const HlsFormatException(_badKeyMethod);
  _requireAttribute(attributes, 'URI', _missingUri);
  final format = _attribute(attributes, 'KEYFORMAT');
  if (format != null && format.value.toLowerCase() != 'identity') {
    throw const HlsFormatException(_badKeyFormat);
  }
  return _rewriteUris(line, attributes, base, handle, const {'URI': false});
}

String _rewriteMedia(
  String line,
  List<_Attribute> attributes,
  Uri base,
  String Function(Uri, bool) handle,
) {
  final type = _attribute(attributes, 'TYPE')?.value ?? 'AUDIO';
  if (type != 'AUDIO' &&
      type != 'VIDEO' &&
      type != 'SUBTITLES' &&
      type != 'CLOSED-CAPTIONS') {
    throw const HlsFormatException(_malformedTag);
  }
  if (type == 'CLOSED-CAPTIONS') {
    if (_attribute(attributes, 'URI') != null) {
      throw const HlsFormatException(_malformedTag);
    }
    return line;
  }
  if ((type == 'AUDIO' || type == 'VIDEO') &&
      _attribute(attributes, 'URI') == null) {
    return line; // In-band rendition.
  }
  _requireAttribute(attributes, 'URI', _missingUri);
  return _rewriteUris(line, attributes, base, handle, const {'URI': true});
}

String _rewriteUris(
  String line,
  List<_Attribute> attributes,
  Uri base,
  String Function(Uri, bool) handle,
  Map<String, bool> targets,
) {
  final colon = line.indexOf(':');
  final suffix = line.substring(colon + 1);
  final out = StringBuffer(line.substring(0, colon + 1));
  var position = 0;
  for (final attribute in attributes) {
    out.write(suffix.substring(position, attribute.start));
    final playlist = targets[attribute.name];
    if (playlist == null) {
      out.write(suffix.substring(attribute.start, attribute.end));
    } else {
      if (attribute.value.isEmpty) throw const HlsFormatException(_missingUri);
      out.write(
        '${attribute.name}="${handle(_resolve(attribute.value, base), playlist)}"',
      );
    }
    position = attribute.end;
  }
  out.write(suffix.substring(position));
  return out.toString();
}

_Attribute? _attribute(List<_Attribute> attributes, String name) {
  for (final attribute in attributes) {
    if (attribute.name == name) return attribute;
  }
  return null;
}

_Attribute _requireAttribute(
  List<_Attribute> attributes,
  String name,
  String message,
) {
  final attribute = _attribute(attributes, name);
  if (attribute == null || attribute.value.isEmpty) {
    throw HlsFormatException(message);
  }
  return attribute;
}

Uri _resolve(String reference, Uri base) {
  final Uri target;
  try {
    target = base.resolve(reference);
  } on FormatException {
    throw const HlsFormatException(_badUri);
  }
  _validateUri(target);
  if (target.host.isEmpty) throw const HlsFormatException(_badHost);
  return target;
}

void _validateUri(Uri uri) {
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw const HlsFormatException(_badScheme);
  }
  if (uri.userInfo.isNotEmpty) throw const HlsFormatException(_badUserInfo);
  if (uri.hasFragment) throw const HlsFormatException(_badFragment);
}

/// One `NAME=value` pair, with [start] and [end] spanning the raw source.
class _Attribute {
  const _Attribute(this.name, this.value, this.start, this.end);

  final String name;
  final String value;
  final int start;
  final int end;
}

List<_Attribute> _parseAttributes(String suffix) {
  final attributes = <_Attribute>[];
  final seen = <String>{};
  var position = 0;
  while (position < suffix.length) {
    final start = position;
    final equals = suffix.indexOf('=', position);
    if (equals < 0) throw const HlsFormatException(_malformedTag);
    final name = suffix.substring(position, equals);
    if (!_attributeName.hasMatch(name) || !seen.add(name)) {
      throw const HlsFormatException(_malformedTag);
    }
    position = equals + 1;

    final String value;
    if (position < suffix.length && suffix[position] == '"') {
      final close = suffix.indexOf('"', position + 1);
      if (close < 0) throw const HlsFormatException(_malformedTag);
      value = suffix.substring(position + 1, close);
      position = close + 1;
    } else {
      final comma = suffix.indexOf(',', position);
      final end = comma < 0 ? suffix.length : comma;
      value = suffix.substring(position, end);
      position = end;
    }
    attributes.add(_Attribute(name, value, start, position));

    if (position < suffix.length) {
      if (suffix[position] != ',') {
        throw const HlsFormatException(_malformedTag);
      }
      position++;
      if (position == suffix.length) {
        throw const HlsFormatException(_malformedTag);
      }
    }
  }
  if (attributes.isEmpty) throw const HlsFormatException(_malformedTag);
  return attributes;
}
