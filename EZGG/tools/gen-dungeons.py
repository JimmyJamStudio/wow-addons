#!/usr/bin/env python3
"""Generate EZGG/addon/EZGG/DungeonData.lua from QuestieDB's WoW: Forever 1.60.1 database.

Extracts all 12 Classic leveling dungeons (Ragefire Chasm -> Zul'Farrak) plus all
9 brand-new WoW: Forever custom 5-player dungeons (Hall of Thanes -> Shaper's Terrace)
with verified quest IDs, levels, factions (Horde / Alliance / Shared), class restrictions,
prerequisites, starter & turn-in NPCs/objects + coordinates, and objective summaries.
"""
import base64
import os
import re
import struct
import zlib

QDB_ROOT = r"D:\Warcraft\World of Warcraft\_forever_\Interface\AddOns\QuestieDB"
TOC_PATH = os.path.join(QDB_ROOT, "QuestieDB_Forever.toc")
AREA_TO_MAP_PATH = os.path.join(QDB_ROOT, "support", "Forever", "Zones", "areaIdToUiMapId.lua")
OUT_PATH = os.path.join(os.path.dirname(__file__), "..", "addon", "EZGG", "DungeonData.lua")

# Exclude repeatable spam / SoD-only raid quests that don't belong in 5-man leveling prep
EXCLUDE_QUESTS = {
    78916, 78917,  # SoD BFD 10-man raid Heart of the Void
    2951, 2952, 2953,  # Gnomeregan Sparklematic repeatable turn-ins
    3375,  # Uldaman Replacement Phial
}

# 21 dungeons to generate (7 endgame Classic dungeons stay hand-crafted in Dungeons.lua)
DUNGEONS = [
    # (key, name, levels, minLvl, maxLvl, forever, zoneIds, entranceArea, entX, entY, entNote, subArea)
    ("rfc",       "Ragefire Chasm",            "13-18", 13, 18, False, {2437},        1637, 52.6, 49.0, "Ragefire Chasm portal (Cleft of Shadow)", "Cleft of Shadow"),
    ("thanes",    "The Hall of Thanes",        "13-18", 13, 18, True,  {16919},       1537, 27.6, 47.8, "Old Ironforge entrance (beneath Throne Room)", "Old Ironforge"),
    ("deadmines", "The Deadmines",             "17-24", 17, 24, False, {1581},        40,   42.5, 71.7, "Deadmines mine entrance (Moonbrook)", "Moonbrook"),
    ("wc",        "Wailing Caverns",           "17-24", 17, 24, False, {718},         17,   46.0, 36.5, "Wailing Caverns skull cave entrance", "Lushwater Oasis"),
    ("lordaeron", "Ruins of Lordaeron",        "18-24", 18, 24, True,  {16611},       1497, 72.4, 11.4, "Ruins of Lordaeron dungeon entrance", "Courtyard"),
    ("sfk",       "Shadowfang Keep",           "22-28", 22, 28, False, {209},         130,  44.8, 67.8, "Shadowfang Keep gate (Pyrewood Village)", "Pyrewood Village"),
    ("stockade",  "The Stockade",              "22-30", 22, 30, False, {717},         1519, 52.4, 70.0, "The Stockade entrance (Mage Quarter canal)", "The Canals"),
    ("bfd",       "Blackfathom Deeps",         "23-32", 23, 32, False, {719},         331,  14.5, 14.2, "Blackfathom Deeps ruins entrance (Zoram Strand)", "Zoram Strand"),
    ("wetlands",  "Excavation Site: Wetlands", "24-32", 24, 32, True,  {16732},       11,   47.8, 56.2, "Wetlands Excavation Site dungeon entrance", "Whelgar's Excavation"),
    ("gnomer",    "Gnomeregan",                "28-36", 28, 36, False, {721, 133},    1,    24.3, 39.8, "Gnomeregan front gate (west Dun Morogh)", "New Tinkertown"),
    ("rfk",       "Razorfen Kraul",            "29-38", 29, 38, False, {491, 1717},   17,   42.9, 90.2, "Razorfen Kraul briar gate (south Barrens)", "Southern Barrens"),
    ("dalaran",   "City of Dalaran",           "28-35", 28, 35, True,  {16544},       36,   8.5,  59.2, "City of Dalaran dungeon entrance", "Dalaran Crater"),
    ("sm",        "Scarlet Monastery",         "30-42", 30, 42, False, {796},         85,   82.6, 33.8, "Scarlet Monastery courtyard (NE Tirisfal)", "Scarlet Monastery"),
    ("drowned",   "The Drowned City",          "34-42", 34, 42, True,  {16550},       33,   21.2, 27.8, "The Drowned City entrance (NW STV coast)", "Vile Reef Coast"),
    ("rfd",       "Razorfen Downs",            "36-46", 36, 46, False, {722},         17,   49.0, 93.9, "Razorfen Downs entrance (south Barrens)", "Southern Barrens"),
    ("uldaman",   "Uldaman",                   "38-48", 38, 48, False, {1337, 1517},  3,    44.6, 12.1, "Uldaman main entrance (north Badlands)", "Badlands"),
    ("kroldok",   "Krol'dok Stronghold",       "40-46", 40, 46, True,  {16842},       16591, 37.5, 37.3, "Krol'dok Stronghold entrance (Riverglades)", "Riverglades"),
    ("zf",        "Zul'Farrak",                "42-50", 42, 50, False, {1176, 978},   440,  38.7, 20.1, "Zul'Farrak gate (NW Tanaris)", "Sandsorrow Watch"),
    ("alcaz",     "Alcaz Prison",              "48-55", 48, 55, True,  {16620},       15,   75.3, 14.1, "Alcaz Prison entrance (Alcaz Island)", "Alcaz Island"),
    ("blackmaw",  "Blackmaw Hold",             "52-60", 52, 60, True,  {16554},       16,   38.6, 33.2, "Blackmaw Hold gate (north Azshara)", "Timbermaw Hold"),
    ("shapers",   "The Shaper's Terrace",      "58-60", 58, 60, True,  {16667},       490,  48.0, 6.0,  "The Shaper's Terrace entrance (north Un'Goro)", "North Un'Goro"),
]

# Classic / Forever zone metadata: areaID -> (key, uiMapID, name, color)
ZONE_META = {
    1:     ("DUNMOROGH",    1426, "Dun Morogh",           "|cff67e8f9"),
    3:     ("BADLANDS",     1418, "Badlands",             "|cffe5a95c"),
    4:     ("BLASTED",      1419, "Blasted Lands",        "|cfff97316"),
    8:     ("SWAMP",        1435, "Swamp of Sorrows",     "|cff4ade80"),
    10:    ("DUSKWOOD",     1431, "Duskwood",             "|cff94a3b8"),
    11:    ("WETLANDS",     1437, "Wetlands",             "|cff2dd4bf"),
    12:    ("ELWYNN",       1429, "Elwynn Forest",        "|cff4ade80"),
    14:    ("DUROTAR",      1411, "Durotar",              "|cfff97316"),
    15:    ("DUSTWALLOW",   1445, "Dustwallow Marsh",     "|cff60a5fa"),
    16:    ("AZSHARA",      1447, "Azshara",              "|cfff472b6"),
    17:    ("BARRENS",      1413, "The Barrens",          "|cffe5a95c"),
    28:    ("WPL",          1422, "Western Plaguelands",  "|cffc084fc"),
    33:    ("STV",          1434, "Stranglethorn Vale",   "|cff4ade80"),
    36:    ("ALTERAC",      1416, "Alterac Mountains",    "|cff94a3b8"),
    38:    ("LOCHMODAN",    1432, "Loch Modan",           "|cff60a5fa"),
    40:    ("WESTFALL",     1436, "Westfall",             "|cfffbbf24"),
    41:    ("DEADWIND",     1430, "Deadwind Pass",        "|cff94a3b8"),
    44:    ("REDRIDGE",     1433, "Redridge Mountains",   "|cfffb923c"),
    45:    ("ARATHI",       1417, "Arathi Highlands",     "|cffe5a95c"),
    46:    ("BURNING",      1428, "Burning Steppes",      "|cfff97316"),
    47:    ("HINTERLANDS",  1425, "The Hinterlands",      "|cff34d399"),
    51:    ("SEARING",      1427, "Searing Gorge",        "|cfffb923c"),
    85:    ("TIRISFAL",     1420, "Tirisfal Glades",      "|cffc084fc"),
    130:   ("SILVERPINE",   1421, "Silverpine Forest",    "|cff94a3b8"),
    139:   ("EPL",          1423, "Eastern Plaguelands",  "|cffe879f9"),
    141:   ("TELDRASSIL",   1438, "Teldrassil",           "|cffc084fc"),
    148:   ("DARKSHORE",    1439, "Darkshore",            "|cff60a5fa"),
    215:   ("MULGORE",      1412, "Mulgore",              "|cff4ade80"),
    267:   ("HILLSBRAD",    1424, "Hillsbrad Foothills",  "|cff4ade80"),
    331:   ("ASHENVALE",    1440, "Ashenvale",            "|cff60a5fa"),
    357:   ("FERALAS",      1444, "Feralas",              "|cff2dd4bf"),
    361:   ("FELWOOD",      1448, "Felwood",              "|cffa3e635"),
    400:   ("NEEDLES",      1441, "Thousand Needles",     "|cfffbbf24"),
    405:   ("DESOLACE",     1443, "Desolace",             "|cffe5a95c"),
    406:   ("STONETALON",   1442, "Stonetalon Mountains", "|cfff97316"),
    440:   ("TANARIS",      1446, "Tanaris",              "|cfffbbf24"),
    490:   ("UNGORO",       1449, "Un'Goro Crater",       "|cff22c55e"),
    493:   ("MOONGLADE",    1450, "Moonglade",            "|cff34d399"),
    616:   ("HYJAL",        2482, "Mount Hyjal",          "|cff4ade80"),
    618:   ("WINTERSPRING", 1452, "Winterspring",         "|cff67e8f9"),
    1377:  ("SILITHUS",     1451, "Silithus",             "|cfffbbf24"),
    1497:  ("UNDERCITY",    1458, "Undercity",            "|cffc084fc"),
    1519:  ("STORMWIND",    1453, "Stormwind City",       "|cff60a5fa"),
    1537:  ("IRONFORGE",    1455, "Ironforge",            "|cff60a5fa"),
    1637:  ("ORGRIMMAR",    1454, "Orgrimmar",            "|cfff87171"),
    1638:  ("THUNDERBLUFF", 1456, "Thunder Bluff",        "|cfffb923c"),
    1657:  ("DARNASSUS",    1457, "Darnassus",            "|cffc084fc"),
    16591: ("RIVERGLADES",  2548, "Riverglades",          "|cff38bdf8"),
    16593: ("ZEPHRAS",      2521, "Zephras Isle",         "|cff38bdf8"),
    16651: ("SHENDRALAS",   2652, "Shen'dralas",          "|cffc084fc"),
}

CLASS_BITS = {
    1: "WARRIOR", 2: "PALADIN", 4: "HUNTER", 8: "ROGUE",
    16: "PRIEST", 64: "SHAMAN", 128: "MAGE", 256: "WARLOCK", 1024: "DRUID",
}

ALL_DUNGEON_AREA_IDS = set()
for d in DUNGEONS:
    ALL_DUNGEON_AREA_IDS |= d[6]
ALL_DUNGEON_AREA_IDS |= {2100, 1417, 1477, 1584, 1583, 2057, 2017, 2557}


def decode_cbor(buf, pos=0):
    b = buf[pos]; pos += 1
    m = b >> 5; a = b & 31
    if a < 24: v = a
    elif a == 24: v = buf[pos]; pos += 1
    elif a == 25: v = int.from_bytes(buf[pos:pos+2], "big"); pos += 2
    elif a == 26: v = int.from_bytes(buf[pos:pos+4], "big"); pos += 4
    elif a == 27: v = int.from_bytes(buf[pos:pos+8], "big"); pos += 8
    else: v = a
    if m == 0: return v, pos
    if m == 1: return -1 - v, pos
    if m == 2: return buf[pos:pos+v], pos + v
    if m == 3: return buf[pos:pos+v].decode("utf-8", "replace"), pos + v
    if m == 4:
        arr = []
        for _ in range(v):
            x, pos = decode_cbor(buf, pos)
            arr.append(x)
        return arr, pos
    if m == 5:
        d = {}
        for _ in range(v):
            k, pos = decode_cbor(buf, pos)
            val, pos = decode_cbor(buf, pos)
            d[k] = val
        return d, pos
    if m == 6: return decode_cbor(buf, pos)
    if m == 7:
        if a == 20: return False, pos
        if a == 21: return True, pos
        if a == 22: return None, pos
        if a == 25: return struct.unpack(">e", buf[pos-2:pos])[0], pos
        if a == 26: return struct.unpack(">f", buf[pos-4:pos])[0], pos
        if a == 27: return struct.unpack(">d", buf[pos-8:pos])[0], pos
    return None, pos


def text(v):
    return v.decode("utf-8", "replace") if isinstance(v, bytes) else v


def lua_str(s):
    if s is None:
        return '""'
    if isinstance(s, bytes):
        s = s.decode("utf-8", "replace")
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\r", " ").replace("\n", " ")
    s = re.sub(r"\s+", " ", s).strip()
    return f'"{s}"'


def main():
    print("Loading QuestieDB_Forever.toc...")
    toc = open(TOC_PATH, "r", encoding="utf-8").read()
    by_key = {}
    for k, v in re.findall(r"^##\s*(X-[^:]+):\s*(.+)$", toc, re.M):
        by_key.setdefault(k, []).append(v.strip())

    cache = {}
    def rd(k):
        if k in cache:
            return cache[k]
        if k not in by_key:
            cache[k] = None
            return None
        raw = base64.b64decode("".join(by_key[k]))
        try:
            raw = zlib.decompress(raw)
        except Exception:
            try:
                raw = zlib.decompress(raw, -15)
            except Exception:
                pass
        val = decode_cbor(raw, 0)[0]
        cache[k] = val
        return val

    # Load areaId -> uiMapId fallback for subzones -> parent zone mapping
    ui_to_area = {}
    for aid, info in ZONE_META.items():
        ui_to_area[info[1]] = aid
    sub_to_parent = {}
    for line in open(AREA_TO_MAP_PATH, "r", encoding="utf-8"):
        m = re.match(r"\s*\[(\d+)\]\s*=\s*(\d+)", line)
        if m:
            aid, uimap = int(m.group(1)), int(m.group(2))
            if aid not in ZONE_META and uimap in ui_to_area:
                sub_to_parent[aid] = ui_to_area[uimap]

    def resolve_zone(area_id):
        if area_id in ZONE_META:
            return area_id
        return sub_to_parent.get(area_id)

    def first_spawn(spawns_dict, dg_zone_ids):
        if not isinstance(spawns_dict, dict):
            return None, None, None, False
        # Prefer outdoor zone spawn over dungeon spawn if available
        outdoor = None
        inside = False
        for aid, pts in spawns_dict.items():
            if not isinstance(pts, list) or not pts:
                continue
            if aid in dg_zone_ids or aid in ALL_DUNGEON_AREA_IDS:
                inside = True
                continue
            z = resolve_zone(aid)
            if z and isinstance(pts[0], list) and len(pts[0]) >= 2 and pts[0][0] > 0:
                outdoor = (z, round(float(pts[0][0]), 1), round(float(pts[0][1]), 1))
                break
        if outdoor:
            return outdoor[0], outdoor[1], outdoor[2], False
        if inside:
            return None, None, None, True
        return None, None, None, False

    def inside_lua(spawns, dg_zone_ids, dg_key, label):
        """Where-tuple for something inside a dungeon, which may be a different one (VanCleef's letter)."""
        areas = set(spawns) if isinstance(spawns, dict) else set()
        if areas and not (areas & dg_zone_ids):
            for other in DUNGEONS:
                if areas & other[6]:
                    return f"{{ Z.DG_{other[0].upper()}, nil, nil, {lua_str(label)}, {lua_str('Inside ' + other[1])} }}"
        return f"{{ Z.DG_{dg_key.upper()}, nil, nil, {lua_str(label)}, \"Inside dungeon\" }}"

    def resolve_endpoint(ep, dg_zone_ids, dg_key):
        """Return (where_tuple_lua, inside_bool, npc_faction, is_item_drop)."""
        # A quest started only by an object or item is stored as a map ({3: [items]}), not a list.
        if isinstance(ep, dict):
            ep = [ep.get(1), ep.get(2), ep.get(3)]
        if not isinstance(ep, list):
            return None, False, None, False
        # ep[0] = npc list, ep[1] = object list, ep[2] = item list
        npcs = ep[0] if len(ep) > 0 and isinstance(ep[0], list) else []
        objs = ep[1] if len(ep) > 1 and isinstance(ep[1], list) else []
        items = ep[2] if len(ep) > 2 and isinstance(ep[2], list) else []

        for nid in npcs:
            ns = rd(f"X-Npc-{nid}-S")
            sp = rd(f"X-Npc-{nid}-7")
            if isinstance(ns, dict):
                nname = ns.get(1, b"")
                if isinstance(nname, bytes): nname = nname.decode("utf-8", "replace")
                nfac = ns.get(13)
                if isinstance(nfac, bytes): nfac = nfac.decode("utf-8", "replace")
                z, x, y, inside = first_spawn(sp, dg_zone_ids)
                if z:
                    zk = ZONE_META[z][0]
                    return f"{{ Z.{zk}, {x}, {y}, {lua_str(nname)} }}", False, nfac, False
                if inside:
                    return inside_lua(sp, dg_zone_ids, dg_key, nname), True, nfac, False

        for oid in objs:
            os_d = rd(f"X-Object-{oid}-S")
            sp = rd(f"X-Object-{oid}-4")
            if isinstance(os_d, dict):
                oname = os_d.get(1, b"")
                if isinstance(oname, bytes): oname = oname.decode("utf-8", "replace")
                z, x, y, inside = first_spawn(sp, dg_zone_ids)
                if z:
                    zk = ZONE_META[z][0]
                    return f"{{ Z.{zk}, {x}, {y}, {lua_str(oname)} }}", False, None, False
                if inside:
                    return inside_lua(sp, dg_zone_ids, dg_key, oname), True, None, False

        for iid in items:
            is_d = rd(f"X-Item-{iid}-S")
            if isinstance(is_d, dict):
                iname = is_d.get(1, b"")
                if isinstance(iname, bytes): iname = iname.decode("utf-8", "replace")
                # Name the one creature or object it comes from, and where that is.
                label, word, spawns = iname, "Drop", None
                for kind, field, spawn_field in (("Npc", 2, 7), ("Object", 3, 4)):
                    src = rd(f"X-Item-{iid}-{field}")
                    if not (isinstance(src, list) and src):
                        continue
                    if kind == "Object":
                        word = "Find"
                    if len(src) == 1:
                        sname = text((rd(f"X-{kind}-{src[0]}-S") or {}).get(1))
                        if sname and sname != iname:
                            label = f"{iname} ({sname})"
                        spawns = rd(f"X-{kind}-{src[0]}-{spawn_field}")
                        z, x, y, _ = first_spawn(spawns, dg_zone_ids)
                        if z:
                            return f"{{ Z.{ZONE_META[z][0]}, {x}, {y}, {lua_str(word + ': ' + label)} }}", False, None, True
                    break
                return inside_lua(spawns, dg_zone_ids, dg_key, word + ": " + label), True, None, True

        return None, False, None, False

    def prereqs_of(qid):
        """Quests that must all be done first (field 12 = preQuestGroup, 13 = preQuestSingle)."""
        out = []
        for p in (rd(f"X-Quest-{qid}-12") or []):
            if isinstance(p, int) and p > 0 and p not in out:
                out.append(p)
        single = rd(f"X-Quest-{qid}-13")
        if not out and isinstance(single, list) and len(single) == 1 and isinstance(single[0], int):
            out.append(single[0])
        return out

    def objective_text(qid):
        raw = rd(f"X-Quest-{qid}-8")
        parts = raw if isinstance(raw, list) else [raw]
        todo = " ".join(t.strip() for t in map(text, parts) if isinstance(t, str) and t.strip())
        return todo[:217].rstrip() + "..." if len(todo) > 220 else todo

    def chain_steps(qid, listed, seen=None):
        """Prerequisites of qid that the dungeon doesn't list itself, earliest first."""
        seen = seen if seen is not None else set()
        steps = []
        for p in prereqs_of(qid):
            if p in listed or p in seen or not isinstance(rd(f"X-Quest-{p}-S"), dict):
                continue
            seen.add(p)
            steps += chain_steps(p, listed, seen) + [p]
        return steps

    # Index all quests by zoneOrSort
    by_zone = {}
    for k in by_key:
        m = re.match(r"X-Quest-(\d+)-S$", k)
        if not m:
            continue
        qid = int(m.group(1))
        if qid in EXCLUDE_QUESTS:
            continue
        s = rd(k)
        if not isinstance(s, dict):
            continue
        z = s.get(17)
        if z in ALL_DUNGEON_AREA_IDS:
            by_zone.setdefault(z, []).append((qid, s))

    out = []
    out.append("-- EZGG: verified Lv 13-60 Classic leveling + WoW: Forever custom dungeon quests.")
    out.append("-- Generated from QuestieDB WoW: Forever 1.60.1 (tools/gen-dungeons.py).")
    out.append("-- Registers all 12 Classic leveling dungeons + 9 Forever custom dungeons into FP.Dungeons.")
    out.append("local _, FP = ...")
    out.append("local D = FP.Dungeons")
    out.append("if not D then return end")
    out.append("")
    out.append("-- Zone metadata table (shared across all 21 generated dungeons)")
    out.append("local Z = {")
    for aid, (zkey, uimap, zname, zcol) in sorted(ZONE_META.items(), key=lambda x: x[1][0]):
        out.append(f'    {zkey:<14s} = {{ {aid:5d}, {uimap:4d}, {lua_str(zname)}, "{zcol}", "{zcol}" }},')
    for d in DUNGEONS:
        dk, dname, _, _, _, is_f, zids, *_ = d
        primary_zid = sorted(zids)[0]
        col = "|cff33f29e" if is_f else "|cff38bdf8"
        out.append(f'    DG_{dk.upper():<11s} = {{ {primary_zid:5d}, nil, {lua_str(dname)}, "{col}", "{col}" }},')
    out.append("}")
    out.append("")
    out.append("-- Ensure every dungeon zone exists in FP.ZONES for standalone waypoints without QuestieDB")
    out.append("FP.ZONES = FP.ZONES or {}")
    out.append("for _, z in pairs(Z) do")
    out.append("    if z[1] and z[2] and not FP.ZONES[z[1]] then FP.ZONES[z[1]] = { z[2], z[3] } end")
    out.append("end")
    out.append("")
    out.append("local EXTRA_DUNGEONS = {")

    total_quests = 0
    for d in DUNGEONS:
        dk, dname, lvls, min_l, max_l, is_f, zids, ent_area, ent_x, ent_y, ent_note, ent_sub = d
        ent_zk = ZONE_META[ent_area][0]
        raw_quests = []
        seen_qids = set()
        for zid in zids:
            for qid, s in by_zone.get(zid, []):
                if qid not in seen_qids:
                    seen_qids.add(qid)
                    raw_quests.append((qid, s))

        # Sort by quest level, then ID
        raw_quests.sort(key=lambda x: (x[1].get(5) or 0, x[0]))

        out.append("    {")
        out.append(f'        key = "{dk}",')
        out.append(f"        name = {lua_str(dname)},")
        out.append(f'        levels = "{lvls}",')
        out.append(f"        minLevel = {min_l}, maxLevel = {max_l},")
        if is_f:
            out.append("        forever = true,")
        out.append(f'        where = {{ Z.{ent_zk}, {ent_x}, {ent_y}, {lua_str(ent_note)}, {lua_str(ent_sub)} }},')
        out.append("        quests = {")

        q_count = 0
        for qid, s in raw_quests:
            title = s.get(1, b"")
            if isinstance(title, bytes):
                title = title.decode("utf-8", "replace")
            if not title or title.startswith("[") or "DEPRECATED" in title.upper() or "<TEST>" in title.upper() or "UNUSED" in title.upper():
                continue

            req_lvl = int(s.get(4) or 0)
            q_lvl = int(s.get(5) or req_lvl or min_l)
            races = s.get(6)
            cls_mask = s.get(7)

            # Determine faction from race bitmask (Alliance bits 1|4|8|64=77, Horde bits 2|16|32|128=178)
            faction = "Shared"
            if isinstance(races, int) and races > 0:
                is_a = (races & 77) != 0
                is_h = (races & 178) != 0
                if is_a and not is_h:
                    faction = "Alliance"
                elif is_h and not is_a:
                    faction = "Horde"

            cls_name = None
            if isinstance(cls_mask, int) and cls_mask in CLASS_BITS:
                cls_name = CLASS_BITS[cls_mask]

            started_by = rd(f"X-Quest-{qid}-2")
            finished_by = rd(f"X-Quest-{qid}-3")
            where_lua, inside, npc_fac, is_drop = resolve_endpoint(started_by, zids, dk)
            turnin_lua, _, ti_fac, _ = resolve_endpoint(finished_by, zids, dk)

            # Cross-check faction from starter/turn-in NPC or capital city when quest race bitmask was unset
            if faction == "Shared":
                eff_fac = npc_fac if npc_fac in ("A", "H") else (ti_fac if ti_fac in ("A", "H") else None)
                if eff_fac == "A":
                    faction = "Alliance"
                elif eff_fac == "H":
                    faction = "Horde"
                else:
                    loc_blob = (where_lua or "") + " " + (turnin_lua or "")
                    if dk in ("thanes", "stockade") or any(z in loc_blob for z in ("Z.IRONFORGE", "Z.STORMWIND", "Z.DARNASSUS")):
                        faction = "Alliance"
                    elif dk == "rfc" or any(z in loc_blob for z in ("Z.ORGRIMMAR", "Z.UNDERCITY", "Z.THUNDERBLUFF")):
                        faction = "Horde"

            if not where_lua:
                where_lua = f'{{ Z.DG_{dk.upper()}, nil, nil, "Inside {dname}", "Inside dungeon" }}'
                inside = True

            prereqs = prereqs_of(qid)
            steps = chain_steps(qid, seen_qids)
            todo = objective_text(qid) or f"Complete {title} in {dname}."

            fields = [
                f"id = {qid}",
                f"title = {lua_str(title)}",
                f"level = {req_lvl if req_lvl > 0 else q_lvl}",
                f"qLevel = {q_lvl}",
                f'faction = "{faction}"',
            ]
            if cls_name:
                fields.append(f'class = "{cls_name}"')
            if inside:
                fields.append("inside = true")
            if is_drop:
                fields.append("dropStarter = true")
            if prereqs:
                fields.append("pre = { " + ", ".join(str(x) for x in prereqs) + " }")

            out.append("            {")
            out.append("                " + ", ".join(fields) + ",")
            out.append(f"                where = {where_lua},")
            if turnin_lua and turnin_lua != where_lua:
                out.append(f"                turnin = {turnin_lua},")
            if steps:
                out.append("                preSteps = {")
                for sid in steps:
                    st = rd(f"X-Quest-{sid}-S")
                    s_where, s_inside, _, _ = resolve_endpoint(rd(f"X-Quest-{sid}-2"), zids, dk)
                    s_turnin, _, _, _ = resolve_endpoint(rd(f"X-Quest-{sid}-3"), zids, dk)
                    head = [f"id = {sid}", f"title = {lua_str(text(st.get(1)))}", f"level = {int(st.get(4) or st.get(5) or 1)}"]
                    # Only what this list can't show by order: a step that waits on a quest the dungeon lists.
                    waits = [str(p) for p in prereqs_of(sid) if p in seen_qids]
                    if s_inside:
                        head.append("inside = true")
                    if waits:
                        head.append("pre = { " + ", ".join(waits) + " }")
                    out.append("                    {")
                    out.append("                        " + ", ".join(head) + ",")
                    if s_where:
                        out.append(f"                        where = {s_where},")
                    if s_turnin and s_turnin != s_where:
                        out.append(f"                        turnin = {s_turnin},")
                    out.append(f"                        todo = {lua_str(objective_text(sid) or text(st.get(1)))},")
                    out.append("                    },")
                out.append("                },")
            out.append(f"                todo = {lua_str(todo)},")
            out.append("            },")
            q_count += 1
            total_quests += 1

        out.append("        },")
        out.append("    },")
        print(f"  {dname:28s} ({'Forever' if is_f else 'Classic'}): {q_count} quests")

    out.append("}")
    out.append("")
    out.append("-- Merge into FP.Dungeons.LIST in clean level order (Lv 13 -> Lv 60),")
    out.append("-- preserving all 7 hand-crafted endgame dungeons from Dungeons.lua!")
    out.append("local byKey = {}")
    out.append("for _, dg in ipairs(D.LIST) do byKey[dg.key] = dg end")
    out.append("for _, dg in ipairs(EXTRA_DUNGEONS) do")
    out.append("    if not byKey[dg.key] then")
    out.append("        D.LIST[#D.LIST + 1] = dg")
    out.append("        byKey[dg.key] = dg")
    out.append("    end")
    out.append("end")
    out.append("")
    out.append("local function parseMinLvl(dg)")
    out.append("    if dg.minLevel then return dg.minLevel end")
    out.append('    local a = tostring(dg.levels or "50"):match("(%d+)")')
    out.append("    return tonumber(a) or 50")
    out.append("end")
    out.append("table.sort(D.LIST, function(a, b)")
    out.append("    local la, lb = parseMinLvl(a), parseMinLvl(b)")
    out.append("    if la ~= lb then return la < lb end")
    out.append("    return (a.name or '') < (b.name or '')")
    out.append("end)")
    out.append("")

    with open(OUT_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))
    print(f"Wrote {OUT_PATH} ({len(DUNGEONS)} dungeons, {total_quests} verified quests!)")


if __name__ == "__main__":
    main()
