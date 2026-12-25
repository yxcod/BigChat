"""Reuse identical compressed ZIP payloads, preserving even alignment and signing bytes."""
import gzip, hashlib, mmap, struct, zipfile


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1048576), b''):
            h.update(block)
    return h.hexdigest()


def entries(path, data):
    with zipfile.ZipFile(path) as z:
        for i in sorted(z.infolist(), key=lambda x: x.header_offset):
            if i.compress_size >= 256:
                start = i.header_offset + 30 + sum(struct.unpack_from('<HH', data, i.header_offset+26))
                yield (i.filename, i.CRC, i.compress_size), start


def generate(base, target, patch):
    with base.open('rb') as a, target.open('rb') as b, mmap.mmap(a.fileno(),0,access=mmap.ACCESS_READ) as old, mmap.mmap(b.fileno(),0,access=mmap.ACCESS_READ) as new:
        lookup = dict(entries(base, old))
        pos = 0
        with gzip.open(patch, 'wb', compresslevel=6) as out:
            out.write(b'QX01')
            def literal(end):
                if end > pos:
                    out.write(struct.pack('>ii', -1, end-pos))
                    out.write(new[pos:end])
            for key, start in entries(target, new):
                src = lookup.get(key)
                n = key[2]
                if src is not None and old[src:src+n] == new[start:start+n]:
                    literal(start)
                    out.write(struct.pack('>ii', src, n))
                    pos = start+n
            literal(len(new))
        with gzip.open(patch, 'rb') as inp:
            if inp.read(4) != b'QX01':
                raise ValueError('magic')
            pos = 0
            count = 0
            while pos < len(new):
                offset, n = struct.unpack('>ii', inp.read(8))
                count += 1
                if count > 200000 or not 0 < n <= len(new)-pos or offset < -1:
                    raise ValueError('bounds')
                restored = inp.read(n) if offset == -1 else old[offset:offset+n]
                if restored != new[pos:pos+n]:
                    raise ValueError('restore')
                pos += n
            if inp.read(1):
                raise ValueError('trailing data')
