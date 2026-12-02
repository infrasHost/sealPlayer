"""Create an additive phase-one guest kit, requiring round two and its three-case retest."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import zipfile

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'build/vm-transfer'
KITS={'SealPlayer-Phase1-Round2-Win64.zip':'ab6195f4f2131127bca3e854bdf43712ecf778a6d4e15f7cdf18b5db979e6f92',
      'SealPlayer-Phase1-Round2-Retest.zip':'6b3917b4fe1ada8e3b846ad2fe9265e0c53606f73530d5048e1c046a9a391f2b'}
RUN='''@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist runtime\\python.exe goto missing
if not exist RetestCerts.exe goto missing
if not exist RUN-2R.cmd goto missing
runtime\\python.exe -I -B -u origin_guest.py
set "rc=%ERRORLEVEL%"
echo.
echo Send RESULT-ORIGIN.txt only. Do not send certificates or trace files.
pause
popd
exit /b %rc%
:missing
echo Place all files next to RUN-2R.cmd in the extracted round-two kit, including the retest patch.
pause
popd
exit /b 1
'''


def main():
    manifest={}; existing=set()
    for name,want in KITS.items():
        path=OUT/name
        with path.open('rb') as f:
            if hashlib.file_digest(f,'sha256').hexdigest()!=want: raise ValueError('Unexpected base kit')
        with zipfile.ZipFile(path) as z:
            existing.update(z.namelist())
            for n in z.namelist():
                if n.startswith(('runtime/','media/','core/','mpv/')) or n in ('RetestCerts.exe','mihomo-phase1.lock.json'):
                    with z.open(n) as f: manifest[n]=hashlib.file_digest(f,'sha256').hexdigest()
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        d=Path(tmp); exe=d/'OriginReader.exe'; dest=OUT/'SealPlayer-Phase1-Origin-Win64.zip'
        subprocess.run(['dart.bat','compile','exe',str(ROOT/'tool/phase1_origin_reader.dart'),'-o',str(exe)],cwd=ROOT,check=True)
        subprocess.run([exe,'--self-check'],cwd=ROOT,check=True)
        files={'OriginReader.exe':exe.read_bytes(),'origin_support.py':(ROOT/'tool/probe_mihomo_round2.py').read_bytes(),
               'origin_guest.py':(ROOT/'tool/origin_guest.py').read_bytes(),'RUN-ORIGIN.cmd':RUN.replace('\n','\r\n').encode('ascii')}
        manifest.update({k:hashlib.sha256(v).hexdigest() for k,v in files.items()})
        files['origin-hashes.json']=json.dumps(manifest,sort_keys=True,indent=2).encode('ascii')
        if existing & files.keys(): raise ValueError('Overlapping kit files')
        with zipfile.ZipFile(d/dest.name,'x',zipfile.ZIP_DEFLATED,compresslevel=7) as z:
            for n,v in files.items(): z.writestr(n,v)
        (d/dest.name).rename(dest)
    print(dest)


if __name__=='__main__': main()
