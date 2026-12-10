"""Decode QuestieDB's baked TOC metadata (base64 CBOR) for quests and NPCs.

Usage: python qdb.py <QuestieDB_Forever.toc> <out.json>
Writes {"quests": {id: {field: value}}, "npcs": {id: {field: value}}} for every
quest and NPC row.
"""
import base64, json, re, struct, sys

def cbor(b, i=0):
    ib = b[i]; i += 1
    mt, ai = ib >> 5, ib & 31
    def arg(ai, i):
        if ai < 24: return ai, i
        if ai == 24: return b[i], i + 1
        if ai == 25: return struct.unpack(">H", b[i:i+2])[0], i + 2
        if ai == 26: return struct.unpack(">I", b[i:i+4])[0], i + 4
        if ai == 27: return struct.unpack(">Q", b[i:i+8])[0], i + 8
        raise ValueError("indefinite length not supported")
    if mt == 7:
        if ai == 20: return False, i
        if ai == 21: return True, i
        if ai in (22, 23): return None, i
        if ai == 25:
            h = struct.unpack(">e", b[i:i+2])[0]; return h, i + 2
        if ai == 26: return struct.unpack(">f", b[i:i+4])[0], i + 4
        if ai == 27: return struct.unpack(">d", b[i:i+8])[0], i + 8
        raise ValueError("simple %d" % ai)
    n, i = arg(ai, i)
    if mt == 0: return n, i
    if mt == 1: return -1 - n, i
    if mt == 2: return b[i:i+n].decode("utf-8", "replace"), i + n
    if mt == 3: return b[i:i+n].decode("utf-8", "replace"), i + n
    if mt == 4:
        out = []
        for _ in range(n):
            v, i = cbor(b, i); out.append(v)
        return out, i
    if mt == 5:
        out = {}
        for _ in range(n):
            k, i = cbor(b, i); v, i = cbor(b, i); out[str(k)] = v
        return out, i
    if mt == 6:
        return cbor(b, i)
    raise ValueError(mt)

def decode(s):
    return cbor(base64.b64decode(s))[0]

toc, outp = sys.argv[1], sys.argv[2]
rx = re.compile(r"^## X-(Quest|NPC|Npc|Item|Object)-(\d+)-(\w+): (.*)$")
data = {"quests": {}, "npcs": {}, "items": {}, "objects": {}}
bad = 0
with open(toc, encoding="utf-8") as fh:
    for line in fh:
        m = rx.match(line.rstrip("\r\n"))
        if not m: continue
        kind, id_, field, val = m.groups()
        if val.startswith("~"): continue  # chunked values: not needed here
        try:
            v = decode(val)
        except Exception:
            bad += 1; continue
        bucket = data[{"Quest": "quests", "Item": "items", "Object": "objects"}.get(kind, "npcs")].setdefault(id_, {})
        if field == "S":
            if isinstance(v, dict):
                for k, x in v.items(): bucket.setdefault(k, x)
            elif isinstance(v, list):
                for k, x in enumerate(v, 1):
                    if x is not None: bucket.setdefault(str(k), x)
        else:
            bucket[field] = v
json.dump(data, open(outp, "w", encoding="utf-8"))
print("quests", len(data["quests"]), "npcs", len(data["npcs"]), "undecoded", bad)
