"""
EZGG Visual UI Renderer
Converts ui-sim.lua JSON frame snapshots into pixel-accurate HTML + PNG previews
using Microsoft Edge headless so UI layout, text wrapping, colors, and overflow
can be visually inspected offline without launching WoW!

Usage:
    python EZGG/tools/render-preview.py EZGG/dist/previews/ui-dump.json EZGG/dist/previews
"""
import base64
import html
import io
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from PIL import Image

LOGO_PATH = Path(__file__).resolve().parent.parent / "docs" / "logo-256.png"
MEDIA_DIR = Path(__file__).resolve().parent.parent / "addon" / "EZGG" / "Media"
_TEX_CACHE = {}


def resolve_wow_texture(tex_path: str, tc=None):
    """Convert real EZGG/Media/*.tga files to base64 PNG data URIs (supporting sprite-sheet SetTexCoord crops!)."""
    if not tex_path:
        return None
    norm = tex_path.replace("\\", "/")
    m = re.search(r"EZGG/Media/([^/]+)$", norm, re.I)
    if not m:
        return None
    fname = m.group(1)
    u1, u2, v1, v2 = (tc if (tc and len(tc) == 4) else (0, 1, 0, 1))
    is_crop = (abs(u2 - u1) < 0.99 or abs(v2 - v1) < 0.99)
    cache_key = (fname, round(min(u1, u2), 4), round(max(u1, u2), 4), round(min(v1, v2), 4), round(max(v1, v2), 4)) if is_crop else fname
    if cache_key in _TEX_CACHE:
        return _TEX_CACHE[cache_key]
    fp = MEDIA_DIR / fname
    if not fp.exists():
        return None
    im = Image.open(fp).convert("RGBA")
    if is_crop:
        iw, ih = im.size
        im = im.crop((
            int(round(min(u1, u2) * iw)),
            int(round(min(v1, v2) * ih)),
            int(round(max(u1, u2) * iw)),
            int(round(max(v1, v2) * ih)),
        ))
    buf = io.BytesIO()
    im.save(buf, format="PNG")
    uri = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode("ascii")
    _TEX_CACHE[cache_key] = uri
    return uri

EDGE_CANDIDATES = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
]


def find_edge():
    for p in EDGE_CANDIDATES:
        if os.path.exists(p):
            return p
    return "msedge"


def wow_text_to_html(text: str) -> str:
    """Convert WoW |cffRRGGBB...|r color codes & |T...|t icon tags to HTML."""
    # Tokenize formatting tags
    token_re = re.compile(r"(\|c([0-9a-fA-F]{2})([0-9a-fA-F]{6})|\|r|\|T([^|]+)\|t|\n)")
    out = []
    pos = 0
    open_spans = 0
    for m in token_re.finditer(text):
        if m.start() > pos:
            out.append(html.escape(text[pos : m.start()]))
        tok = m.group(1)
        if tok == "\n":
            out.append("<br>")
        elif tok == "|r":
            if open_spans > 0:
                out.append("</span>")
                open_spans -= 1
        elif tok.startswith("|c"):
            rgb = m.group(3)
            out.append(f'<span style="color:#{rgb}">')
            open_spans += 1
        elif tok.startswith("|T"):
            # Render crisp mini icon pill (or real EZGG logo!)
            spec = m.group(4) or ""
            size_m = re.search(r":(\d+)", spec)
            sz = int(size_m.group(1)) if size_m else 13
            sz = max(10, min(sz, 22))
            if "EZGGLogo" in spec and LOGO_PATH.exists():
                uri = LOGO_PATH.as_uri()
                out.append(
                    f'<img src="{uri}" style="width:{sz}px;height:{sz}px;'
                    f'vertical-align:-2px;border-radius:3px;display:inline-block">'
                )
            else:
                out.append(
                    f'<span style="display:inline-block;width:{sz}px;height:{sz}px;'
                    f'vertical-align:-2px;border-radius:3px;'
                    f'background:linear-gradient(135deg,#2a3b52,#162030);'
                    f'border:1px solid #3d5672;"></span>'
                )
        pos = m.end()
    if pos < len(text):
        out.append(html.escape(text[pos:]))
    while open_spans > 0:
        out.append("</span>")
        open_spans -= 1
    return "".join(out)


def rgba_str(col, alpha_mul=1.0):
    if not col:
        return "transparent"
    r = int(round(max(0, min(1, col[0])) * 255))
    g = int(round(max(0, min(1, col[1])) * 255))
    b = int(round(max(0, min(1, col[2])) * 255))
    a = (col[3] if len(col) > 3 else 1.0) * alpha_mul
    return f"rgba({r},{g},{b},{a:.3f})"


def render_snapshot_html(snap: dict) -> str:
    w = int(round(snap["width"]))
    h = int(round(snap["height"]))
    pad_x = 24
    pad_top = 52   # Room for docked 30px Hub bar + overlapping 52px crest medallion!
    pad_bot = 24

    # Group nodes by clip rect so ScrollFrame contents clip cleanly!
    unclipped = []
    clips = {}
    clip_order = []

    for idx, n in enumerate(snap["nodes"]):
        c = n.get("clip")
        if c:
            ck = (round(c["x"]), round(c["y"]), round(c["w"]), round(c["h"]), int(c.get("z", 45)))
            if ck not in clips:
                clips[ck] = []
                clip_order.append(ck)
            clips[ck].append((n.get("z", 0), idx, n))
        else:
            unclipped.append((n.get("z", 0), idx, n))

    def emit_node(n, off_x=0, off_y=0):
        x = n["x"] - off_x
        y = n["y"] - off_y
        nw = n["w"]
        nh = n["h"]
        alpha = n.get("alpha", 1.0)
        z = n.get("z", 1)

        if n["kind"] == "rect":
            tex = n.get("tex") or ""
            tc = n.get("tc") or [0, 1, 0, 1]
            real_uri = resolve_wow_texture(tex, tc)
            if real_uri:
                sx = -1 if tc[0] > tc[1] else 1
                sy = -1 if tc[2] > tc[3] else 1
                rot = n.get("rot") or 0
                tfs = []
                if sx != 1 or sy != 1:
                    tfs.append(f"scale({sx},{sy})")
                if abs(rot) > 0.001:
                    # WoW SetRotation is CCW; CSS rotate() is CW -> negate radians!
                    tfs.append(f"rotate({-rot:.4f}rad)")
                tf = f"transform:{' '.join(tfs)};" if tfs else ""
                vc = n.get("vc")
                flt = ""
                if vc and (vc[0] < 0.99 or vc[1] < 0.99 or vc[2] < 0.99):
                    # Approximate bright emerald/gold tint on white-core arrow.tga
                    if vc[1] > 0.8 and vc[0] < 0.5:
                        flt = "filter:drop-shadow(0 0 6px rgba(51,242,158,0.75)) sepia(1) saturate(4.5) hue-rotate(105deg) brightness(1.05);"
                return (
                    f'<img src="{real_uri}" style="position:absolute;'
                    f'left:{x:.1f}px;top:{y:.1f}px;width:{nw:.1f}px;height:{nh:.1f}px;'
                    f'opacity:{alpha:.3f};z-index:{z};{tf}{flt}pointer-events:none;">'
                )
            if "EZGGLogo" in tex and LOGO_PATH.exists():
                return (
                    f'<img src="{LOGO_PATH.as_uri()}" style="position:absolute;'
                    f'left:{x:.1f}px;top:{y:.1f}px;width:{nw:.1f}px;height:{nh:.1f}px;'
                    f'opacity:{alpha:.3f};z-index:{z};border-radius:4px;">'
                )
            bg = rgba_str(n.get("color"), alpha)
            if tex and not n.get("color"):
                bg = "linear-gradient(135deg,rgba(45,62,84,0.85),rgba(22,30,44,0.92))"
            return (
                f'<div style="position:absolute;left:{x:.1f}px;top:{y:.1f}px;'
                f'width:{nw:.1f}px;height:{nh:.1f}px;background:{bg};z-index:{z};"></div>'
            )
        elif n["kind"] == "text":
            col = rgba_str(n.get("color") or [0.94, 0.95, 0.98, 1], alpha)
            fs = n.get("fontSize", 12)
            align = (n.get("justifyH") or "LEFT").lower()
            wrap = "normal" if n.get("wordWrap", True) else "nowrap"
            ov = "visible" if n.get("wordWrap", True) else "hidden"
            body = wow_text_to_html(n.get("text", ""))
            # Center vertically for single-line button labels (justifyH center & short height)
            lh = f"{nh:.1f}px" if (align == "center" and "\n" not in n.get("text", "") and nh <= 34) else "1.28"
            return (
                f'<div style="position:absolute;left:{x:.1f}px;top:{y:.1f}px;'
                f'width:{max(nw, 1):.1f}px;min-height:{nh:.1f}px;color:{col};'
                f'font-size:{fs:.1f}px;line-height:{lh};text-align:{align};'
                f'white-space:{wrap};overflow:{ov};text-overflow:ellipsis;'
                f'text-shadow:1px 1px 1px rgba(0,0,0,0.85);z-index:{z};">{body}</div>'
            )
        return ""

    parts = []
    for _, _, n in sorted(unclipped, key=lambda t: (t[0], t[1])):
        parts.append(emit_node(n))

    for ck in clip_order:
        cx, cy, cw, ch, cz = ck
        inner = []
        for _, _, n in sorted(clips[ck], key=lambda t: (t[0], t[1])):
            inner.append(emit_node(n, cx, cy))
        parts.append(
            f'<div style="position:absolute;left:{cx}px;top:{cy}px;width:{cw}px;height:{ch}px;'
            f'overflow:hidden;z-index:{cz};">{"".join(inner)}</div>'
        )

    return f"""<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
  * {{ box-sizing: border-box; margin: 0; padding: 0; }}
  body {{
    width: {w + pad_x * 2}px;
    height: {h + pad_top + pad_bot}px;
    overflow: hidden;
    background: radial-gradient(circle at 25% 20%, #1d2838 0%, #0b0f17 75%);
    font-family: "Segoe UI", "Trebuchet MS", Arial, sans-serif;
    padding: {pad_top}px {pad_x}px {pad_bot}px {pad_x}px;
  }}
  .win {{
    position: relative;
    width: {w}px;
    height: {h}px;
    box-shadow: 0 14px 36px rgba(0,0,0,0.72);
  }}
</style>
</head>
<body>
  <div class="win">{"".join(parts)}</div>
</body>
</html>"""


def main():
    json_path = Path(sys.argv[1])
    out_dir = Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)

    data = json.loads(json_path.read_text(encoding="utf-8"))
    edge = find_edge()
    pad = 18

    for snap in data.get("snapshots", []):
        key = snap["key"]
        w = int(round(snap["width"])) + 48
        h = int(round(snap["height"])) + 76
        html_file = out_dir / f"{key}.html"
        png_file = out_dir / f"{key}.png"
        html_file.write_text(render_snapshot_html(snap), encoding="utf-8")

        cmd = [
            edge,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            f"--window-size={w},{h}",
            f"--screenshot={png_file.resolve()}",
            html_file.resolve().as_uri(),
        ]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print(f"Rendered {png_file} ({w}x{h})")


if __name__ == "__main__":
    main()
