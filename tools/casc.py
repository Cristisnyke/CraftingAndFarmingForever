"""Minimal read-only reader for the game's local CASC storage, for tools/gen_stations.py: file by FileDataID.
Encrypted chunks are decrypted with the public community key list (wowdev/TACTKeys); a chunk whose key isn't
listed comes back zero-filled, as the game client does with content it can't read yet."""
import os, struct, zlib, glob, sys

class Casc:
    def __init__(self, root, build_key):
        self.root = root
        self.data = os.path.join(root, 'Data', 'data')
        cfg = os.path.join(root, 'Data', 'config', build_key[:2], build_key[2:4], build_key)
        self.cfg = {}
        for line in open(cfg, encoding='utf-8'):
            if '=' in line and not line.startswith('#'):
                k, v = line.split('=', 1)
                self.cfg[k.strip()] = v.split()
        self._load_indices()
        self._load_encoding()
        self._load_root()

    def _load_indices(self):
        latest = {}
        for p in glob.glob(os.path.join(self.data, '*.idx')):
            n = os.path.basename(p)
            b, v = int(n[:2], 16), int(n[2:10], 16)
            if b not in latest or v > latest[b][0]:
                latest[b] = (v, p)
        self.index = {}
        for _, p in latest.values():
            d = open(p, 'rb').read()
            hsize = struct.unpack_from('<I', d, 0)[0]
            ver, bucket, extra, slen, olen, klen, obits = struct.unpack_from('<HBBBBBB', d, 8)
            pos = (8 + hsize + 0x0F) & ~0x0F
            esize = struct.unpack_from('<I', d, pos)[0]
            pos += 8
            rec = klen + olen + slen
            mask = (1 << obits) - 1
            for i in range(pos, pos + esize, rec):
                key = d[i:i + klen]
                off = int.from_bytes(d[i + klen:i + klen + olen], 'big')
                size = int.from_bytes(d[i + klen + olen:i + rec], 'little')
                self.index.setdefault(key, (off >> obits, off & mask, size))

    def read_ekey(self, ekey):
        arc, off, size = self.index[ekey[:9]]
        with open(os.path.join(self.data, 'data.%03d' % arc), 'rb') as f:
            f.seek(off)
            blob = f.read(size)
        return blte(blob[0x1E:])

    def _load_encoding(self):
        d = self.read_ekey(bytes.fromhex(self.cfg['encoding'][1]))
        assert d[:2] == b'EN'
        _, cks, eks, cps, eps, cpc, epc, _, esb = struct.unpack_from('>BBBHHIIBI', d, 2)
        pos = 22 + esb + cpc * (cks + 16)
        self.enc = {}
        for p in range(cpc):
            page = d[pos + p * cps * 1024: pos + (p + 1) * cps * 1024]
            i = 0
            while i + 6 + cks <= len(page):
                n = page[i]
                if n == 0:
                    break
                ckey = page[i + 6:i + 6 + cks]
                self.enc[ckey] = page[i + 6 + cks:i + 6 + cks + eks]
                i += 6 + cks + n * eks

    def read_ckey(self, ckey):
        return self.read_ekey(self.enc[ckey])

    def _load_root(self):
        d = self.read_ckey(bytes.fromhex(self.cfg['root'][0]))
        assert d[:4] == b'TSFM', d[:4]
        hsize, ver = struct.unpack_from('<II', d, 4)
        if hsize == 24 or hsize == 28:  # newer header with size + version
            total, named = struct.unpack_from('<II', d, 12)
            pos = hsize
        else:
            ver, (total, named), pos = 1, struct.unpack_from('<II', d, 4), 12
        allow_unnamed = total != named
        self.files = {}  # fdid -> [(locale, content, ckey)]
        while pos < len(d):
            if ver >= 2:
                n, locale, u1, u2, u3 = struct.unpack_from('<IIIIB', d, pos)
                content = u1 | u2 | (u3 << 17)
                pos += 17
            else:
                n, content, locale = struct.unpack_from('<III', d, pos)
                pos += 12
            deltas = struct.unpack_from('<%di' % n, d, pos)
            pos += 4 * n
            ckeys = [d[pos + 16 * i:pos + 16 * i + 16] for i in range(n)]
            pos += 16 * n
            if not (allow_unnamed and content & 0x10000000):
                pos += 8 * n
            fid = -1
            for i in range(n):
                fid += deltas[i] + 1
                self.files.setdefault(fid, []).append((locale, content, ckeys[i]))

    def read_fdid(self, fdid, locale=0x2):
        entries = self.files[fdid]
        pick = [e for e in entries if e[0] & locale] or entries
        return self.read_ckey(pick[0][2])

KEYS = {}
MISSING = set()

def load_keys(path):
    for line in open(path):
        p = line.split()
        if len(p) >= 2 and len(p[1]) == 32:
            KEYS[p[0].upper()] = bytes.fromhex(p[1])

def blte(b):
    assert b[:4] == b'BLTE', b[:4]
    hsize = struct.unpack_from('>I', b, 4)[0]
    if hsize == 0:
        return chunk(b[8:], 0, None)
    n = int.from_bytes(b[9:12], 'big')
    pos, out = hsize, []
    for i in range(n):
        csize, dsize = struct.unpack_from('>II', b, 12 + i * 24)
        out.append(chunk(b[pos:pos + csize], i, dsize))
        pos += csize
    return b''.join(out)

def _rotl(v, c):
    return ((v << c) & 0xffffffff) | (v >> (32 - c))

def salsa20(key, nonce, data):
    if len(key) == 16:
        const, k2 = b'expand 16-byte k', key
    else:
        const, k2 = b'expand 32-byte k', key[16:]
    c = struct.unpack('<4I', const)
    k1 = struct.unpack('<4I', key[:16]); k2 = struct.unpack('<4I', k2)
    n = struct.unpack('<2I', nonce)
    out = bytearray(data)
    for blk in range((len(data) + 63) // 64):
        st = [c[0], k1[0], k1[1], k1[2], k1[3], c[1], n[0], n[1], blk & 0xffffffff, blk >> 32,
              c[2], k2[0], k2[1], k2[2], k2[3], c[3]]
        x = st[:]
        for _ in range(10):
            for a, b_, cc, d in ((0, 4, 8, 12), (5, 9, 13, 1), (10, 14, 2, 6), (15, 3, 7, 11),
                                 (0, 1, 2, 3), (5, 6, 7, 4), (10, 11, 8, 9), (15, 12, 13, 14)):
                x[b_] ^= _rotl((x[a] + x[d]) & 0xffffffff, 7)
                x[cc] ^= _rotl((x[b_] + x[a]) & 0xffffffff, 9)
                x[d] ^= _rotl((x[cc] + x[b_]) & 0xffffffff, 13)
                x[a] ^= _rotl((x[d] + x[cc]) & 0xffffffff, 18)
        ks = struct.pack('<16I', *[(x[i] + st[i]) & 0xffffffff for i in range(16)])
        o = blk * 64
        seg = out[o:o + 64]
        out[o:o + 64] = bytes(p ^ q for p, q in zip(seg, ks))
    return bytes(out)

def chunk(c, index, dsize):
    m = c[:1]
    if m == b'N':
        return c[1:]
    if m == b'Z':
        return zlib.decompress(c[1:])
    if m == b'E':
        kl = c[1]
        name = c[2:2 + kl][::-1].hex().upper()
        p = 2 + kl
        il = c[p]
        iv = bytearray(c[p + 1:p + 1 + il])
        p += 1 + il
        kind = c[p:p + 1]
        p += 1
        key = KEYS.get(name)
        if key is None or kind != b'S':
            MISSING.add(name)
            return b'\0' * (dsize or 0)
        for i in range(4):
            iv[i] ^= (index >> (i * 8)) & 0xff
        return chunk(salsa20(key, bytes(iv).ljust(8, b'\0'), c[p:]), index, dsize)
    raise ValueError('unknown BLTE mode %r' % m)
