"""Build synthetic phase-one media offline. No mihomo, libmpv, ports or system settings."""
import argparse
from pathlib import Path
import secrets
import shutil
import subprocess


def generate(ffmpeg, target):
    ffmpeg = shutil.which(str(ffmpeg))
    if not ffmpeg:
        raise SystemExit('Pass a local FFmpeg executable with libx264 and HLS support.')
    target = target.resolve()
    target.mkdir(parents=True, exist_ok=False)  # Never overwrite an existing fixture or key.

    def run(*args):
        subprocess.run([ffmpeg, '-nostdin', '-hide_banner', '-loglevel', 'error', '-xerror', *args],
                       cwd=target, check=True, timeout=60)

    # Two short GOPs give the guest a real seekable MP4 and two independently readable segments.
    run('-f', 'lavfi', '-i', 'testsrc2=size=96x64:rate=8', '-t', '4', '-an',
        '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-g', '16', '-sc_threshold', '0',
        '-movflags', '+faststart', 'seek.mp4')
    hls = ('-protocol_whitelist', 'file', '-i', 'seek.mp4', '-c', 'copy', '-f', 'hls',
           '-hls_time', '2', '-hls_list_size', '0', '-hls_playlist_type', 'vod')
    run(*hls, '-hls_segment_type', 'fmp4', '-hls_fmp4_init_filename', 'init.mp4',
        '-hls_segment_filename', 'part-%d.m4s', 'fragmented.m3u8')
    (target / 'fixture.key').write_bytes(secrets.token_bytes(16))  # Synthetic, local test key only.
    keyinfo = target / 'keyinfo.tmp'
    try:
        keyinfo.write_text('fixture.key\nfixture.key\n', encoding='ascii')
        run(*hls, '-hls_key_info_file', keyinfo.name, '-hls_segment_filename', 'enc-%d.ts', 'encrypted.m3u8')
    finally:
        keyinfo.unlink(missing_ok=True)
    (target / 'master.m3u8').write_text('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=100000\nfragmented.m3u8\n', encoding='ascii')
    (target / 'foreign.srt').write_text('1\n00:00:00,000 --> 00:00:02,000\nSynthetic subtitle\n', encoding='ascii')

    # Check the generated graph and decode every segment, not just an m3u8 header.
    for playlist, tag, segments in [('fragmented.m3u8', '#EXT-X-MAP:URI="init.mp4"', ['part-0.m4s', 'part-1.m4s']),
                                    ('encrypted.m3u8', 'URI="fixture.key"', ['enc-0.ts', 'enc-1.ts'])]:
        body = (target / playlist).read_text(encoding='utf-8')
        if tag not in body or [line for line in body.splitlines() if line and not line.startswith('#')] != segments:
            raise RuntimeError(f'Unexpected fixture graph: {playlist}')
    for resource in ('seek.mp4', 'master.m3u8', 'encrypted.m3u8'):
        # Frame checksums go to a pipe. Only the count is retained, never key contents.
        options = ['-allowed_extensions', 'ALL'] if resource.endswith('.m3u8') else []
        proc = subprocess.run([ffmpeg, '-nostdin', '-hide_banner', '-loglevel', 'error', '-xerror',
                               '-protocol_whitelist', 'file,crypto', *options, '-i', resource,
                               '-map', '0:v:0', '-f', 'framemd5', 'pipe:1'],
                              cwd=target, check=True, stdout=subprocess.PIPE, timeout=60)
        if sum(line.startswith(b'0,') for line in proc.stdout.splitlines()) != 32:
            raise RuntimeError(f'Expected 32 decoded frames: {resource}')
        print(f'{resource}: 32 frames (offline FFmpeg, not libmpv)')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('target', type=Path, help='New directory, e.g. build/phase1-fixtures')
    parser.add_argument('--ffmpeg', default='ffmpeg', help='Path to a trusted local FFmpeg executable')
    args = parser.parse_args()
    generate(args.ffmpeg, args.target)
