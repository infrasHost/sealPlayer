"""Build the second private VM kit from the verified first kit and prebuilt offline media."""
from pathlib import Path
import hashlib
import os
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/vm-transfer'
BASE = OUT / 'SealPlayer-Phase1-HTTP-Win64.zip'
FINAL = OUT / 'SealPlayer-Phase1-Round2-Win64.zip'
MEDIA = ROOT / 'build/offline-media-fixtures'
LAUNCH = '''@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist runtime\\python.exe goto missing
if not exist probe_mihomo_round2.py goto missing
runtime\\python.exe -I -u probe_mihomo_round2.py
set "rc=%ERRORLEVEL%"
echo.
echo Send the new RESULT-2.txt from this folder, even if a case failed.
pause
popd
exit /b %rc%
:missing
echo Extract the entire ZIP to a new writable folder inside the guest, then try again.
pause
popd
exit /b 1
'''


def main():
    with BASE.open('rb') as fp:
        if hashlib.file_digest(fp,'sha256').hexdigest() != '2ce05ed9582f258df2ad7452aac8092dae43117ab94b1a662f0154d0390f457f':
            raise ValueError('Wrong first-round base kit')
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        certutil = Path(tmp) / 'GuestFixtureCerts.exe'
        compiler = Path(os.environ['SystemRoot'])/'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
        subprocess.run([compiler,'/nologo','/optimize+','/out:'+str(certutil),ROOT/'tool/GuestFixtureCerts.cs'],check=True)
        archive = Path(tmp)/FINAL.name
        with zipfile.ZipFile(BASE) as base, zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED,compresslevel=5) as z:
            for n in base.namelist():
                if n.startswith(('runtime/','mpv/','core/','licenses/')) or n=='mihomo-phase1.lock.json': z.writestr(n,base.read(n))
            for n in ['seek.mp4','master.m3u8','fragmented.m3u8','init.mp4','part-0.m4s','part-1.m4s',
                      'encrypted.m3u8','fixture.key','enc-0.ts','enc-1.ts']:
                z.write(MEDIA/n,'media/'+n)
            z.write(certutil,certutil.name); z.write(ROOT/'tool/GuestFixtureCerts.cs','source/GuestFixtureCerts.cs')
            z.write(ROOT/'tool/probe_mihomo_round2.py','probe_mihomo_round2.py')
            z.writestr('RUN-2.cmd',LAUNCH.replace('\n','\r\n').encode('ascii'))
            z.writestr('README.txt','Private round 2 VM kit. Unzip into a NEW local folder. Disconnect all guest adapters, run RUN-2.cmd as a regular user, return RESULT-2.txt. No system certificate installation. The HLS key is random synthetic fixture data. The harness generates temporary TLS identities inside the guest. Not a release.\r\n')
        archive.rename(FINAL)  # Windows refuses to overwrite an existing delivered kit.
    print(FINAL)


if __name__=='__main__': main()
