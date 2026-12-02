"""Offline Windows VM: authenticated HTTP media and external subtitle (not HTTPS/HLS)."""
import argparse
import base64
import ctypes as c
import hashlib
import http.client
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import io
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile
import threading
import time
from urllib.parse import urlsplit
import wave


def wait(check, label):
    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        if check():
            return
        time.sleep(.05)
    raise RuntimeError('Timeout: ' + label)


def native(dll, proxy, target, has_video):
    lib = c.CDLL(str(dll))
    def bind(name, result, *args):
        func = getattr(lib, 'mpv_' + name)
        func.restype, func.argtypes = result, args
        return func
    ptr, text = c.c_void_p, c.c_char_p
    ctx = bind('create', ptr)()
    if not ctx:
        raise RuntimeError('mpv_create failed')
    destroy = bind('terminate_destroy', None, ptr)
    opt = bind('set_option_string', c.c_int, ptr, text, text)
    prop = bind('set_property_string', c.c_int, ptr, text, text)
    get = bind('get_property_string', ptr, ptr, text)
    free = bind('free', None, ptr)
    cmd = bind('command', c.c_int, ptr, c.POINTER(text))
    def check(code, label):
        if code < 0:
            raise RuntimeError(f'{label}: mpv error {code}')
    def read(name):
        value = get(ctx, name.encode())
        if not value:
            return ''
        try:
            return c.string_at(value).decode('utf8', 'replace')
        finally:
            free(value)
    def command(*args):
        check(cmd(ctx, (text * (len(args) + 1))(*(a.encode() for a in args), None)), args[0])
    try:
        for k, v in {'config':'no', 'load-scripts':'no', 'ytdl':'no', 'ao':'null', 'vo':'null', 'pause':'yes', 'sub-auto':'no'}.items():
            check(opt(ctx, k.encode(), v.encode()), k)
        check(bind('initialize', c.c_int, ptr)(ctx), 'initialize')
        check(prop(ctx, b'http-proxy', proxy.encode()), 'http-proxy')
        command('loadfile', target + '/media.wav')
        wait(lambda: read('current-tracks/audio/type') == 'audio', 'native audio track')
        if has_video:
            command('loadfile', target + '/seek.mp4')
            wait(lambda: read('current-tracks/video/type') == 'video', 'native video track')
        command('sub-add', target + '/sub.srt', 'select')
        wait(lambda: read('current-tracks/sub/external') == 'yes', 'external subtitle')
    finally:
        destroy(ctx)


def run(core, dll, video=None):
    data = io.BytesIO()
    with wave.open(data, 'wb') as wav:
        wav.setparams((1, 2, 8000, 0, 'NONE', 'not compressed'))
        wav.writeframes(bytes(2 * 8000 * 60))
    media = {'/media.wav': data.getvalue(), '/sub.srt': b'1\n00:00:00,000 --> 00:00:01,000\nOK\n'}
    if video is not None:
        media['/seek.mp4'] = video.read_bytes()
    hits = {'origin': [], 'upstream': []}
    class Fixture(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass
        def do_CONNECT(self):
            if self.server.role != 'upstream' or self.path != endpoint:
                self.send_error(403)
                return
            self.send_response(200)
            self.end_headers()
            self.close_connection = False  # Serve fixtures inside the tunnel; never forward.
        def do_GET(self):
            path = urlsplit(self.path).path
            hits[self.server.role].append(path)
            body = media.get(path, b'')
            self.send_response(200 if body else 404)
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                pass
    with ThreadingHTTPServer(('127.0.0.1', 0), Fixture) as origin, ThreadingHTTPServer(('127.0.0.1', 0), Fixture) as upstream, tempfile.TemporaryDirectory() as home:
        endpoint = f'127.0.0.1:{origin.server_port}'
        for role, srv in [('origin', origin), ('upstream', upstream)]:
            srv.role = role
            threading.Thread(target=srv.serve_forever, daemon=True).start()
        try:
            with socket.socket() as reservation:
                reservation.bind(('127.0.0.1', 0))
                port = reservation.getsockname()[1]
            pw = secrets.token_hex(16)
            cfg = {'port':port, 'allow-lan':False, 'bind-address':'127.0.0.1', 'authentication':['probe:'+pw],
                   'skip-auth-prefixes':[], 'geo-auto-update':False, 'log-level':'silent', 'mode':'rule',
                   'proxies':[{'name':'fixture','type':'http','server':'127.0.0.1','port':upstream.server_port}], 'rules':['MATCH,fixture']}
            target = 'http://' + endpoint
            def request(auth):
                client = http.client.HTTPConnection('127.0.0.1', port, timeout=2)
                headers = {'Proxy-Authorization':'Basic '+base64.b64encode(('probe:'+pw).encode()).decode()} if auth else {}
                try:
                    client.request('GET', target+'/sub.srt', headers=headers)
                    return client.getresponse().status
                finally:
                    client.close()
            env = {k:v for k,v in os.environ.items() if not k.upper().startswith(('CLASH_', 'MIHOMO_')) and k.upper() not in {'HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY'}}
            with subprocess.Popen([core, '-d', home, '-f', '-'], cwd=home, env=env, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) as child:
                try:
                    child.stdin.write(json.dumps(cfg).encode())
                    child.stdin.close()
                    def ready():
                        if child.poll() is not None:
                            raise RuntimeError(f'Core exited: {child.returncode}')
                        try:
                            status = request(False)
                        except (ConnectionRefusedError, ConnectionResetError, TimeoutError):
                            return False
                        if status != 407:
                            raise RuntimeError(f'Expected 407; got {status}')
                        return True
                    wait(ready, 'core listener')
                    print('Unauthenticated request: 407', flush=True)
                    if request(True) != 200 or hits != {'origin':[], 'upstream':['/sub.srt']}:
                        raise RuntimeError('Authenticated control did not reach only the fixture upstream')
                    hits['upstream'].clear()
                    print('Authenticated request: reached fake upstream only', flush=True)
                    native(dll, f'http://probe:{pw}@127.0.0.1:{port}', target, video is not None)
                    if hits['origin'] or not set(media) <= set(hits['upstream']):
                        raise RuntimeError('Expected all fixture paths at upstream, none at origin')
                    print('PASS: authenticated HTTP; native tracks and upstream-only fixture counts')
                finally:
                    if child.poll() is None:
                        child.kill()
        finally:
            upstream.shutdown()
            origin.shutdown()
            print({role: {p: seen.count(p) for p in media} for role, seen in hits.items()})


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('core', type=Path)
    parser.add_argument('libmpv', type=Path)
    parser.add_argument('--video', type=Path, help='Also test a synthetic MP4 over HTTP')
    args = parser.parse_args()
    guard = ("$ErrorActionPreference='Stop'; $m=(Get-CimInstance Win32_ComputerSystem).Model; "
             "if ($m -notmatch 'Virtual Machine|VMware|VirtualBox|KVM|QEMU') {exit 1}; "
             "if (@(Get-NetAdapter | Where-Object Status -eq 'Up').Count) {exit 2}")
    rc = subprocess.run(['powershell.exe', '-NoProfile', '-NonInteractive', '-Command', guard]).returncode
    if rc:
        raise SystemExit(f'Guest guard refused (exit {rc}). Use a disposable Windows x64 VM with all network adapters disconnected.')
    # FFmpeg can read the parent environment independently of mpv's http-proxy option.
    for key in ('HTTP_PROXY', 'HTTPS_PROXY', 'ALL_PROXY', 'NO_PROXY'):
        os.environ.pop(key, None)
    lock = json.loads(Path(__file__).with_name('mihomo-phase1.lock.json').read_bytes())
    for path, key in [(args.core, 'mihomo'), (args.libmpv, 'libmpv')]:
        with path.open('rb') as src:
            if hashlib.file_digest(src, 'sha256').hexdigest() != lock[key]['binarySha256']:
                raise ValueError(f'Wrong SHA-256: {path.name}')
    print('Guest guard and binary hashes: OK', flush=True)
    run(args.core.resolve(), args.libmpv.resolve(), args.video)
