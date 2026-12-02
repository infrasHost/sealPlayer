import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/player/playback_logic.dart';

void main() {
  group('safe user mpv options', () {
    test('plain display, audio and subtitle tuning is accepted', () {
      final parsed = parseMpvConf('''
deband=yes
deband-grain=24
scale=ewa_lanczossharp
interpolation=no
deinterlace=auto
brightness=-4
audio-channels=5.1
audio-pitch-correction=no
sub-font="Noto Sans"
sub-font-size=40.5
sub-color=#80FFFFFF
sub-ass-style-overrides=FontName=Noto Sans,PrimaryColour=#00FFFFFF
''');
      expect(parsed.ignored, isEmpty);
      expect(parsed.options, {
        'deband': 'yes',
        'deband-grain': '24',
        'scale': 'ewa_lanczossharp',
        'interpolation': 'no',
        'deinterlace': 'auto',
        'brightness': '-4',
        'audio-channels': '5.1',
        'audio-pitch-correction': 'no',
        'sub-font': 'Noto Sans',
        'sub-font-size': '40.5',
        'sub-color': '#80FFFFFF',
        'sub-ass-style-overrides': 'FontName=Noto Sans,PrimaryColour=#00FFFFFF',
      });
    });

    test('bare names, no- prefixes, --, comments and quotes keep their mpv.conf meaning', () {
      final parsed = parseMpvConf('''
# a comment
no-deband
--scale = ewa_lanczossharp
fullscreen
sub-font="Noto Sans"
''');
      expect(parsed.ignored, isEmpty);
      expect(parsed.options, {
        'deband': 'no',
        'scale': 'ewa_lanczossharp',
        'fullscreen': 'yes',
        'sub-font': 'Noto Sans',
      });
    });

    test('the last duplicate wins', () {
      expect(parseMpvConf('deband=yes\ndeband=no').options, {'deband': 'no'});
    });

    test('an alias of a safe option is fine', () {
      expect(parseMpvConf('fs=yes').options, {'fs': 'yes'});
    });
  });

  group('protected options are ignored', () {
    test('network, TLS and buffering', () {
      final names = [
        'user-agent', 'network-timeout', 'http-proxy', 'http-header-fields', 'tls-verify', //
        'tls-ca-file', 'force-seekable', 'cache', 'cache-secs', 'demuxer-max-bytes',
        'demuxer-lavf-o', 'stream-lavf-o',
      ];
      final parsed = parseMpvConf([for (final n in names) '$n=1'].join('\n'));
      expect(parsed.options, isEmpty);
      expect(parsed.ignored, names);
    });

    test('scripts, input configuration and config files', () {
      final names = [
        'include', 'config', 'config-dir', 'script', 'scripts', 'script-opts', 'script-dir', //
        'load-scripts', 'input-conf', 'input-ipc-server', 'osc', 'input-default-bindings',
      ];
      final parsed = parseMpvConf([for (final n in names) '$n=1'].join('\n'));
      expect(parsed.options, isEmpty);
      expect(parsed.ignored, names);
    });

    test('external readers and their aliases', () {
      final names = [
        'sub-auto', 'sub-file', 'sub', 'sub-file-paths', 'sub-paths', 'audio-file', 'audiofile', //
        'audio-file-auto', 'external-file', 'ytdl', 'ytdl-format',
      ];
      final parsed = parseMpvConf([for (final n in names) '$n=x'].join('\n'));
      expect(parsed.options, isEmpty);
      expect(parsed.ignored, names);
    });

    test('low-level raw options and filter lists', () {
      final parsed = parseMpvConf('''
vf=scale=1280:-1
af=lavfi=[volume=0.5]
lavfi-complex=[vid1]scale=iw/2:-1[vo]
glsl-shaders=a.glsl
icc-profile=a.icc
''');
      expect(parsed.options, isEmpty);
      expect(parsed.ignored, ['vf', 'af', 'lavfi-complex', 'glsl-shaders', 'icc-profile']);
    });

    test('tracks, transport and app-owned settings', () {
      final names = ['wid', 'vo', 'gpu-api', 'keep-open', 'aid', 'sid', 'volume', 'mute', 'speed'];
      final parsed = parseMpvConf([for (final n in names) '$n=1'].join('\n'));
      expect(parsed.options, isEmpty);
      expect(parsed.ignored, names);
    });
  });

  group('bypasses', () {
    test('+= and -= appends are rejected, even on a safe name', () {
      final parsed = parseMpvConf('deband+=yes\nscale-=x');
      expect(parsed.options, isEmpty);
      expect(parsed.ignored, ['deband+', 'scale-']);
    });

    test('values that rely on expansion or file indirection are rejected', () {
      final parsed = parseMpvConf(r'''
sub-font=~/.fonts/Noto.ttf
scale=@scaler.txt
deband-threshold=${limit}
sub-font=C:\Windows\Fonts\arial.ttf
''');
      expect(parsed.options, isEmpty);
      expect(parsed.ignored, ['sub-font', 'scale', 'deband-threshold', 'sub-font']);
    });

    test('unknown options are rejected', () {
      expect(parseMpvConf('mystery=1\ndeband=yes').options, {'deband': 'yes'});
      expect(parseMpvConf('mystery=1').ignored, ['mystery']);
    });

    test('profile sections are rejected', () {
      final parsed = parseMpvConf('[profile]\ndeband=yes');
      expect(parsed.options, {'deband': 'yes'});
      expect(parsed.ignored, ['[profile]']);
    });
  });

  group('value checks', () {
    test('wrongly typed values for known names are rejected', () {
      final parsed = parseMpvConf('''
deband=maybe
brightness=lots
sub-color=red
scale=ewa lanczos
video-rotate=450
audio-channels=stereo
''');
      expect(parsed.options, {'audio-channels': 'stereo'});
      expect(parsed.ignored, ['deband', 'brightness', 'sub-color', 'scale', 'video-rotate']);
    });

    test('empty values are rejected', () {
      expect(parseMpvConf('sub-font=').ignored, ['sub-font']);
    });
  });

  test('the app\'s own options still apply and win over a rejected user entry', () {
    // The same merge PlaybackSession does: app options first, then the parsed user options.
    const appOptions = {'audio-device': 'auto', 'sub-font': 'sans-serif'};
    final merged = {...appOptions, ...parseMpvConf('audio-device=wasapi\nsub-font=Serif').options};
    expect(merged, {'audio-device': 'auto', 'sub-font': 'Serif'});
  });
}
