"""Assemble the offline VM acceptance kit from verified, existing inputs. No downloads/installs."""
import argparse
import hashlib
from pathlib import Path
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build'
CANDIDATE = BUILD / 'dist/2.2.0-candidate'
OLD = 'SealPlayer-2.1.1-windows-x64-setup.exe'
SETUP = 'SealPlayer-2.2.0-windows-x64-setup.exe'
PORTABLE = 'SealPlayer-2.2.0-windows-x64.zip'
PINS = {OLD: '111fc290c812fa1c7872aa177ae878992fb2e239021d5f2cb308b61c689c0a53',
        SETUP: '35efd22edd96167b7ef8bf976a2a9db822160b062ea7329a23f16c745b8b6847',
        PORTABLE: 'bbd0f596b7038b72e615f3ec37bbbd50f483a75d177c24672ade12569e06fcef'}


def build(old):
    files = {OLD: old, SETUP: CANDIDATE / SETUP, PORTABLE: CANDIDATE / PORTABLE,
             'SHA256SUMS.txt': CANDIDATE / 'SHA256SUMS.txt',
             'README.zh.md': ROOT / 'docs/phase6-guest.zh.md',
             'RESULT-MANUAL.txt': ROOT / 'docs/phase6-manual.txt'}
    for n in ('phase6_guest.ps1', 'test_install.ps1', 'release-files.txt'):
        files[n] = ROOT / 'tool' / n
    for n in ('offline-fixture.exe', 'clip.mp4'):
        files['fixture/' + n] = BUILD / 'phase6-kit-input' / n
    sums = {n: h for h, n in (line.split('  ') for line in files['SHA256SUMS.txt'].read_text('ascii').splitlines())}
    if any(sums.get(n) != PINS[n] for n in (SETUP, PORTABLE)):
        raise ValueError('Candidate receipt changed; review the kit inputs')
    dest = BUILD / 'vm-transfer/SealPlayer-2.2.0-VM-offline-x64.zip'
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        draft = Path(tmp) / dest.name
        with zipfile.ZipFile(draft, 'w') as z:
            for n, p in files.items():
                z.write(p, n)
        with zipfile.ZipFile(draft) as z:
            if sorted(z.namelist()) != sorted(files):
                raise ValueError('Unexpected kit files')
            for n, p in files.items():
                # Reading each member to EOF also checks its CRC.
                with z.open(n) as member, p.open('rb') as original:
                    h = hashlib.file_digest(member, 'sha256').hexdigest()
                    if h != hashlib.file_digest(original, 'sha256').hexdigest() or h != PINS.get(n, h):
                        raise ValueError('Kit integrity check failed: ' + n)
        draft.replace(dest)
    with dest.open('rb') as f:
        print(dest.name, dest.stat().st_size, hashlib.file_digest(f, 'sha256').hexdigest())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archived_211_installer', type=Path)
    build(parser.parse_args().archived_211_installer)
