"""Prepare the Windows transfer separately from the immutable Mac APK archive."""
import shutil
from delta import digest


def prepare(stage, data, current):
    # If no useful current-base delta exists, the release directory is already complete.
    if not any(p['from'] == current for p in data['patches']):
        print('无适用的线上基准补丁，本次需要完整上传')
        return stage
    upload = stage / '增量上传'
    upload.mkdir()
    for name in ('Publish.ps1', 'release.json'):
        shutil.copyfile(stage/name, upload/name)
    folder = upload/'patches'
    folder.mkdir()
    for patch in data['patches']:
        name = f"{patch['from']}-{patch['to']}.patch"
        shutil.copyfile(stage/'patches'/name, folder/name)
        if digest(folder/name) != patch['sha256']:
            raise ValueError('上传补丁复制校验失败')
    total = sum(f.stat().st_size for f in upload.rglob('*') if f.is_file())
    print(f'增量上传共 {total/1e6:.2f} MB，免传完整 APK {data["fileSize"]/1e6:.2f} MB')
    return upload
