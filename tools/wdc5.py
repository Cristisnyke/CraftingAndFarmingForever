"""Minimal WDC5 (DB2) reader for tools/gen_stations.py: rows as {id: [field values]}, plus inline strings.
Sections whose key isn't known (zero-filled by tools/casc.py) are skipped, as the game client does."""
import struct, sys

class DB2:
    def __init__(self, path):
        d = self.d = open(path, 'rb').read()
        assert d[:4] == b'WDC5', d[:4]
        p = 4 + 4 + 128
        (self.record_count, self.field_count, self.record_size, self.string_size, self.table_hash,
         self.layout_hash, self.min_id, self.max_id, self.locale, self.flags, self.id_index,
         self.total_field_count, self.bitpacked_offset, self.lookup_count, self.fsi_size,
         self.common_size, self.pallet_size, self.section_count) = struct.unpack_from('<9IHH7I', d, p)
        p += 9 * 4 + 4 + 7 * 4
        self.sections = []
        for _ in range(self.section_count):
            self.sections.append(struct.unpack_from('<QIIIIIIII', d, p))
            p += 40
        self.fields = [struct.unpack_from('<hH', d, p + 4 * i) for i in range(self.field_count)]
        p += 4 * self.field_count
        self.fsi = [struct.unpack_from('<HHIIIII', d, p + 24 * i) for i in range(self.fsi_size // 24)]
        p += self.fsi_size
        self.pallet = d[p:p + self.pallet_size]
        p += self.pallet_size
        # common data: per field with storage type 2, additional_data_size/8 (id, value) pairs, in field order
        self.common = []
        cp = p
        pal_off = 0
        self.pal_offsets = []
        for f in self.fsi:
            self.pal_offsets.append(pal_off)
            if f[3] in (3, 4):
                pal_off += f[2]
            m = {}
            if f[3] == 2:
                for j in range(f[2] // 8):
                    k, v = struct.unpack_from('<II', d, cp + 8 * j)
                    m[k] = v
                cp += f[2]
            self.common.append(m)
        self._read_sections()

    def _read_sections(self):
        d = self.d
        self.rows = {}
        self.strings = {}
        str_base = 0
        rec_base = 0
        offset_map = bool(self.flags & 1)
        self.skipped = 0
        for (tact, off, nrec, ssize, rec_end, idl, rel, omc, copyc) in self.sections:
            p = off
            if offset_map:
                rec_bytes = rec_end - off
            else:
                rec_bytes = nrec * self.record_size
            recs = d[p:p + rec_bytes]
            p += rec_bytes
            if not offset_map:
                st = d[p:p + ssize]
                i = 0
                while i < len(st):
                    j = st.index(b'\0', i)
                    self.strings[str_base + i] = st[i:j].decode('utf-8', 'replace')
                    i = j + 1
                p += ssize
            ids = struct.unpack_from('<%dI' % (idl // 4), d, p)
            p += idl
            copies = [struct.unpack_from('<II', d, p + 8 * i) for i in range(copyc)]
            p += 8 * copyc
            omap = [struct.unpack_from('<IH', d, p + 6 * i) for i in range(omc)]
            p += 6 * omc
            relmap = {}
            if rel:
                n = struct.unpack_from('<I', d, p)[0]
                for i in range(n):
                    fk, ri = struct.unpack_from('<II', d, p + 12 + 8 * i)
                    relmap[ri] = fk
                p += rel
            om_ids = struct.unpack_from('<%dI' % (len(omap)), d, p) if omap else ()
            if tact and not any(recs):
                self.skipped += nrec
                rec_base += nrec
                str_base += ssize
                continue
            for i in range(nrec):
                if offset_map:
                    ro, rs = omap[i]
                    raw = d[ro:ro + rs]
                else:
                    raw = recs[i * self.record_size:(i + 1) * self.record_size]
                vals = self._decode(raw, rec_base + i, i, ids, offset_map)
                rid = ids[i] if ids else vals[self.id_index]
                if i in relmap:
                    vals.append(relmap[i])
                self.rows[rid] = vals
            for new, old in copies:
                if old in self.rows:
                    self.rows[new] = list(self.rows[old])
                    self.copy_of = getattr(self, 'copy_of', {})
                    self.copy_of[new] = old
            rec_base += nrec
            str_base += ssize

    def _bits(self, raw, off, size):
        v = int.from_bytes(raw[off // 8:(off + size + 7) // 8 + 1], 'little')
        return (v >> (off % 8)) & ((1 << size) - 1)

    def _decode(self, raw, gindex, lindex, ids, offset_map):
        out = []
        rid = ids[lindex] if ids else None
        for fi, f in enumerate(self.fsi):
            boff, bsize, add, kind, v1, v2, v3 = f
            if kind == 0:
                n = max(1, bsize // 32) if bsize >= 32 else 1
                w = bsize // n
                vals = [self._bits(raw, boff + w * k, w) for k in range(n)]
                out.append(('raw', vals, gindex, boff // 8))
            elif kind in (1, 5):
                v = self._bits(raw, boff, bsize)
                if kind == 5 and v & (1 << (bsize - 1)):
                    v -= 1 << bsize
                out.append(v)
            elif kind == 2:
                out.append(('common', fi))
            elif kind == 3:
                idx = self._bits(raw, boff, bsize)
                out.append(struct.unpack_from('<I', self.pallet, self.pal_offsets[fi] + idx * 4)[0])
            elif kind == 4:
                idx = self._bits(raw, boff, bsize)
                base = self.pal_offsets[fi] + idx * 4 * v3
                out.append(list(struct.unpack_from('<%dI' % v3, self.pallet, base)))
            else:
                raise ValueError('storage type %d' % kind)
        # second pass: id may come from a field, common data needs the id
        if rid is None:
            x = out[self.id_index]
            rid = x[1][0] if isinstance(x, tuple) and x[0] == 'raw' else x
        res = []
        for fi, x in enumerate(out):
            if isinstance(x, tuple) and x[0] == 'common':
                res.append(self.common[fi].get(rid, self.fsi[fi][4]))
            elif isinstance(x, tuple) and x[0] == 'raw':
                vals = x[1]
                res.append(vals[0] if len(vals) == 1 else vals)
                if len(vals) == 1:
                    self._strpos = getattr(self, '_strpos', {})
                    self._strpos[(rid, fi)] = (x[2], x[3])
            else:
                res.append(x)
        return res

    def string(self, rid, fi):
        """Resolve a string field (inline storage) of row rid."""
        rid = getattr(self, 'copy_of', {}).get(rid, rid)
        g, fbyte = self._strpos[(rid, fi)]
        v = self.rows[rid][fi]
        key = g * self.record_size + fbyte + v - self.record_count * self.record_size
        return self.strings.get(key)

if __name__ == '__main__':  # python3 -I tools/wdc5.py <file.db2>: header, storage info and the first rows
    db = DB2(sys.argv[1])
    print('layout %08X records %d rows %d skipped %d fields %d sections %d' % (
        db.layout_hash, db.record_count, len(db.rows), db.skipped, db.field_count, db.section_count))
    for f in db.fsi:
        print(' ', f)
    for rid in sorted(db.rows)[:5]:
        print(rid, db.rows[rid])
