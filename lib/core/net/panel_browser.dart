// The official client only understands endpoint secrets in persisted settings or
// URL queries. Keep its secret empty. Adapt the two browser transports in this
// document only, with an in-memory bearer and a WebSocket handshake protocol.
const panelLanding =
    '''<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Seal Player · MetaCubeXD</title><script defer src="/seal.js"></script></head><body><main><h1>MetaCubeXD</h1><form id="pair" autocomplete="off"><label id="label" for="code">Seal Player pairing code</label> <input id="code" type="password" inputmode="numeric" pattern="[0-9]{8}" maxlength="8" required autocomplete="off" autofocus> <button id="open">Open</button></form><p id="status" role="status"></p></main></body></html>''';
const panelBridge = r'''
(()=>{
 const zh=navigator.language.toLowerCase().startsWith('zh'),form=document.querySelector('#pair'),input=document.querySelector('#code'),status=document.querySelector('#status');
 if(zh){document.querySelector('#label').textContent='请输入 Seal Player 中的一次性配对码';document.querySelector('#open').textContent='打开面板';}
 const send=window.fetch.bind(window), WS=window.WebSocket;
 form.addEventListener('submit',async event=>{event.preventDefault();const code=input.value;input.value='';try{
  const res=await send('/pair',{method:'POST',body:code,credentials:'omit',cache:'no-store',redirect:'error'});if(!res.ok)throw Error();const key=await res.text();
  const html=await (await send('/panel.html',{cache:'no-store'})).text();
  window.fetch=(arg,opts)=>{const r=new Request(arg,opts),u=new URL(r.url);if(u.origin!==location.origin)return Promise.reject(new TypeError('Local resources only'));if(!u.pathname.startsWith('/api/'))return send(r);const headers=new Headers(r.headers);headers.set('Authorization','Bearer '+key);return send(new Request(r,{headers,credentials:'omit',redirect:'error'}));};
  window.WebSocket=class extends WS{constructor(url){const u=new URL(url,location.href);if(u.protocol!=='ws:'||u.host!==location.host||!u.pathname.startsWith('/api/'))throw new TypeError('Local panel only');super(u.href,['seal-panel',key]);}};
  // No credential in the page address, DOM, storage, or the official endpoint settings.
  // Public UI preferences only; the upstream defaults probe a different site
  // and request a bulk disconnect after switching. Neither is available here.
  localStorage.setItem('urlForLatencyTest','https://cp.cloudflare.com/generate_204');
  localStorage.setItem('autoCloseConns','false');
  document.open();document.write(html);document.close();
 }catch{status.textContent=zh?'配对失败，请在播放器重新打开面板获取新码。':'Pairing failed. Reopen the panel in Seal Player for a new code.';}});
})();
''';
