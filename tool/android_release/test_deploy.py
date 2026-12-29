"""Offline integration test. Optional arguments are two historical APK files."""
import gzip
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile

from delta import digest, generate
from upload import prepare


def exercise(root, samples):
    origin = root/'android'
    stage = root/'release'
    origin.mkdir()
    stage.mkdir()
    (stage/'patches').mkdir()
    base = origin/'BigChat.apk'
    target = stage/'BigChat.apk'
    if samples:
        for src, dst in zip(samples, (base, target)):
            shutil.copyfile(src, dst)
    else:
        for dst in (base, target):
            with zipfile.ZipFile(dst, 'w') as z:
                z.writestr('unchanged', bytes(range(256))*4096)
                z.writestr('modified', dst.name+str(dst.parent))
    def info(path):
        return dict(fileSize=path.stat().st_size, sha256=digest(path))
    old = dict(versionCode=2003, deltaFormat='QX01', **info(base))
    index = origin/'latest.json'
    index.write_text(json.dumps([old]))
    patch = stage/'patches/2003-2004.patch'
    generate(base, target, patch)
    p = {'from':2003,'to':2004,'format':'QX01','baseSha256':old['sha256'],**info(patch)}
    m = dict(versionCode=2004, versionName='1.0.3', packageName='com.yxcod.bigchat',
             abi='arm64-v8a', deltaFormat='QX01', patches=[p], **info(target))
    (stage/'release.json').write_text(json.dumps(m))
    script = (Path(__file__).parent/'windows/Publish.ps1').read_text()
    fixed = r"$root='C:\BigChatServer\BigChatRelease\android'"
    if script.count(fixed) != 1:
        raise RuntimeError('Unable to isolate test path')
    (stage/'Publish.ps1').write_text(script.replace(fixed,"$root='"+str(origin).replace("'","''")+"'"))
    upload = prepare(stage,m,2003)
    assert not (upload/'BigChat.apk').exists()
    def run(*args, fail=False, folder=upload):
        result = subprocess.run([os.getenv('PWSH','pwsh'),'-NoProfile','-ExecutionPolicy','Bypass',
                                 '-File',str(folder/'Publish.ps1'),*args],capture_output=True,text=True)
        assert (result.returncode != 0) == fail, result.stdout+result.stderr
        assert not list(folder.glob('*.tmp'))
        if fail or args:
            assert digest(base)==old['sha256'] and json.loads(index.read_text())==[old]
            assert not (origin/'2004.apk').exists()
        else:
            print(result.stdout)
    run('-Preview')
    run('-Preview',folder=stage)
    candidate = upload/'patches'/patch.name
    candidate.write_bytes(b'broken')
    run(fail=True)
    candidate.write_bytes(gzip.compress(b'QX01'+struct.pack('>ii',0,2147483647)))
    p.update(info(candidate))
    (upload/'release.json').write_text(json.dumps(m))
    run(fail=True)
    shutil.copyfile(patch,candidate)
    p.update(info(candidate))
    p['baseSha256']='0'*64
    (upload/'release.json').write_text(json.dumps(m))
    run(fail=True)
    p['baseSha256']=old['sha256']
    (upload/'release.json').write_text(json.dumps(dict(m,sha256='1'*64)))
    run(fail=True)
    shutil.copyfile(stage/'release.json',upload/'release.json')
    run()
    assert digest(base)==digest(target)==digest(origin/'2004.apk')
    assert json.loads(index.read_text())[0]==m
    assert digest(origin/'patches'/patch.name)==p['sha256']
    print('PASS',digest(base))


def test_deploy():
    with tempfile.TemporaryDirectory() as tmp:
        exercise(Path(tmp), [])


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        exercise(Path(tmp), sys.argv[1:])
