"""Private, offline Windows guest fixture. Only fixed loopback destinations, never a general proxy."""
import base64
from collections import Counter
from contextlib import ExitStack
import ctypes as c
import hashlib
import http.client
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import secrets
import select
import socket
import ssl
import struct
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
PS = str(Path(os.environ['SystemRoot']) / 'System32/WindowsPowerShell/v1.0/powershell.exe')
LOOP = '127.0.0.1'
RATE = 48000 * 2 * 2
DATA = RATE * 600
HEADER = struct.pack('<4sI4s4sIHHIIHH4sI', b'RIFF', DATA+36, b'WAVE', b'fmt ', 16, 1, 2, 48000, RATE, 4, 16, b'data', DATA)
FILES = {'seek.mp4', 'master.m3u8', 'fragmented.m3u8', 'init.mp4', 'part-0.m4s', 'part-1.m4s',
         'encrypted.m3u8', 'fixture.key', 'enc-0.ts', 'enc-1.ts'}
CASES = ('HTTPS', 'redirect', 'untrusted-port', 'redirect-untrusted', 'HLS-fMP4', 'HLS-AES128', 'Range-seek', 'core-down')


def guard():
    check = ("$ErrorActionPreference='Stop'; try { $m=(Get-CimInstance Win32_ComputerSystem).Model; "
             "if ($m -notmatch 'VMware|Virtual Machine|VirtualBox|KVM|QEMU') {exit 11}; "
             "if (@(Get-NetAdapter | Where-Object Status -eq 'Up').Count) {exit 12}; exit 0 } catch {exit 13}")
    rc = subprocess.run([PS, '-NoProfile', '-NonInteractive', '-Command', check], timeout=20).returncode
    if rc: raise ValueError({11:'not a guest',12:'disconnect guest network adapters'}.get(rc,'guest check unavailable'))


def bounds(value, size):
    if value is None: return 0, size-1
    m = re.fullmatch(r'bytes=(\d+)-(\d*)', value)
    if not m: return None
    start, end = int(m[1]), min(int(m[2]), size-1) if m[2] else size-1
    return (start, end) if start <= end else None


class Ledger:
    def __init__(self):
        self.lock = threading.Lock()
        self.entries = Counter()

    def add(self, *key):
        with self.lock: self.entries[key] += 1

    def snapshot(self):
        with self.lock: return self.entries.copy()


class Server(ThreadingHTTPServer):
    daemon_threads = True

    def get_request(self):
        sock, addr = super().get_request()
        if self.role == 'direct': self.book.add('direct TCP', self.kind)
        return sock, addr

    def finish_request(self, sock, addr):
        sock.settimeout(8)
        if self.tls is None:
            return super().finish_request(sock, addr)
        try:
            wrapped = self.tls.wrap_socket(sock, server_side=True)
        except (ssl.SSLError, OSError) as err:
            self.book.add(self.role, self.kind, 'cert alert' if 'CERTIFICATE' in str(getattr(err,'reason','')) or 'UNKNOWN_CA' in str(getattr(err,'reason','')) else 'TLS aborted')
            return
        with wrapped: super().finish_request(wrapped, addr)

    def handle_error(self, request, client_address): pass  # Never expose request data.


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args): pass

    def do_CONNECT(self):
        # Only these exact ephemeral fixture endpoints exist in the map.
        dest = self.server.routes.get(self.path) if self.server.role == 'upstream' else None
        if not dest: return self.send_error(403)
        kind, port = dest
        self.server.book.add('tunnel', kind)
        with socket.create_connection((LOOP, port), timeout=4) as peer:
            self.send_response(200); self.end_headers(); self.wfile.flush()
            pair = [self.connection, peer]
            while True:
                readable, _, _ = select.select(pair, [], [], 7)
                if not readable: return
                for src in readable:
                    data = src.recv(65536)
                    if not data: return
                    (peer if src is self.connection else self.connection).sendall(data)

    def do_GET(self):
        url = urlsplit(self.path)
        role, kind = self.server.role, self.server.kind
        if role == 'upstream':
            route = self.server.routes.get(url.netloc)
            if url.scheme != 'http' or not route or route[0] != 'http': return self.send_error(403)
            role, kind = 'via', 'http'
        path = url.path.removeprefix('/')
        if path not in FILES | {'jump', 'outside', 'long.wav'}: return self.send_error(404)
        self.server.book.add(role, kind, path)
        if path in {'jump','outside'}:
            target = self.server.urls['good' if path=='jump' else 'bad']+'/seek.mp4'
            self.send_response(302); self.send_header('Location', target); self.send_header('Content-Length','0'); self.end_headers(); return
        big = path == 'long.wav'
        body = b'' if big else self.server.media[path]
        size = DATA+len(HEADER) if big else len(body)
        value = self.headers.get('Range')
        span = bounds(value, size)
        if span is None:
            self.send_response(416); self.send_header('Content-Range',f'bytes */{size}'); self.end_headers(); return
        start, end = span
        if big and value and RATE*495 <= start <= RATE*505: self.server.book.add(role, kind, 'distant range')
        self.send_response(206 if value else 200)
        if value: self.send_header('Content-Range', f'bytes {start}-{end}/{size}')
        self.send_header('Accept-Ranges','bytes'); self.send_header('Content-Length',str(end-start+1))
        self.send_header('Content-Type', 'application/vnd.apple.mpegurl' if path.endswith('.m3u8') else 'application/octet-stream')
        self.end_headers()
        if not big: self.wfile.write(body[start:end+1]); return
        while start <= end:
            count = min(32768, end-start+1)
            data = HEADER[start:start+count] if start < len(HEADER) else b''
            self.wfile.write(data+bytes(count-len(data))); start += count
            time.sleep(.01)  # Seek cannot be satisfied by a full prefetched 10-minute file.


def fixtures(stack, certdir, book, handler=Handler):
    media = {name:(ROOT/'media'/name).read_bytes() for name in FILES}
    if len(media['fixture.key']) != 16: raise ValueError('invalid fixture key size')
    urls, routes = {}, {}
    def serve(role, kind, tls):
        srv = stack.enter_context(Server((LOOP,0), handler)); srv.role, srv.kind, srv.tls = role, kind, tls
        srv.media, srv.urls, srv.routes, srv.book = media, urls, routes, book
        threading.Thread(target=srv.serve_forever, kwargs={'poll_interval':.1},daemon=True).start()
        stack.callback(srv.shutdown); return srv.server_port
    for kind in ('http','good','bad'):
        tls = None
        if kind != 'http':
            tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); tls.load_cert_chain(certdir/(kind+'.crt'),certdir/(kind+'.key'))
        port = serve('direct',kind,tls); mirror = serve('via',kind,tls)
        urls[kind] = ('https' if tls else 'http')+f'://{LOOP}:{port}'; routes[f'{LOOP}:{port}'] = (kind,mirror)
    return urls, serve('upstream','fixture',None)


def native(job):
    # Executed in a separate process so one unsupported case cannot strand the other cases.
    # The parent passes a one-use proxy URL through stdin, never the command line or report.
    dll = ROOT/'mpv/libmpv-2.dll'
    lib = c.CDLL(str(dll)); ptr, txt = c.c_void_p, c.c_char_p
    def bind(name,result,*args):
        f = getattr(lib,'mpv_'+name); f.restype, f.argtypes = result, args; return f
    class Event(c.Structure):
        _fields_ = [('id',c.c_int),('error',c.c_int),('reply',c.c_uint64),('data',ptr)]
    class End(c.Structure):
        _fields_ = [('reason',c.c_int),('error',c.c_int)]
    ctx = bind('create',ptr)()
    if not ctx: raise RuntimeError('init')
    destroy = bind('terminate_destroy',None,ptr); opt = bind('set_option_string',c.c_int,ptr,txt,txt)
    init = bind('initialize',c.c_int,ptr); get = bind('get_property_string',ptr,ptr,txt)
    free = bind('free',None,ptr); command = bind('command',c.c_int,ptr,c.POINTER(txt)); event = bind('wait_event',c.POINTER(Event),ptr,c.c_double)
    def prop(k):
        p = get(ctx,k.encode())
        if not p: return ''
        try: return c.string_at(p).decode('utf-8','replace')
        finally: free(p)
    def cmd(*args): return command(ctx,(txt*(len(args)+1))(*(a.encode() for a in args),None))
    loaded = track = seek_sent = False
    pcm = job.get('pcm')  # Retest only: collect decoded synthetic samples after seeking.
    seek = job['case']=='Range-seek' or pcm is not None
    seek_ns = None
    try:
        opts = {'config':'no','load-scripts':'no','ytdl':'no','vo':'null','ao':'null','sub-auto':'no','network-timeout':'4',
                'http-proxy':job['proxy'],'tls-verify':'yes','tls-ca-file':job['ca'],'pause':'yes' if seek else 'no'}
        if pcm is not None:
            opts.update({'ao':'pcm','ao-pcm-file':pcm,'ao-pcm-waveheader':'no','audio-format':'s16',
                         'audio-channels':'stereo','audio-samplerate':'48000','volume':'100','cache':'no','end':'504'})
        for k,v in opts.items():
            if opt(ctx,k.encode(),v.encode()) < 0: return 'option-'+k
        if init(ctx)<0 or cmd('loadfile',job['url'])<0: return 'init-or-load'
        deadline = time.monotonic()+14
        while time.monotonic()<deadline:
            ev = event(ctx,.08).contents
            if ev.id==8:
                loaded=True; kind='audio' if seek else 'video'; track = prop('current-tracks/'+kind+'/type')==kind
                if seek:
                    if pcm is not None: seek_ns = time.monotonic_ns()
                    seek_sent = cmd('seek','500','absolute+exact')>=0
                    if pcm is not None and (not seek_sent or cmd('set','pause','no')<0): return 'seek-command-error'
            if seek and pcm is None and seek_sent and track and float(prop('time-pos') or '0') >= 495: return 'seek-position'
            if ev.id==7 and ev.data:
                end = c.cast(ev.data,c.POINTER(End)).contents
                if end.reason==4 and end.error<0 and not loaded: return 'load-rejected'
                if pcm is not None and loaded and track and seek_sent and end.reason==0:
                    return 'seek-eof:'+str(seek_ns)
                return 'media-eof' if loaded and track and end.reason==0 else 'unexpected-end'
        return 'timeout'
    finally: destroy(ctx)


def expected(case, native_result, counts, good_ok, http_ok):
    def seen(*key): return counts[tuple(key)]>0
    if any(k[0] in ('direct TCP','direct') for k in counts): return 'FAIL: direct fixture connection'
    req = {'HTTPS':[('good','seek.mp4')], 'redirect':[('http','jump'),('good','seek.mp4')],
           'HLS-fMP4':[('http',n) for n in ('master.m3u8','fragmented.m3u8','init.mp4','part-0.m4s','part-1.m4s')],
           'HLS-AES128':[('http',n) for n in ('encrypted.m3u8','fixture.key','enc-0.ts','enc-1.ts')],
           'Range-seek':[('http','long.wav'),('http','distant range')]}
    if case in req:
        goal = 'seek-position' if case=='Range-seek' else 'media-eof'
        return 'PASS' if native_result==goal and all(seen('via',*r) for r in req[case]) else 'FAIL: missing native or route evidence'
    if case=='core-down':
        if not http_ok: return 'INCONCLUSIVE: corresponding live control did not pass'
        return 'PASS' if native_result=='load-rejected' and not counts else 'FAIL: media not cleanly rejected'
    if seen('via','bad','seek.mp4') or native_result=='media-eof': return 'FAIL: untrusted media accepted'
    if not good_ok: return 'INCONCLUSIVE: trusted HTTPS control did not pass'
    if case=='redirect-untrusted' and not seen('via','good','outside'): return 'FAIL: missing redirect'
    if native_result!='load-rejected' or not seen('tunnel','bad') or not seen('via','bad','cert alert'):
        return 'INCONCLUSIVE: no confirmed certificate rejection'
    return 'PASS'


def suite(report, retest=None):
    guard()
    lock = json.loads((ROOT/'mihomo-phase1.lock.json').read_bytes()); exe=ROOT/'core/mihomo.exe'
    for f, k in [(exe,'mihomo'),(ROOT/'mpv/libmpv-2.dll','libmpv')]:
        with f.open('rb') as inp:
            if hashlib.file_digest(inp,'sha256').hexdigest()!=lock[k]['binarySha256']: raise ValueError('binary hash mismatch')
    for k in list(os.environ):
        if k.upper() in {'HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY','SSL_CERT_FILE','SSL_CERT_DIR'} or k.upper().startswith(('MIHOMO_','CLASH_')): os.environ.pop(k)
    book=Ledger(); results={}
    with ExitStack() as stack:
        home=Path(stack.enter_context(tempfile.TemporaryDirectory())); cert=home/'certs'; cert.mkdir()
        cert_tool = 'GuestFixtureCerts.exe' if retest is None else 'RetestCerts.exe'
        certproc=subprocess.run([ROOT/cert_tool,str(cert)],capture_output=True,timeout=25)
        if certproc.returncode: raise ValueError('temporary certificate generation failed')
        urls,upstream = fixtures(stack,cert,book,Handler if retest is None else retest.Handler)
        with socket.socket() as s: s.bind((LOOP,0)); port=s.getsockname()[1]
        pw=secrets.token_hex(16); proxy=f'http://probe:{pw}@{LOOP}:{port}'
        cfg={'port':port,'allow-lan':False,'bind-address':LOOP,'authentication':['probe:'+pw],'skip-auth-prefixes':[],
             'geo-auto-update':False,'log-level':'silent','mode':'rule','proxies':[{'name':'fixture','type':'http','server':LOOP,'port':upstream}],'rules':['MATCH,fixture']}
        core=stack.enter_context(subprocess.Popen([exe,'-d',home,'-f','-'],cwd=home,stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL))
        def stop():
            if core.poll() is None: core.kill()
            core.wait(timeout=8)
        stack.callback(stop); core.stdin.write(json.dumps(cfg).encode()); core.stdin.close()
        def control(auth):
            conn=http.client.HTTPConnection(LOOP,port,timeout=2)
            try:
                hdr={'Proxy-Authorization':'Basic '+base64.b64encode(('probe:'+pw).encode()).decode()} if auth else {}
                conn.request('GET',urls['http']+'/seek.mp4',headers=hdr); res=conn.getresponse(); res.read(); return res.status
            finally: conn.close()
        for _ in range(80):
            if core.poll() is not None: raise ValueError('core exited during startup')
            try:
                if control(False)!=407: raise ValueError('proxy authentication guard failed')
                break
            except (ConnectionRefusedError,TimeoutError): time.sleep(.1)
        else: raise ValueError('core startup timed out')
        if control(True)!=200 or not book.snapshot()['via','http','seek.mp4']: raise ValueError('fixture control failed')
        report('Guest, binary hashes, 407 and authenticated upstream control: OK')
        if retest is not None:
            if hasattr(retest, 'origin_cases'):
                return retest.origin_cases(report, urls, proxy, cert, book, core.pid, upstream)
            return retest.cases(report,urls,proxy,cert,book)
        paths={'HTTPS':('good','seek.mp4'),'redirect':('http','jump'),'untrusted-port':('bad','seek.mp4'),
               'redirect-untrusted':('good','outside'),'HLS-fMP4':('http','master.m3u8'),'HLS-AES128':('http','encrypted.m3u8'),
               'Range-seek':('http','long.wav'),'core-down':('http','master.m3u8')}
        for case in CASES:
            if case=='core-down': stop()
            kind,name=paths[case]; before=book.snapshot()
            job={'case':case,'ca':str(cert/'trusted-ca.pem'),'proxy':proxy,'url':urls[kind]+'/'+name}
            try:
                sub=subprocess.run([sys.executable,'-I','-u',str(Path(__file__).resolve()),'--reader'],input=json.dumps(job),
                                   text=True,capture_output=True,errors='replace',timeout=22)
                result=sub.stdout.strip() if sub.returncode==0 else 'reader-error'
                if not re.fullmatch(r'(media-eof|seek-position|load-rejected|unexpected-end|timeout|reader-error|init-or-load|option-[a-z-]+)',result): result='reader-error'
            except subprocess.TimeoutExpired: result='reader-timeout'
            after=book.snapshot()-before; verdict=expected(case,result,after,results.get('HTTPS')=='PASS',results.get('HLS-fMP4')=='PASS')
            results[case]=verdict
            evidence=', '.join('/'.join(k)+'='+str(v) for k,v in sorted(after.items())) or 'no fixture connections'
            report(f'{case}: {verdict}; native={result}; {evidence}')
    return all(v=='PASS' for v in results.values())


def main():
    if sys.argv[1:]==['--reader']:
        # Only a local job on stdin; validate isolation independently before loading the DLL.
        guard(); print(native(json.load(sys.stdin))); return 0
    with (ROOT/'RESULT-2.txt').open('w',encoding='utf-8') as out:
        def report(line): print(line,flush=True); print(line,file=out,flush=True)
        report(f'Round 2 / Windows {sys.getwindowsversion().build} / Python {sys.version.split()[0]}')
        try: passed=suite(report)
        except Exception as exc:
            # ValueErrors generated by this script have fixed text; do not print paths or credentials from libraries.
            safe={'not a guest','disconnect guest network adapters','guest check unavailable','binary hash mismatch','temporary certificate generation failed',
                  'invalid fixture key size','proxy authentication guard failed','fixture control failed','core exited during startup','core startup timed out'}
            report('STOP: '+(str(exc) if type(exc) is ValueError and str(exc) in safe else type(exc).__name__)); passed=False
        report('Round 2 result: '+('PASS' if passed else 'NOT ALL PASSED'))
        report('Not tested: production Emby per-origin exception, token forwarding, process/DNS attribution.')
        return 0 if passed else 1


if __name__=='__main__': raise SystemExit(main())
