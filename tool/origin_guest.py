"""Phase-one guest-only origin and ownership checks. Reuse the validated round-two fixture."""
import ctypes as C
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import queue
import re
import secrets
import socket
import struct
import subprocess
import sys
import threading
import time
from urllib.parse import urlsplit

ROOT=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('origin_support',ROOT/'origin_support.py')
base=importlib.util.module_from_spec(spec); spec.loader.exec_module(base)


class Handler(base.Handler):
    marker=''; domain=''; authority=''

    def do_CONNECT(self):
        if self.server.role=='upstream' and self.path==self.authority:
            self.server.book.add('named upstream',)
            self.path='127.0.0.1:'+str(urlsplit('//'+self.authority).port)
        return super().do_CONNECT()

    def do_GET(self):
        u=urlsplit(self.path)
        if self.server.role=='upstream' and self.authority and u.netloc==self.authority and u.scheme=='http' and u.path=='/seek.mp4':
            self.server.book.add('named upstream',); self.path=u._replace(netloc='127.0.0.1:'+str(u.port)).geturl()
        if self.server.role=='via' and self.server.kind in ('good','bad') and u.path in ('/outside','/seek.mp4'):
            structured=self.headers.get('X-Emby-Authorization',''); token=self.headers.get('X-Emby-Token','')
            key=self.marker
            if token==key and key in structured: self.server.book.add('both auth',self.server.kind)
            if key in self.path or any(key in v for _,v in self.headers.items()): self.server.book.add('any marker',self.server.kind)
            # Hold each measured positive connection open long enough for an OS ownership sample.
            time.sleep(.65)
        if u.path=='/seek.mp4' and self.server.kind=='http': time.sleep(.4)
        super().do_GET()


# Windows IP Helper IPv4 owner PID rows. Only retain endpoints of this guest's child processes.
def tcp4():
    fn=C.windll.iphlpapi.GetExtendedTcpTable; size=C.c_uint32(0)
    rc=fn(None,C.byref(size),False,socket.AF_INET,5,0)
    if rc!=122: raise OSError(rc)
    for _ in range(3):
        buf=C.create_string_buffer(size.value); rc=fn(buf,C.byref(size),False,socket.AF_INET,5,0)
        if rc==0: break
        if rc!=122: raise OSError(rc)
    else: raise OSError(rc)
    n=struct.unpack_from('<I',buf,0)[0]; rows=[]
    for i in range(n):
        state,local,lp,remote,rp,pid=struct.unpack_from('<6I',buf,4+24*i)
        if state==5: rows.append((pid,local,socket.ntohs(lp&65535),remote,socket.ntohs(rp&65535)))
    return rows


class Observe:
    def __init__(self,core,up,proxy):
        self.core,self.up,self.proxy=core,up,proxy; self.dart=self.native=self.handle=0; self.edges=set(); self.errors=0
        self.lock=threading.Lock(); self.done=threading.Event(); self.t=threading.Thread(target=self.sample,daemon=True)
    def sample(self):
        loop=int.from_bytes(socket.inet_aton(base.LOOP),'little')
        while not self.done.is_set():
            try:
                for pid,la,lp,ra,rp in tcp4():
                    with self.lock:
                        if pid==self.core and ra==loop and rp==self.up: self.edges.add('core-upstream')
                        if pid==self.dart and ra==loop and rp==self.proxy: self.edges.add('dart-core')
                        if pid==self.native and ra==loop and rp==self.handle: self.edges.add('native-expected')
                        if pid in (self.dart,self.native) and pid and not (la==loop and ra==loop): self.edges.add('unexpected nonloopback')
                        # A Dart relay also has an accepted inbound socket FROM the native reader.
                        if pid==self.dart and pid and lp!=self.handle and rp!=self.proxy: self.edges.add('unexpected dart destination')
                        if pid==self.native and pid and rp!=self.handle: self.edges.add('unexpected native destination')
            except OSError: self.errors+=1
            self.done.wait(.04)
    def __enter__(self): self.t.start(); return self
    def __exit__(self,*_): self.done.set(); self.t.join(2)


def spawn(args,job):
    p=subprocess.Popen(args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True,encoding='utf-8')
    try: p.stdin.write(json.dumps(job)); p.stdin.close(); p.stdin=None; return p
    except BaseException: clean(p); raise


def clean(p):
    if p.poll() is None: p.kill()
    p.wait(timeout=8)
    if p.stdout: p.stdout.close()


def first_line(p):
    q=queue.Queue(1)
    threading.Thread(target=lambda:q.put(p.stdout.readline()),daemon=True).start()
    try: return q.get(timeout=18).strip()
    except queue.Empty: return ''


def reader(job,watch):
    p=spawn([sys.executable,'-I','-B','-u',str(Path(__file__).resolve()),'--reader'],job)
    try:
        with watch.lock: watch.native=p.pid
        out,_=p.communicate(timeout=32); code=out.strip()
        return p.pid,code if p.returncode==0 and code in ('media-eof','load-rejected','timeout','unexpected-end') else 'reader-error'
    except subprocess.TimeoutExpired: return p.pid,'reader-timeout'
    finally: clean(p)


def decision(case,native,relay,counts):
    if any(k[0] in ('direct TCP','direct') for k in counts): return 'FAIL: direct origin connection'
    if counts['any marker','bad']: return 'FAIL: foreign origin received marker'
    own=counts['both auth','good']>0; foreign=counts['via','bad','seek.mp4']>0
    blocked=relay=='tls-refused' and native=='load-rejected'
    if case=='exception-off': ok=blocked and counts['tunnel','good'] and not counts['via','good','seek.mp4']
    elif case=='exception-on': ok=relay=='fetched' and native=='media-eof' and own and counts['via','good','seek.mp4']
    elif case=='redirect-untrusted': ok=blocked and own and counts['via','good','outside'] and counts['tunnel','bad'] and not foreign
    else: ok=relay=='fetched' and native=='media-eof' and own and counts['via','good','outside'] and foreign
    return 'PASS' if ok else 'NOT PROVEN'


def dns_trace(cert,report):
    # Transient, unique guest ETW session only. Do not enable persistent channels or ask for elevation.
    from contextlib import contextmanager
    @contextmanager
    def scope():
        logman=str(Path(os.environ['SystemRoot'])/'System32/logman.exe'); name='SealFixture-'+secrets.token_hex(8); etl=cert/'fixture-dns.etl'
        status={'file':None}
        rc=subprocess.run([logman,'start',name,'-p','Microsoft-Windows-DNS-Client','0xffffffffffffffff','5','-o',str(etl),'-ets'],capture_output=True,timeout=10).returncode
        try: yield status
        finally:
            if rc==0:
                stopped=subprocess.run([logman,'stop',name,'-ets'],capture_output=True,timeout=15).returncode==0
                if not stopped: raise RuntimeError('guest trace stop failed: '+name)
                if etl.is_file(): status['file']=etl
            else: report('DNS trace: unavailable with this guest account; no escalation attempted')
    return scope()


def dns_counts(etl,domain,positive,pid,core):
    if not etl: return None
    script="""$ErrorActionPreference='Stop'; $a=0; $b=0; $c=0; $other=0; Get-WinEvent -Path $env:SP_ETL -Oldest | ForEach-Object {if ($_.ProviderName -eq 'Microsoft-Windows-DNS-Client' -and $_.Id -in 3006,3008) {$x=[xml]$_.ToXml(); $q=@($x.Event.EventData.Data | Where-Object Name -eq QueryName)[0].'#text'; $p=[int]$_.ProcessId; if ($q -and ($q.TrimEnd('.') -eq $env:SP_CONTROL) -and $p -eq [int]$env:SP_PLAYER) {$a++}; if ($q -and ($q.TrimEnd('.') -eq $env:SP_NAME)) {if ($p -eq [int]$env:SP_PLAYER){$b++}elseif($p -eq [int]$env:SP_CORE){$c++}else{$other++}}}}; Write-Output (('{0},{1},{2},{3}') -f $a,$b,$c,$other)
"""
    p=subprocess.run([base.PS,'-NoProfile','-NonInteractive','-Command',script],capture_output=True,text=True,errors='replace',timeout=25,
                     env={**os.environ,'SP_ETL':str(etl),'SP_NAME':domain,'SP_CONTROL':positive,'SP_PLAYER':str(pid),'SP_CORE':str(core)})
    text=p.stdout.strip()
    return list(map(int,text.split(','))) if not p.returncode and re.fullmatch(r'\d+,\d+,\d+,\d+',text) else None


def origin_cases(report,urls,proxy,cert,book,core,upstream):
    if sys.argv[1:]==['--named-only']:
        return named_case(report,urls,proxy,cert,book,core,upstream)
    port=urlsplit(proxy).port; Handler.marker=secrets.token_hex(24); results=[]; valid_chain=False
    own=urls['good']; other=urls['bad']; targets=[own+'/seek.mp4',own+'/outside',other+'/seek.mp4']; edges=set()
    for case in ('exception-off','exception-on','redirect-untrusted','redirect-valid'):
        before=book.snapshot(); relay='no-result'; native='not-run'; first=''
        job={'proxy':proxy,'marker':Handler.marker,'targets':targets,'start':targets[1 if case.startswith('redirect') else 0],
             'server':own,'exception':case!='exception-off','trustForeign':case=='redirect-valid','foreignCA':str(cert/'other-ca.pem')}
        p=spawn([ROOT/'OriginReader.exe'],job); native_pid=0
        try:
            first=first_line(p)
            if re.fullmatch(r'handle http://127\.0\.0\.1:\d+/[a-f0-9]{48}\.mp4',first):
                url=first.split(' ',1)[1]; w=Observe(core,upstream,port); w.dart=p.pid; w.handle=urlsplit(url).port
                with w:
                    native_pid,native=reader({'case':'relay','proxy':'','ca':str(cert/'trusted-ca.pem'),'url':url},w)
                    try: out,_=p.communicate(timeout=8); relay=out.strip() if out.strip() in ('fetched','read-error','tls-refused') else 'relay-error'
                    except subprocess.TimeoutExpired: relay='relay-timeout'
                current=w.edges; edges.update(current)
            else: current=set(); relay='handle-unavailable'
        finally: clean(p)
        c=book.snapshot()-before; verdict=decision(case,native,relay,c); results.append(verdict)
        if verdict=='PASS' and native=='media-eof' and {'core-upstream','dart-core','native-expected'}<=current:
            valid_chain=True
        report(f'{case}: {verdict}; native={native}; relay={relay}; owned-auth={c["both auth","good"]}; foreign-GET={c["via","bad","seek.mp4"]}; foreign-marker={c["any marker","bad"]}; PIDs(native/dart/core)={native_pid}/{p.pid}/{core}; PID edges={",".join(sorted(current)) or "none"}')
    required={'core-upstream','dart-core','native-expected'}
    pidresult='FAIL' if edges-required else 'PASS (sampled)' if valid_chain else 'INCONCLUSIVE'; report('Controlled MP4 PID chain: '+pidresult); results.append('PASS' if pidresult.startswith('PASS') else pidresult)
    named_ok=named_case(report,urls,proxy,cert,book,core,upstream)
    return all(r=='PASS' for r in results) and named_ok


def named_evidence(counts,native,edges):
    hits=counts[('named upstream',)]  # Ledger.add(*key) always stores a tuple, including singleton keys.
    routed=bool(native=='media-eof' and hits and counts['via','http','seek.mp4'] and not any(k[0] in ('direct','direct TCP') for k in counts))
    pid_ok=edges=={'native-expected','core-upstream'}
    return hits,routed,pid_ok


def named_case(report,urls,proxy,cert,book,core,upstream):
    port=urlsplit(proxy).port
    domain='media-'+secrets.token_hex(8)+'.invalid'; positive='control-'+secrets.token_hex(8)+'.invalid'; Handler.authority=domain+':'+str(urlsplit(urls['http']).port)
    with dns_trace(cert,report) as status:
        before=book.snapshot(); w=Observe(core,upstream,port); w.handle=port
        with w: pid,native=reader({'case':'named','proxy':proxy,'ca':str(cert/'trusted-ca.pem'),'url':'http://'+Handler.authority+'/seek.mp4','dnsControl':positive},w)
        c=book.snapshot()-before
    dns=dns_counts(status['file'],domain,positive,pid,core)
    hits,good,edge_ok=named_evidence(c,native,w.edges)
    report(f'Named native HTTP: {"PASS" if good and edge_ok else "NOT PROVEN"}; native={native}; named-upstream={hits}; via-GET={c["via","http","seek.mp4"]}; direct-TCP={sum(v for k,v in c.items() if k[0]=="direct TCP")}; native-PID={pid}; core-PID={core}; PID edges={",".join(sorted(w.edges)) or "none"}')
    verdict='INCONCLUSIVE'
    if dns:
        control,player,by_core,other_pid=dns
        verdict='FAIL' if player else 'PASS (observed name only)' if good and control and not other_pid else 'INCONCLUSIVE'
        report(f'DNS events: native positive-control={control}; media query by native={player}; by core={by_core}; by other PID={other_pid}')
    report('Native DNS attribution: '+verdict); report('Scope: fixture MP4 only; not released app wiring, all protocols, or machine-wide absence of traffic.')
    return bool(good and edge_ok and verdict.startswith('PASS'))


def main():
    if sys.argv[1:]==['--reader']:
        base.guard(); j=json.load(sys.stdin); result=base.native(j)
        if 'dnsControl' in j:
            if not re.fullmatch(r'control-[a-f0-9]{16}\.invalid',j['dnsControl']): return 2
            try: socket.getaddrinfo(j['dnsControl'],80,socket.AF_INET)
            except socket.gaierror: pass
        print(result); return 0
    named_only=sys.argv[1:]==['--named-only']
    with (ROOT/('RESULT-NAMED.txt' if named_only else 'RESULT-ORIGIN.txt')).open('w',encoding='utf-8') as out:
        def report(msg): print(msg,flush=True); print(msg,file=out,flush=True)
        title='Named HTTP + DNS only' if named_only else 'Origin + PID'
        report(f'{title} / Windows {sys.getwindowsversion().build} / Python {sys.version.split()[0]}')
        try:
            manifest=json.loads((ROOT/'origin-hashes.json').read_text('utf-8'))
            if named_only: manifest.update(json.loads((ROOT/'named-hashes.json').read_text('utf-8')))
            for name,wanted in manifest.items():
                with (ROOT/name).open('rb') as f:
                    if hashlib.file_digest(f,'sha256').hexdigest()!=wanted: raise ValueError('kit mismatch')
            ok=base.suite(report,sys.modules[__name__])
        except Exception as e:
            safe={'kit mismatch','not a guest','disconnect guest network adapters','guest check unavailable','binary hash mismatch','temporary certificate generation failed','invalid fixture key size','proxy authentication guard failed','fixture control failed','core exited during startup','core startup timed out'}
            msg=str(e) if type(e) is ValueError and str(e) in safe else type(e).__name__
            if re.fullmatch(r'guest trace stop failed: SealFixture-[a-f0-9]{16}',str(e)): msg=str(e)
            report('STOP: '+msg); ok=False
        report('Result: '+('PASS' if ok else 'NOT ALL PROVEN')); return 0 if ok else 1


if __name__=='__main__': raise SystemExit(main())
