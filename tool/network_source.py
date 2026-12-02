"""Build the offline source companion for the pinned network components (Python 3.11+).
Run from the trusted project; never execute downloaded code or unpack it into the workspace.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parent.parent
LOCK = ROOT / 'tool/mihomo-phase1.lock.json'


def digest(p):
    with p.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def fetch(cache, name, url, expected):
    for p in cache.glob(f'{name}-*/{name}.tar.gz'):
        if digest(p) == expected:
            return p
    d = Path(tempfile.mkdtemp(prefix=name+'-', dir=cache))
    p = d / (name+'.tar.gz')
    subprocess.run(['curl.exe', '--fail', '--silent', '--show-error', '--location',
                    '--connect-timeout', '20', '--max-time', '1200', '--retry', '2',
                    '--header', 'Accept: application/octet-stream', '--output', str(p), url], check=True)
    if digest(p) != expected:
        raise ValueError(f'wrong {name} input; will not package')
    return p


def embedded_ca(exe, lock):
    if digest(exe) != lock['binarySha256']:
        raise ValueError('wrong mihomo executable')
    b = exe.read_bytes()
    matches = list(re.finditer(rb'(?:-----BEGIN CERTIFICATE-----\n[A-Za-z0-9+/=\n]+?-----END CERTIFICATE-----\n){2,}', b))
    ca, = [m for m in matches if hashlib.sha256(m[0]).hexdigest() == lock['buildCA']['sha256']]
    # component/ca._CaCertificates is an embedded Go []byte. Verify its exact
    # PE virtual address AND its declared length/capacity, not just PEM delimiters.
    pe, = struct.unpack_from('<I', b, 60)
    count, = struct.unpack_from('<H', b, pe+6)
    optional, = struct.unpack_from('<H', b, pe+20)
    base, = struct.unpack_from('<Q', b, pe+24+24)
    for i in range(count):
        _, rva, size, offset = struct.unpack_from('<IIII', b, pe+24+optional+i*40+8)
        if offset <= ca.start() and ca.end() <= offset+size:
            descriptor = struct.pack('<QQQ', base+rva+ca.start()-offset, len(ca[0]), len(ca[0]))
            if b.count(descriptor) == 1:
                return ca[0]
    raise ValueError('could not identify exact Go embed length')


def build(out):
    pins = json.loads(LOCK.read_text(encoding='utf-8'))
    core = pins['mihomo']; panel = pins['metacubexd']
    cache = ROOT/'build/source-inputs'; cache.mkdir(parents=True, exist_ok=True)
    files = {name+'.tar.gz': fetch(cache, name, f"https://codeload.github.com/{p['repo']}/tar.gz/{p['commit']}", p['sourceArchiveSha256']) for name,p in [('mihomo',core),('metacubexd',panel)]}
    for name, data in core['buildInputsFromReleaseMetadata'].items():
        files[name+'.tar.gz'] = fetch(cache,name,f"https://api.github.com/repos/{core['repo']}/releases/assets/{data['assetId']}",data['sha256'])
    files.update({'lock.json':LOCK, 'mihomo-build.commit':ROOT/'tool/mihomo-build.commit',
                  'rebuild-mihomo.sh':ROOT/'tool/rebuild-mihomo.sh','README.md':ROOT/'docs/network-source.md'})
    ca=embedded_ca(ROOT/'third_party/mihomo/mihomo.exe',core)
    commit=files['mihomo-build.commit'].read_bytes()
    if hashlib.sha1(b'commit '+str(len(commit)).encode()+b'\0'+commit).hexdigest()!=core['commit']:
        raise ValueError('wrong Git commit object')
    sums=[(digest(p),n) for n,p in files.items()]+[(hashlib.sha256(ca).hexdigest(),'ca-certificates.crt')]
    out.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        draft=Path(tmp)/out.name
        with zipfile.ZipFile(draft,'w',compression=zipfile.ZIP_STORED) as z:
            for n,p in files.items(): z.write(p,n)
            z.writestr('ca-certificates.crt',ca)
            z.writestr('SHA256SUMS.txt',''.join(f'{h}  {n}\n' for h,n in sorted(sums,key=lambda e:e[1])))
        with zipfile.ZipFile(draft) as z:
            if z.testzip():raise ValueError('source companion CRC failure')
        draft.replace(out)
    print('Verified source companion:',out.name,digest(out))


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('output',type=Path);build(p.parse_args().output.resolve())
