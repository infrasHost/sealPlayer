"""Add only the hostname counter retest to the previously delivered origin kit."""
import hashlib
import json
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/vm-transfer'
BASE = OUT / 'SealPlayer-Phase1-Origin-Win64.zip'
RUN = '''@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist origin-hashes.json goto missing
if not exist runtime\\python.exe goto missing
runtime\\python.exe -I -B -u named_guest.py --named-only
set "rc=%ERRORLEVEL%"
echo.
echo Send RESULT-NAMED.txt only. Previous reports are unchanged.
pause
popd
exit /b %rc%
:missing
echo Place these files next to RUN-ORIGIN.cmd in the existing guest kit.
pause
popd
exit /b 1
'''


def main():
    with BASE.open('rb') as f:
        if hashlib.file_digest(f, 'sha256').hexdigest() != 'a053e5a2c6845ee95954ebae87490c96f3102456325abf6a7721b8a553f78bdf':
            raise ValueError('Wrong origin base kit')
    with zipfile.ZipFile(BASE) as z:
        support_hash = hashlib.sha256(z.read('origin_support.py')).hexdigest()
        manifest_hash = hashlib.sha256(z.read('origin-hashes.json')).hexdigest()
        assert set(z.namelist()).isdisjoint({'named_guest.py', 'RUN-NAMED.cmd', 'named-hashes.json'})
    files = {'named_guest.py': (ROOT/'tool/origin_guest.py').read_bytes(), 'RUN-NAMED.cmd': RUN.replace('\n','\r\n').encode('ascii')}
    hashes = {name: hashlib.sha256(data).hexdigest() for name, data in files.items()}
    hashes.update({'origin_support.py': support_hash, 'origin-hashes.json': manifest_hash})
    files['named-hashes.json'] = json.dumps(hashes, sort_keys=True, indent=2).encode('ascii')
    dest = OUT / 'SealPlayer-Phase1-Named-Retest.zip'
    with zipfile.ZipFile(dest, 'x', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name, data in files.items(): z.writestr(name, data)
    print(dest)


if __name__ == '__main__': main()
