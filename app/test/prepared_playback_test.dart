import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/emby/models/base_item.dart';
import 'package:sealplayer/emby/models/enums.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/emby/models/media_stream.dart';
import 'package:sealplayer/player/prepared_playback.dart';

void main() {
  test('version and language preferences select source and dual subtitles', () {
    final sourceA = MediaSourceInfo(id: '1080', name: '1080p SDR');
    final sourceB = MediaSourceInfo(
      id: '4k',
      name: '4K HDR',
      defaultAudioStreamIndex: 1,
      mediaStreams: [
        MediaStream(index: 1, type: MediaStreamType.audio, language: 'eng'),
        MediaStream(index: 2, type: MediaStreamType.audio, language: 'jpn'),
        MediaStream(index: 3, type: MediaStreamType.subtitle, language: 'zh'),
        MediaStream(index: 4, type: MediaStreamType.subtitle, language: 'en'),
      ],
    );
    final prepared = PreparedPlayback(
      item: BaseItem(id: 'item', name: 'Movie'),
      mediaSources: [sourceA, sourceB],
    );

    final selection = prepared.defaultSelection(
      const PlayerPreferences(
        preferredVersions: 'HDR, 4K',
        preferredAudioLanguage: 'jpn',
        preferredSubtitleLanguage: 'zh',
        secondarySubtitles: true,
        preferredSecondarySubtitleLanguage: 'en',
      ),
    );

    expect(selection.mediaSourceId, '4k');
    expect(selection.audioStreamIndex, 2);
    expect(selection.subtitleStreamIndex, 3);
    expect(selection.secondarySubtitleStreamIndex, 4);
  });

  test('an empty track language never matches a requested language', () {
    final prepared = PreparedPlayback(
      item: BaseItem(id: 'item', name: 'Movie'),
      mediaSources: [
        MediaSourceInfo(
          id: 's',
          defaultAudioStreamIndex: 1,
          mediaStreams: [
            MediaStream(index: 0, type: MediaStreamType.audio, language: ''),
            MediaStream(
              index: 1,
              type: MediaStreamType.audio,
              language: 'jpn',
              isDefault: true,
            ),
          ],
        ),
      ],
    );

    final selection = prepared.defaultSelection(
      const PlayerPreferences(preferredAudioLanguage: 'zh'),
    );
    // Falls back to the default track instead of the empty-language one.
    expect(selection.audioStreamIndex, 1);
  });

  test('requested language matches region variants in both directions', () {
    PreparedPlayback prepared(String trackLanguage) => PreparedPlayback(
          item: BaseItem(id: 'item', name: 'Movie'),
          mediaSources: [
            MediaSourceInfo(
              id: 's',
              defaultAudioStreamIndex: 0,
              mediaStreams: [
                MediaStream(
                    index: 0, type: MediaStreamType.audio, language: 'eng'),
                MediaStream(
                    index: 1,
                    type: MediaStreamType.audio,
                    language: trackLanguage),
              ],
            ),
          ],
        );

    expect(
      prepared('zh-CN')
          .defaultSelection(
            const PlayerPreferences(preferredAudioLanguage: 'zh'),
          )
          .audioStreamIndex,
      1,
    );
    expect(
      prepared('zh')
          .defaultSelection(
            const PlayerPreferences(preferredAudioLanguage: 'zh-CN'),
          )
          .audioStreamIndex,
      1,
    );
  });
}
