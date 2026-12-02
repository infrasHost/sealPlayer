"""Headless Edge, disposable profile. Pair only with the local test fixture.
Pass the unprivileged loopback origin and single-use code on stdin; neither is logged.
"""
import asyncio
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import urllib.request
import websockets

async def main():
    origin, code = json.loads(sys.stdin.readline())
    from urllib.parse import urlsplit
    u = urlsplit(origin)
    assert u.scheme == 'http' and u.hostname == '127.0.0.1' and u.port and not u.query and not u.username
    exe = Path(os.environ['ProgramFiles(x86)']) / 'Microsoft/Edge/Application/msedge.exe'
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as home:
        proc = subprocess.Popen([str(exe), '--headless=new','--disable-gpu','--disable-extensions','--no-first-run','--disable-sync','--disable-background-networking','--no-proxy-server','--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1', '--remote-debugging-port=0', '--user-data-dir='+home,'about:blank'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        try:
            portfile=Path(home)/'DevToolsActivePort'
            for _ in range(100):
                if portfile.exists() and portfile.read_text().splitlines(): break
                await asyncio.sleep(.1)
            port=int(portfile.read_text().splitlines()[0]);opener=urllib.request.build_opener(urllib.request.ProxyHandler({}))
            targets=json.load(opener.open(f'http://127.0.0.1:{port}/json/list',timeout=3));target=next(t for t in targets if t['type']=='page')
            async with websockets.connect(target['webSocketDebuggerUrl'],max_size=8<<20) as ws:
                seq=0;statuses={};sockets=set(); issues=set();channels={};live=set();session_keys=set()
                async def call(method,params=None):
                    nonlocal seq
                    seq+=1;await ws.send(json.dumps(dict(id=seq,method=method,params=params or {})))
                    while True:
                        event=json.loads(await asyncio.wait_for(ws.recv(),5));p=event.get('params',{})
                        if event.get('method')=='Network.responseReceived':
                            res=p['response'];path=urlsplit(res['url']).path
                            if res['url'].startswith(origin+'/'): statuses[path]=res['status']
                        if event.get('method')=='Network.webSocketCreated':
                            location=urlsplit(p['url']);sockets.add(location.path);channels[p['requestId']]=location.path
                            assert 'token=' not in location.query
                        if event.get('method')=='Network.webSocketWillSendHandshakeRequest':
                            headers=p['request']['headers'];value=next((v for k,v in headers.items() if k.lower()=='sec-websocket-protocol'),'');parts=[s.strip() for s in value.split(',')]
                            if len(parts)==2 and parts[0]=='seal-panel':session_keys.add(parts[1])
                        if event.get('method')=='Network.webSocketFrameReceived':live.add(channels.get(p['requestId']))
                        if event.get('method')=='Runtime.exceptionThrown': issues.add(p['exceptionDetails'].get('exception',{}).get('className','exception'))
                        if event.get('id')==seq:return event.get('result',{})
                async def ev(expr):return (await call('Runtime.evaluate',dict(expression=expr,returnByValue=True))).get('result',{}).get('value')
                await call('Network.enable');await call('Runtime.enable');await call('Page.navigate',{'url':origin+'/'})
                for _ in range(60):
                    if await ev("document.querySelector('#code')!==null"):break
                    await asyncio.sleep(.1)
                await ev("document.querySelector('#code').value="+json.dumps(code)+";document.querySelector('form').requestSubmit();true")
                for _ in range(90):
                    if await ev("!!document.querySelector('#__nuxt') && /overview/i.test(location.href) && document.querySelector('#__nuxt').innerText.length>80") and {'/api/connections','/api/logs','/api/memory','/api/traffic'} <= live:break
                    await asyncio.sleep(.2)
                else:
                    print('UI diagnostic:',{p:statuses.get(p) for p in ['/','/seal.js','/pair','/panel.html','/config.js']}, 'pair form present:',await ev("!!document.querySelector('#pair')"), 'official root:',await ev("!!document.querySelector('#__nuxt')"));print('UI not ready; version status:',statuses.get('/api/version'), 'entry status:',statuses.get('/_nuxt/wRaCi-60.js'),'realtime channels:',len(sockets),'exception classes:',sorted(issues));return 1
                print('Official overview rendered; authenticated version:',statuses.get('/api/version'),'; realtime channels:',len(sockets))
                assert statuses.get('/api/version')==200
                assert len(session_keys)==1
                saved=await ev("JSON.stringify([document.cookie,localStorage,sessionStorage,location.href])")
                assert all(k not in saved for k in session_keys) and code not in saved
                # Navigate using the official SPA, not a synthetic component.
                clicked=await ev("(()=>{const a=[...document.links].find(a=>/[/#]proxies$/.test(a.href));if(!a)return false;a.click();return true})()")
                assert clicked
                for _ in range(50):
                    if await ev("document.body.innerText.includes('Node 1')") and statuses.get('/api/proxies')==200:break
                    await asyncio.sleep(.15)
                else: print('Official proxies view did not show anonymous node');return 1
                await ws.send(json.dumps({'id':seq+1,'method':'Browser.close'}));return 0
        finally:
            try: proc.wait(timeout=3)
            except subprocess.TimeoutExpired: proc.terminate();proc.wait(timeout=5)
if __name__=='__main__': sys.exit(asyncio.run(main()))
