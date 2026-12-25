"""Prepare a new server upload directory without modifying any previous version."""
from delta import generate, digest
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

here = Path(__file__).resolve().parent
apk = here.parents[1] / 'build/app/outputs/flutter-apk/app-arm64-v8a-official-release.apk'
sdk = Path(os.getenv('ANDROID_HOME', Path.home() / 'Library/Android/sdk'))
tools = sdk / 'build-tools/36.1.0'
fingerprint = 'f7ddc1e422898e50c735ac0cbc9621b4c18c4ebc0b19b47bec01f6a5375dd163'
if len(sys.argv) < 3 or len(sys.argv) > 34 or any(not s.strip() or len(s.encode('utf-16-le'))>480 for s in sys.argv[2:]):
    sys.exit('用法：python3 tool/android_release/package.py 新目录 更新内容 [第二条更新内容 ...]')
os.environ.setdefault('JAVA_HOME', '/Applications/Android Studio.app/Contents/jbr/Contents/Home')
certs = subprocess.check_output([tools/'apksigner','verify','--print-certs',apk], text=True)
if re.findall(r'lineage|Signer #\d+ certificate SHA-256 digest: (\w+)',certs) != [fingerprint]:
    sys.exit('正式签名不匹配')
info = subprocess.check_output([tools/'aapt','dump','badging',apk], text=True)
match = re.search(r"^package: name='com\.yxcod\.bigchat' versionCode='(\d+)' versionName='(\d+\.\d+\.\d+)'",info)
if not match or not re.search(r"^native-code: 'arm64-v8a'\s*$",info,re.M):
    sys.exit('请检查包名、版本与架构')
sha = hashlib.sha256()
with apk.open('rb') as stream:
    for chunk in iter(lambda:stream.read(1024*1024),b''):
        sha.update(chunk)
data = dict(packageName='com.yxcod.bigchat',abi='arm64-v8a',versionCode=int(match[1]),
            versionName=match[2],fileSize=apk.stat().st_size,sha256=sha.hexdigest(),
            publishDate=datetime.date.today().isoformat(),changes=sys.argv[2:])
out = Path(sys.argv[1]).expanduser()
import tempfile
from versions import history
code = data['versionCode']
records = history(out.parent)
if out.exists() or out.name != f'{match[2]}-{code}' or code <= records[0][0]:
    sys.exit('目录名或版本号不正确')
data.update(deltaFormat='QX01',patches=[])
with tempfile.TemporaryDirectory(dir=out.parent) as temp:
    stage = Path(temp)/'release'
    shutil.copytree(here/'windows',stage)
    shutil.copyfile(here.parent/'official_site/BigChatDownload.caddy',stage/'BigChatDownload.caddy')
    target = stage/'BigChat.apk'
    shutil.copyfile(apk,target)
    if digest(target) != data['sha256']:
        sys.exit('构建产物已变化')
    (stage/'patches').mkdir()
    for old,meta,path in [r for r in records if r[1].get('deltaFormat')=='QX01'][:3]:
        if digest(path)!=meta['sha256']:
            sys.exit('历史包摘要不符')
        verification = subprocess.check_output([tools/'apksigner','verify','--print-certs',path],text=True)
        badging = subprocess.check_output([tools/'aapt','dump','badging',path],text=True)
        if re.findall(r'lineage|Signer #\d+ certificate SHA-256 digest: (\w+)',verification)!=[fingerprint] or not badging.startswith(f"package: name='com.yxcod.bigchat' versionCode='{old}' "):
            sys.exit('基准版本或签名不符')
        patch = stage/'patches'/f'{old}-{code}.patch'
        generate(path,target,patch)
        n = patch.stat().st_size
        if n*5 > data['fileSize']*4:
            patch.unlink()
            continue
        data['patches'].append(dict(format='QX01',to=code,baseSha256=meta['sha256'],
            fileSize=n,sha256=digest(patch),**{'from':old}))
        print(old,n,f"{1-n/data['fileSize']:.1%}")
    (stage/'release.json').write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
    from upload import prepare
    upload = prepare(stage, data, records[0][0])
    stage.rename(out)
    print('仅上传此目录下的内容：',out/upload.relative_to(stage))

print(out,code,match[2],sha.hexdigest())
