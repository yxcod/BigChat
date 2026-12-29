from pathlib import Path
import json, subprocess, sys


def history(root):
    origin = 'https://www.quanxinapp.com'
    online = json.loads(subprocess.check_output(['curl','--retry','3','--retry-all-errors','--connect-timeout','8','-fsS','--max-time','20',origin + '/version']))
    records = []
    for f in root.glob('*-*/release.json'):
        m = json.loads(f.read_text(encoding='utf-8-sig'))
        records.append((m['versionCode'],m,f.parent/'BigChat.apk'))
    local = {n:m['sha256'] for n,m,_ in records}
    if len(local)!=len(records) or max(local,default=0)!=online[0]['versionCode'] or any(local[m['versionCode']]!=m['sha256'] for m in online if m['versionCode'] in local):
        sys.exit('线上和本地发布记录不一致，请先核对待发布目录及历史摘要')
    published = {m['versionCode'] for m in online}
    return sorted((r for r in records if r[0] in published),reverse=True)


if __name__ == '__main__':
    here = Path(__file__).resolve().parent
    root = here.parents[2]/'全信安卓发布'
    if not sys.argv[1:]:
        sys.exit('请提供已核对工作区变化的更新说明，每条一个参数')
    subprocess.run(['git','status','--short'],cwd=here,check=True)
    code, meta, _ = history(root)[0]
    major, minor, patch = meta['versionName'].split('.')
    version = f'{major}.{minor}.{int(patch)+1}'
    subprocess.run(['sh',here/'build.sh',version,str(code+1-2000)],check=True)
    subprocess.run([sys.executable,here/'package.py',root/f'{version}-{code+1}',*sys.argv[1:]],check=True)
