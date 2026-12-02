"""Build a small additive patch for the exact, previously delivered round-two kit."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT/'build/vm-transfer'
BASE = OUT/'SealPlayer-Phase1-Round2-Win64.zip'
FINAL = OUT/'SealPlayer-Phase1-Round2-Retest.zip'
RUN = '''@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist RUN-2.cmd goto missing
if not exist runtime\\python.exe goto missing
if not exist retest-hashes.json goto missing
runtime\\python.exe -I -B -u retest_media.py
set "rc=%ERRORLEVEL%"
echo.
echo Send RESULT-2R.txt from this folder. RESULT-2.txt is unchanged.
pause
popd
exit /b %rc%
:missing
echo Copy ALL patch files next to RUN-2.cmd in the extracted round-two kit.
pause
popd
exit /b 1
'''


def main():
    with BASE.open('rb') as f:
        if hashlib.file_digest(f,'sha256').hexdigest()!='ab6195f4f2131127bca3e854bdf43712ecf778a6d4e15f7cdf18b5db979e6f92':
            raise ValueError('Wrong round-two base kit')
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        exe=Path(tmp)/'RetestCerts.exe'
        compiler=Path(os.environ['SystemRoot'])/'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
        subprocess.run([compiler,'/nologo','/optimize+','/out:'+str(exe),ROOT/'tool/GuestFixtureCerts.cs'],check=True)
        files={'RetestCerts.exe':exe.read_bytes(),'retest_support.py':(ROOT/'tool/probe_mihomo_round2.py').read_bytes(),
               'retest_media.py':(ROOT/'tool/retest_media.py').read_bytes(),'RUN-2R.cmd':RUN.replace('\n','\r\n').encode('ascii')}
        with zipfile.ZipFile(BASE) as base:
            assert not (set(base.namelist()) & (set(files)|{'retest-hashes.json','RESULT-2R.txt'}))
            manifest={}
            for name in base.namelist():
                if name.startswith(('media/','mpv/','core/','runtime/')) or name=='mihomo-phase1.lock.json':
                    with base.open(name) as f: manifest[name]=hashlib.file_digest(f,'sha256').hexdigest()
        manifest.update({k:hashlib.sha256(v).hexdigest() for k,v in files.items()})
        files['retest-hashes.json']=json.dumps(manifest,indent=2,sort_keys=True).encode('utf-8')
        pending=Path(tmp)/FINAL.name
        with zipfile.ZipFile(pending,'x',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
            for name,content in files.items(): z.writestr(name,content)
        pending.rename(FINAL)
    print(FINAL)


if __name__=='__main__': main()
