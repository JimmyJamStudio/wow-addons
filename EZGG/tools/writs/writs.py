"""Build the Craftsman's Writ table from QuestieDB's Forever data.

Usage: python writs.py <qdb.json> <zones.lua> <crafted.tsv> <out.json>
"""
import json, re, sys

qdb, zones_lua, crafted_tsv, outp = sys.argv[1:5]
d = json.load(open(qdb, encoding="utf-8"))

zone = {}
for m in re.finditer(r"^\s*([A-Z0-9_]+)\s*=\s*(\d+),", open(zones_lua, encoding="utf-8").read(), re.M):
    zone.setdefault(int(m.group(2)), m.group(1).replace("_", " ").title().replace("'S", "'s"))

crafted = {}
for line in open(crafted_tsv, encoding="utf-8"):
    item, prof, rid, name, req, orange = line.rstrip("\n").split("\t")
    crafted.setdefault(int(item), []).append(
        {"prof": int(prof), "recipe": int(rid), "recipeName": name, "learnSkill": req})
PROF = {164: "Blacksmithing", 165: "Leatherworking", 171: "Alchemy", 185: "Cooking",
        197: "Tailoring", 202: "Engineering", 333: "Enchanting", 129: "First Aid"}
TIER = {75: "Journeyman", 125: "Expert", 200: "Artisan"}

def item_name(i):
    return d["items"].get(str(i), {}).get("1")

def npc(nid):
    n = d["npcs"].get(str(nid), {})
    spawns = []
    for area, pts in (n.get("7") or {}).items():
        for p in pts or []:
            if p and len(p) >= 2:
                spawns.append({"area": int(area), "zone": zone.get(int(area), "area " + area),
                               "x": round(p[0], 1), "y": round(p[1], 1)})
    return {"id": nid, "name": n.get("1"), "title": n.get("14"), "spawns": spawns}

def objinfo(oid):
    o = d.get("objects", {}).get(str(oid), {})
    spawns = [{"area": int(a), "zone": zone.get(int(a), "area " + a), "x": round(p[0], 1), "y": round(p[1], 1)}
              for a, pts in (o.get("4") or {}).items() for p in (pts or []) if p and len(p) >= 2]
    return {"id": oid, "object": True, "name": o.get("1"), "spawns": spawns}

def ids(field):
    """questgivers: [npcs, objects, items] (any may be null)"""
    out = {"npcs": [], "objects": [], "items": []}
    if isinstance(field, dict):
        field = [field.get("1"), field.get("2"), field.get("3")]
    for key, part in zip(("npcs", "objects", "items"), field or []):
        out[key] = part or []
    return out

writs, sealed = [], []
for k, it in d["items"].items():
    name = str(it.get("1", ""))
    if name.startswith("Sealed") and "Writ" in name:
        sealed.append({"item": int(k), "name": name})
    if not name.startswith("Craftsman's Writ:"):
        continue
    qid = it.get("5")
    q = d["quests"].get(str(qid), {})
    obj = q.get("10") or {}
    items = obj.get("3") if isinstance(obj, dict) else (obj[2] if isinstance(obj, list) and len(obj) > 2 else None)
    need = [o[0] for o in (items or []) if o and o[0] != int(k)]
    rep = [r for r in (q.get("26") or [])]
    amount = rep[0][1] if rep else None
    fin = ids(q.get("3"))
    w = {
        "writItem": int(k), "writ": name, "quest": qid, "questName": q.get("1"),
        "tier": TIER.get(amount, str(amount)), "reputation": amount,
        "repFactions": [r[0] for r in rep],
        "minLevel": it.get("10"),
        "zoneOrSort": q.get("17"), "questZone": zone.get(q.get("17")),
        "needs": [{"item": i, "name": item_name(i),
                   "craftedBy": [dict(c, profName=PROF.get(c["prof"], str(c["prof"]))) for c in crafted.get(i, [])]}
                  for i in need],
        "customers": [npc(n) for n in fin["npcs"]] + [objinfo(o) for o in fin["objects"]],
    }
    writs.append(w)

writs.sort(key=lambda w: (["Journeyman", "Expert", "Artisan"].index(w["tier"]) if w["tier"] in TIER.values() else 9, w["writ"]))
json.dump({"source": "QuestieDB Forever data (QuestieDB_Forever.toc)", "sealed": sorted(sealed, key=lambda s: s["item"]),
           "writs": writs}, open(outp, "w", encoding="utf-8"), indent=1, ensure_ascii=False)

from collections import Counter
print("writs", len(writs), Counter(w["tier"] for w in writs))
print("no customer:", [w["writ"] for w in writs if not w["customers"]])
print("customer without spawns:", sum(1 for w in writs if w["customers"] and not any(c["spawns"] for c in w["customers"])))
print("needs not craftable in data:", [w["writ"] for w in writs if not any(n["craftedBy"] for n in w["needs"])])
print("multi-need:", [w["writ"] for w in writs if len(w["needs"]) != 1])
