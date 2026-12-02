"""Run three targeted guest checks using the existing round-two payload, never the host."""
from array import array
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import threading
import time
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('media_fixture', ROOT/'retest_support.py')
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)
SIZE = base.DATA + len(base.HEADER)
LO = len(base.HEADER) + 499*base.RATE
HI = len(base.HEADER) + 505*base.RATE
# The rest of the WAV is silent. Emit a deterministic square wave in both channels only at the target.
PERIOD = struct.pack('<hh', 6144, 6144)*24 + struct.pack('<hh', -6144, -6144)*24


def body(start, n):
    out = bytearray(n)
    if start < len(base.HEADER):
        part = base.HEADER[start:start+n]; out[:len(part)] = part
    a, b = max(start,LO), min(start+n,HI)
    if b>a:
        phase = (a-LO)%len(PERIOD)
        out[a-start:b-start] = (PERIOD*((phase+b-a)//len(PERIOD)+1))[phase:phase+b-a]
    return out


def decoded_marker(pcm):
    samples = array('h'); samples.frombytes(pcm[:len(pcm)//4*4]); left = samples[::2]
    # Ignore codec start-up ramps; match 20 exact periods with ample amplitude, allowing rounding/dither.
    run = 0
    for i in range(24,len(left)):
        if abs(abs(left[i])-6144)<120 and abs(left[i]+left[i-24])<200:
            run += 1
            if run >= 960: return True
        else: run = 0
    return False


class Handler(base.Handler):
    rows = []
    row_lock = threading.Lock()

    def do_GET(self):
        uri = urlsplit(self.path)
        if uri.path!='/long.wav': return super().do_GET()
        role, kind = self.server.role, self.server.kind
        if role=='upstream':
            if uri.scheme!='http' or self.server.routes.get(uri.netloc,(None,))[0]!='http': return self.send_error(403)
            role,kind='via','http'
        self.server.book.add(role,kind,'long.wav')
        raw=self.headers.get('Range'); span=base.bounds(raw,SIZE)
        status=416 if span is None else 206 if raw is not None else 200
        row={'ns':time.monotonic_ns(),'role':role,'range':raw if raw and re.fullmatch(r'bytes=\d{1,10}-\d{0,10}',raw) else ('none' if raw is None else 'unsupported'),
             'status':status,'span':span,'written':0,'marker':0}
        with self.row_lock: self.rows.append(row)
        self.send_response(status)
        if span is None:
            self.send_header('Content-Range',f'bytes */{SIZE}'); self.end_headers(); return
        a,b=span
        if status==206: self.send_header('Content-Range',f'bytes {a}-{b}/{SIZE}')
        self.send_header('Accept-Ranges','bytes'); self.send_header('Content-Type','audio/wav'); self.send_header('Content-Length',str(b-a+1)); self.end_headers()
        while a<=b:
            n=min(32768,b-a+1); self.wfile.write(body(a,n))
            with self.row_lock:
                row['written']+=n; row['marker']+=max(0,min(a+n,HI)-max(a,LO))
            a+=n; time.sleep(.01)


def run_reader(job):
    try:
        p=subprocess.run([sys.executable,'-I','-u',str(Path(__file__).resolve()),'--reader'],input=json.dumps(job),
                         text=True,capture_output=True,errors='replace',timeout=35)
    except subprocess.TimeoutExpired: return 'reader-timeout'
    result=p.stdout.strip()
    if p.returncode==0 and re.fullmatch(r'media-eof|load-rejected|seek-eof:\d{1,22}|unexpected-end|timeout|option-[a-z-]+|init-or-load|seek-command-error',result): return result
    return 'reader-error'


def direct(c): return any(k[0] in ('direct TCP','direct') and v for k,v in c.items())


def tls_verdict(legs, redirect):
    if any(direct(c) for _,c in legs): return 'FAIL: direct fixture connection'
    reject,counts=legs[1]
    if reject=='media-eof' or counts['via','bad','seek.mp4']: return 'FAIL: untrusted media accepted'
    for i in (0,2):
        result,c=legs[i]
        if result!='media-eof' or not c['tunnel','bad'] or not c['via','bad','seek.mp4'] or (redirect and not c['via','good','outside']):
            return 'INCONCLUSIVE: matching trusted control did not pass'
    if reject!='load-rejected' or not counts['tunnel','bad'] or (redirect and not counts['via','good','outside']):
        return 'INCONCLUSIVE: incomplete rejection path'
    return 'PASS'


def range_verdict(result,rows,marker,counts):
    if direct(counts) or any(r['role']=='direct' for r in rows): return 'FAIL: direct fixture connection'
    if not result.startswith('seek-eof:') or not marker: return 'FAIL: no matching decoded audio after seek'
    t=int(result.split(':')[1])
    if not any(r['role']=='via' and r['ns']>=t and r['status']==206 and r['span'][0]>0 and r['marker']>=4096 for r in rows):
        return 'FAIL: no post-seek 206 carrying marker bytes'
    return 'PASS'


def cases(report,urls,proxy,cert,book):
    good=cert/'trusted-ca.pem'; both=cert/'both.pem'; both.write_bytes(good.read_bytes()+(cert/'other-ca.pem').read_bytes())
    outcomes=[]
    for redirect in (False,True):
        case='redirect-untrusted' if redirect else 'untrusted-port'
        url=urls['good']+'/outside' if redirect else urls['bad']+'/seek.mp4'
        legs=[]
        for label,ca in [('trust-both',both),('trust-first-only',good),('trust-both-again',both)]:
            before=book.snapshot(); result=run_reader({'case':case,'url':url,'ca':str(ca),'proxy':proxy}); counts=book.snapshot()-before; legs.append((result,counts))
            report(f'  {case} {label}: native={result}; target tunnels={counts["tunnel","bad"]}; target GET={counts["via","bad","seek.mp4"]}; redirect GET={counts["via","good","outside"]}; direct={int(direct(counts))}')
        verdict=tls_verdict(legs,redirect); outcomes.append(verdict); report(f'{case}: {verdict}')
    pcm=cert/'decoded.raw'; before=book.snapshot()
    result=run_reader({'case':'Range-seek','url':urls['http']+'/long.wav','proxy':proxy,'ca':str(good),'pcm':str(pcm)})
    # Discard raw samples with the temporary directory; report only bytes and marker detection.
    length=pcm.stat().st_size if pcm.exists() else 0
    marker=False
    if length:
        with pcm.open('rb') as f:
            f.seek(max(0,(length//4)*4-4*1024*1024)); marker=decoded_marker(f.read(4*1024*1024))
    with Handler.row_lock: rows=[r.copy() for r in Handler.rows]
    t=int(result.split(':')[1]) if result.startswith('seek-eof:') else None
    for r in rows:
        span=r['span']; cr=f'bytes {span[0]}-{span[1]}/{SIZE}' if r['status']==206 else f'bytes */{SIZE}' if r['status']==416 else 'none'
        stage='unknown' if t is None else ('after-seek' if r['ns']>=t else 'before-seek')
        report(f'  {stage} {r["role"]}: Range={r["range"]}; HTTP={r["status"]}; Content-Range={cr}; written={r["written"]}; target-bytes={r["marker"]}')
    verdict=range_verdict(result,rows,marker,book.snapshot()-before); outcomes.append(verdict)
    report(f'Range-seek: {verdict}; native={result.split(":")[0]}; decoded-bytes={length}; decoded-target-marker={int(marker)}')
    return all(v=='PASS' for v in outcomes)


def hash_file(p):
    with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()


def main():
    if sys.argv[1:]==['--reader']:
        base.guard(); print(base.native(json.load(sys.stdin))); return 0
    with (ROOT/'RESULT-2R.txt').open('w',encoding='utf-8') as out:
        def report(msg): print(msg,flush=True); print(msg,file=out,flush=True)
        report(f'Round 2 retest / Windows {sys.getwindowsversion().build} / Python {sys.version.split()[0]}')
        try:
            manifest=json.loads((ROOT/'retest-hashes.json').read_text(encoding='utf-8'))
            if not all(hash_file(ROOT/p)==sha for p,sha in manifest.items()): raise ValueError('kit mismatch')
            report('Round 2 base and patch inputs: hashes OK'); passed=base.suite(report,sys.modules[__name__])
        except Exception as exc:
            allowed={'kit mismatch','not a guest','disconnect guest network adapters','guest check unavailable','binary hash mismatch','temporary certificate generation failed',
                     'invalid fixture key size','proxy authentication guard failed','fixture control failed','core exited during startup','core startup timed out'}
            report('STOP: '+(str(exc) if type(exc) is ValueError and str(exc) in allowed else type(exc).__name__)); passed=False
        report('Three-case result: '+('PASS' if passed else 'NOT ALL PASSED'))
        report('Production Emby exception/token and process/DNS attribution are outside this test.')
        return 0 if passed else 1


if __name__=='__main__': raise SystemExit(main())
