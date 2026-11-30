import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';

void main() {
  group('MediaStream video metadata', () {
    test('round-trips the DV and colour metadata the renderer reads', () {
      // Mirrors a real Emby PlaybackInfo video stream (Profile 8.1 DV).
      const wire = <String, dynamic>{
        'Index': 0,
        'Type': 'Video',
        'Codec': 'hevc',
        'Profile': 'Main 10',
        'Level': 150,
        'Width': 3840,
        'Height': 1606,
        'BitDepth': 10,
        'PixelFormat': 'yuv420p10le',
        'ColorPrimaries': 'bt2020',
        'ColorSpace': 'bt2020nc',
        'ColorTransfer': 'smpte2084',
        'VideoRange': 'DolbyVision',
        'ExtendedVideoType': 'DolbyVision',
        'ExtendedVideoSubType': 'DoviProfile81',
        'ExtendedVideoSubTypeDescription': 'Profile 8.1 (HDR10 compatible)',
        'DvProfile': 'dvh1.08.1',
        'DvVersion': '1.0',
        'CodecTag': 'hvc1',
        'DisplayTitle': '4K Dolby Vision HEVC',
      };

      final stream = MediaStream.fromJson(wire);
      final encoded = stream.toJson();

      expect(stream.type, MediaStreamType.video);
      expect(stream.videoRange, 'DolbyVision');
      expect(stream.extendedVideoSubType, 'DoviProfile81');
      expect(
        stream.extendedVideoSubTypeDescription,
        'Profile 8.1 (HDR10 compatible)',
      );
      expect(stream.dvProfile, 'dvh1.08.1');
      expect(stream.level, 150);
      expect(stream.bitDepth, 10);
      expect(stream.pixelFormat, 'yuv420p10le');
      expect(stream.colorTransfer, 'smpte2084');
      expect(stream.codecTag, 'hvc1');

      // StartupPayload re-serialises every source through toJson(): a field
      // missing here would never reach detectDisplayKind()/isPureDolbyVision.
      for (final key in const [
        'VideoRange',
        'ExtendedVideoType',
        'ExtendedVideoSubType',
        'ExtendedVideoSubTypeDescription',
        'DvProfile',
        'DvVersion',
        'Level',
        'BitDepth',
        'PixelFormat',
        'ColorPrimaries',
        'ColorSpace',
        'ColorTransfer',
        'CodecTag',
      ]) {
        expect(encoded.containsKey(key), isTrue, reason: 'missing $key');
      }
      expect(MediaStream.fromJson(encoded).extendedVideoSubTypeDescription,
          stream.extendedVideoSubTypeDescription);
    });

    test('accepts Level and BitDepth as numbers or strings', () {
      final stream = MediaStream.fromJson(const {
        'Index': 0,
        'Type': 'Video',
        'Level': '120',
        'BitDepth': '8',
      });
      expect(stream.level, 120);
      expect(stream.bitDepth, 8);
      expect(stream.toJson()['Level'], 120);
      expect(stream.toJson()['BitDepth'], 8);
    });

    test('omits absent optional fields', () {
      final encoded = MediaStream.fromJson(const {
        'Index': 1,
        'Type': 'Audio',
        'Codec': 'eac3',
      }).toJson();
      expect(encoded.containsKey('DvProfile'), isFalse);
      expect(encoded.containsKey('ExtendedVideoSubType'), isFalse);
      expect(encoded.containsKey('PixelFormat'), isFalse);
      expect(encoded['Codec'], 'eac3');
    });
  });
}
