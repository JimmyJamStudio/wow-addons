"""
Convert bespoke EZGG UI art + chunky 3D-beveled forged-iron frame/button textures
into WoW-native power-of-2 32-bit uncompressed RGBA .tga files in EZGG/addon/EZGG/Media/.

Usage:
    python EZGG/tools/build-media.py
"""
from collections import deque
from pathlib import Path
import math
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

BRAIN_DIR = Path(r"C:\Users\caldw\.gemini\antigravity\brain\bf408e13-bdca-48e3-8acf-116ad20a563f")
MEDIA_DIR = Path(__file__).resolve().parent.parent / "addon" / "EZGG" / "Media"
MEDIA_DIR.mkdir(parents=True, exist_ok=True)

SOURCES = {
    "concept2":    BRAIN_DIR / "ezgg_concept2_emerald_forged_warcraft_1796882623709.jpg",
    "medallion":   BRAIN_DIR / "ezgg_medallion_icon_1796883634529.jpg",
    "corner":      BRAIN_DIR / "wow_emerald_corner_ornament_1796883638082.jpg",
    "bg_dungeons": BRAIN_DIR / "blackrock_dungeon_backdrop_1796883633389.jpg",
    "bg_azeroth":  BRAIN_DIR / "azeroth_midnight_valley_backdrop_1796883636470.jpg",
    "bg_secrets":  BRAIN_DIR / "secrets_hyjal_glade_backdrop_1796883645543.jpg",
    "bg_crafting": BRAIN_DIR / "dwarven_forge_alchemy_backdrop_1796883649477.jpg",
}


def save_tga(img: Image.Image, name: str):
    out = MEDIA_DIR / name
    img.convert("RGBA").save(out, format="TGA", compression=None)
    print(f"  wrote {out.name:<22} {img.size[0]}x{img.size[1]}  ({out.stat().st_size // 1024} KB)")


def build_medallion(src_path: Path):
    """Crop the circular EZ GG crest tightly with crisp metallic bevel + subtle outer drop shadow."""
    im = Image.open(src_path).convert("RGBA")
    gray = im.convert("L")
    bbox = gray.point(lambda p: 255 if p > 18 else 0).getbbox()
    if bbox:
        x0, y0, x1, y1 = bbox
        cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
        half = max(x1 - x0, y1 - y0) / 2.0
        im = im.crop((int(cx - half), int(cy - half), int(cx + half), int(cy + half)))

    # Boost contrast & emerald punch slightly so it reads super boldly at 72x72
    im = ImageEnhance.Contrast(im).enhance(1.10)
    im = ImageEnhance.Brightness(im).enhance(1.06)

    im = im.resize((464, 464), Image.LANCZOS)
    circ = Image.new("L", (464, 464), 0)
    ImageDraw.Draw(circ).ellipse((3, 3, 460, 460), fill=255)
    circ = circ.filter(ImageFilter.GaussianBlur(radius=1.2))
    im.putalpha(circ)

    # Composite onto 512x512 with a crisp dark drop-shadow so it floats proudly over the frame
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse((24, 30, 488, 494), fill=(0, 0, 0, 210))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=14))
    canvas = Image.alpha_composite(canvas, shadow)
    canvas.alpha_composite(im, (24, 20))

    save_tga(canvas.resize((128, 128), Image.LANCZOS), "medallion.tga")


def build_corner(concept2_path: Path):
    """Extract the EXACT Concept-2 antique-bronze & faceted emerald-gem corner cap with supersampled alpha mask."""
    im = Image.open(concept2_path).convert("RGBA")
    # Crop 104x104 bottom-right corner anchored flush to outer edges (1179, 710) and mirror to top-left (0,0)!
    crop = im.crop((1075, 606, 1179, 710)).transpose(Image.FLIP_LEFT_RIGHT).transpose(Image.FLIP_TOP_BOTTOM)
    crop = ImageEnhance.Contrast(crop).enhance(1.08)
    crop = ImageEnhance.Sharpness(crop).enhance(1.18)

    # Supersample 4x (416x416) for razor-smooth anti-aliased silhouette tracing the exact Concept 2 bronze edge
    S = 416
    hi = crop.resize((S, S), Image.LANCZOS)
    poly_104 = [
        (0, 0), (93, 0), (76, 18), (41, 18), (35, 20), (31, 25), (33, 32),
        (25, 31), (20, 36), (19, 43), (19, 75), (0, 96),
    ]
    poly = [(x * 4, y * 4) for (x, y) in poly_104]
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=1.4))
    hi.putalpha(mask)

    # Add a crisp dark drop-shadow along the inner overhang so the bronze bracket pops with 3D depth
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).polygon([(x + 4, y + 6) for (x, y) in poly], fill=(0, 0, 0, 175))
    sh = sh.filter(ImageFilter.GaussianBlur(radius=6))
    # Keep shadow strictly inside top/left outer bounds so outer border edges remain razor-flush!
    canvas = Image.alpha_composite(canvas, sh)
    canvas = Image.alpha_composite(canvas, hi)

    save_tga(canvas.resize((128, 128), Image.LANCZOS), "corner-forged.tga")


def build_filigree_bar(concept2_path: Path):
    """Extract the EXACT Concept-2 swirling emerald-teal filigree flourish from the right side of the Hub bar."""
    im = Image.open(concept2_path).convert("RGBA")
    # Crop inside the Hub bar just left of the top-right corner cap: x=972..1160, y=120..158
    strip = im.crop((972, 120, 1160, 158)).resize((256, 64), Image.LANCZOS)
    strip = ImageEnhance.Brightness(strip).enhance(1.12)
    strip = ImageEnhance.Color(strip).enhance(1.22)
    w, h = strip.size
    px = strip.load()
    alpha = Image.new("L", (w, h), 0)
    apx = alpha.load()
    for y in range(h):
        ny = y / float(h - 1)
        vf = min(1.0, ny / 0.14) * min(1.0, (1.0 - ny) / 0.14)
        for x in range(w):
            nx = x / float(w - 1)  # 0 left -> 1 right
            hf = min(1.0, max(0.0, (nx - 0.05) / 0.55)) ** 1.2
            r, g, b, _ = px[x, y]
            # Emphasize the glowing emerald-teal scroll lines while letting dark obsidian fade transparent
            em = max(0, (g - r) * 1.6 + (g - 28) * 1.1)
            a = min(235, int((em * 2.2 + 28) * hf * vf))
            apx[x, y] = max(0, min(255, a))
    strip.putalpha(alpha)
    save_tga(strip, "filigree-bar.tga")


def build_backdrop(src_path: Path, out_name: str, brightness=1.12, max_alpha=0.76):
    """Resize to 512x256 and bake a smooth vignette strongest in the upper-right like Concept 2."""
    im = Image.open(src_path).convert("RGBA")
    im = im.resize((512, 256), Image.LANCZOS)
    im = ImageEnhance.Brightness(im).enhance(brightness)
    im = ImageEnhance.Contrast(im).enhance(1.10)
    im = ImageEnhance.Color(im).enhance(1.15)

    w, h = im.size
    alpha = Image.new("L", (w, h), 0)
    apx = alpha.load()
    for y in range(h):
        ny = y / float(h - 1)  # 0 top -> 1 bottom
        v_fade = max(0.0, 1.0 - max(0.0, (ny - 0.18) / 0.82) ** 1.35)
        top_soft = min(1.0, ny / 0.04) if ny < 0.04 else 1.0
        for x in range(w):
            nx = x / float(w - 1)  # 0 left -> 1 right
            h_fade = min(1.0, max(0.22, (nx - 0.04) / 0.45))
            r_soft = min(1.0, (1.0 - nx) / 0.03) if nx > 0.97 else 1.0
            a = max_alpha * v_fade * h_fade * top_soft * r_soft
            apx[x, y] = int(max(0, min(255, round(a * 255))))

    im.putalpha(alpha)
    save_tga(im, out_name)


def build_forged_borders():
    """Exact Concept-2 double-beveled warm antique bronze & brushed silver-iron frame strips (12px)."""
    # Directly sampled from Concept 2 (y=106..119):
    #   outer dark edge -> cool brushed silver ridge -> recessed iron groove ->
    #   WARM ANTIQUE GOLD-BRONZE inner molding -> dark shadow lip -> soft inner drop shadow
    profile = [
        (22,  26,  28, 255),
        (98,  104, 108, 255),
        (140, 146, 146, 255),
        (74,  78,  78, 255),
        (42,  42,  37, 255),
        (78,  71,  56, 255),
        (128, 118, 94, 255),
        (114, 104, 82, 255),
        (68,  63,  50, 255),
        (22,  21,  14, 255),
        (46,  52,  52, 235),
        (14,  18,  21, 215),
    ]
    bh = Image.new("RGBA", (128, 16), (0, 0, 0, 0))
    px = bh.load()
    for y in range(16):
        for x in range(128):
            if y < len(profile):
                r, g, b, a = profile[y]
                grain = int(5 * math.sin(x * 0.25) + 3 * math.cos(x * 0.63))
                if 1 <= y <= 8:
                    r = max(0, min(255, r + grain))
                    g = max(0, min(255, g + grain))
                    b = max(0, min(255, b + grain))
                px[x, y] = (r, g, b, a)
            else:
                fa = int(85 * (1.0 - (y - len(profile)) / 4.0))
                px[x, y] = (0, 0, 0, max(0, fa))
    save_tga(bh, "border-h.tga")

    bv = bh.transpose(Image.ROTATE_270)
    save_tga(bv, "border-v.tga")


def build_forged_buttons():
    """Chunky 3D-beveled forged obsidian & glowing emerald button textures (128x32)."""
    def make_btn(out_name, top_col, bot_col, rim_hi, rim_lo, glow_rgb=None):
        im = Image.new("RGBA", (128, 32), (0, 0, 0, 0))
        px = im.load()
        for y in range(32):
            ny = y / 31.0
            for x in range(128):
                # Outer dark frame (1px)
                if x == 0 or x == 127 or y == 0 or y == 31:
                    px[x, y] = (10, 14, 18, 250)
                # Outer metallic bevel (y=1 top bright, y=30 bottom dark, x=1/126 sides)
                elif y == 1:
                    px[x, y] = rim_hi
                elif y == 30:
                    px[x, y] = rim_lo
                elif x == 1 or x == 126:
                    px[x, y] = (
                        int(rim_hi[0] * (1 - ny) + rim_lo[0] * ny),
                        int(rim_hi[1] * (1 - ny) + rim_lo[1] * ny),
                        int(rim_hi[2] * (1 - ny) + rim_lo[2] * ny),
                        245,
                    )
                # Inner recessed bevel line (y=2 / y=29 / x=2 / x=125)
                elif y == 2 or y == 29 or x == 2 or x == 125:
                    px[x, y] = (16, 22, 28, 220)
                else:
                    # Smooth vertical metallic gradient body + subtle center sheen
                    t = (y - 3) / 25.0
                    hi = max(0.0, 1.0 - abs(t - 0.18) / 0.35) * 0.25
                    r = top_col[0] * (1 - t) + bot_col[0] * t + 38 * hi
                    g = top_col[1] * (1 - t) + bot_col[1] * t + 44 * hi
                    b = top_col[2] * (1 - t) + bot_col[2] * t + 48 * hi
                    if glow_rgb:
                        nx = (x - 63.5) / 63.5
                        rad = max(0.0, 1.0 - nx * nx) * max(0.0, 1.0 - abs(t - 0.5) * 1.6)
                        r += glow_rgb[0] * 0.24 * rad
                        g += glow_rgb[1] * 0.24 * rad
                        b += glow_rgb[2] * 0.24 * rad
                    px[x, y] = (int(min(255, r)), int(min(255, g)), int(min(255, b)), 245)
        save_tga(im, out_name)

    make_btn(
        "btn-normal.tga",
        top_col=(42, 50, 62), bot_col=(20, 24, 32),
        rim_hi=(112, 130, 144, 245), rim_lo=(24, 30, 38, 245),
    )
    make_btn(
        "btn-primary.tga",
        top_col=(24, 92, 68), bot_col=(12, 46, 36),
        rim_hi=(78, 245, 174, 255), rim_lo=(20, 96, 68, 250),
        glow_rgb=(51, 242, 158),
    )
    make_btn(
        "btn-warn.tga",
        top_col=(106, 62, 22), bot_col=(54, 30, 12),
        rim_hi=(255, 186, 82, 255), rim_lo=(110, 62, 20, 250),
        glow_rgb=(255, 170, 60),
    )


def build_procedural():
    # 1. header-sheen.tga (64x64): rich dark forged steel header bar with specular top lip
    hs = Image.new("RGBA", (64, 64))
    px = hs.load()
    for y in range(64):
        t = y / 63.0
        v = 1.0 - 0.55 * (t ** 0.8)
        r, g, b = int(38 * v), int(46 * v), int(56 * v)
        if y == 0:
            r, g, b = 96, 122, 134
        elif y == 1:
            r, g, b = 54, 68, 80
        elif y == 63:
            r, g, b = 12, 16, 22
        for x in range(64):
            px[x, y] = (r, g, b, 245)
    save_tga(hs, "header-sheen.tga")

    # 2. glow-top.tga (256x32): vibrant emerald crown glow along active tab / top edge
    gt = Image.new("RGBA", (256, 32))
    px = gt.load()
    for y in range(32):
        ny = y / 31.0
        vf = (1.0 - ny) ** 2.0
        for x in range(256):
            nx = (x - 127.5) / 127.5
            hf = max(0.0, 1.0 - nx * nx) ** 1.35
            a = int(round(165 * vf * hf))
            px[x, y] = (51, 242, 158, a)
    save_tga(gt, "glow-top.tga")

    # 3. tab-glow.tga (128x32): upward radial emerald glow behind active Hub tab!
    tg = Image.new("RGBA", (128, 32))
    px = tg.load()
    for y in range(32):
        ny = 1.0 - (y / 31.0)  # 0 at top -> 1 at bottom (near underline!)
        vf = ny ** 1.9
        for x in range(128):
            nx = (x - 63.5) / 63.5
            hf = max(0.0, 1.0 - nx * nx) ** 1.2
            a = int(round(170 * vf * hf))
            px[x, y] = (51, 242, 158, a)
    save_tga(tg, "tab-glow.tga")

    # 4. row-active.tga (256x32): bright emerald-to-obsidian horizontal glow for selected sidebar items
    ra = Image.new("RGBA", (256, 32))
    px = ra.load()
    for x in range(256):
        nx = x / 255.0
        hf = (1.0 - nx) ** 1.45
        r = int(20 + 34 * hf)
        g = int(48 + 110 * hf)
        b = int(54 + 70 * hf)
        a = int(round(235 * (0.28 + 0.72 * hf)))
        for y in range(32):
            px[x, y] = (r, g, b, a)
    save_tga(ra, "row-active.tga")

    # 5. bar-fill.tga (256x16): rich glossy forged emerald progress bar fill with bright leading glow
    bf = Image.new("RGBA", (256, 16))
    px = bf.load()
    for y in range(16):
        ny = y / 15.0
        hi = max(0.0, 1.0 - abs(ny - 0.26) / 0.36)
        for x in range(256):
            nx = x / 255.0
            tip = max(0.0, (nx - 0.85) / 0.15) ** 1.5
            r = int(min(255, 24 + 62 * hi + 35 * nx + 120 * tip))
            g = int(min(255, 200 + 55 * hi + 20 * nx + 55 * tip))
            b = int(min(255, 132 + 48 * hi + 18 * nx + 80 * tip))
            px[x, y] = (r, g, b, 255)
    save_tga(bf, "bar-fill.tga")

    # 6. arrow.tga (64x64): crisp supersampled white-metallic directional chevron (pointing UP)
    S = 256
    ar = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sh)
    pts_outer = [(128, 18), (222, 224), (128, 174), (34, 224)]
    sd.polygon([(x, y + 6) for (x, y) in pts_outer], fill=(0, 0, 0, 175))
    sh = sh.filter(ImageFilter.GaussianBlur(radius=9))
    ar = Image.alpha_composite(ar, sh)

    d = ImageDraw.Draw(ar)
    d.polygon(pts_outer, fill=(215, 226, 235, 255))
    d.polygon([(128, 28), (128, 166), (48, 210)], fill=(255, 255, 255, 255))
    d.polygon([(128, 28), (208, 210), (128, 166)], fill=(195, 210, 220, 255))
    for i in range(len(pts_outer)):
        p1 = pts_outer[i]
        p2 = pts_outer[(i + 1) % len(pts_outer)]
        d.line([p1, p2], fill=(20, 28, 36, 235), width=5)
    d.line([(128, 26), (128, 168)], fill=(255, 255, 255, 210), width=3)
    save_tga(ar.resize((64, 64), Image.LANCZOS), "arrow.tga")


def build_arrow3d():
    """Render a true 3D-projected, Phong-lit 64-frame (8x8 = 512x512) perspective arrow sprite sheet!
    Frame idx = 0..63 corresponds to relative bearing angle = idx * 2*pi/64 CCW from straight ahead
    (0 = pointing straight forward/away into the distance, 16 = left, 32 = toward viewer, 48 = right).
    White/silver neutral metal shading so WoW SetVertexColor() tints cleanly to Emerald/Gold/Coral!"""
    # 3D Arrow mesh in local space: +z = tip (forward), +x = right, +y = up
    # Vertices:
    #   0: tip front point       ( 0.00,  0.02,  1.08)
    #   1: ridge peak mid        ( 0.00,  0.26,  0.08)
    #   2: tail inner notch top  ( 0.00,  0.14, -0.56)
    #   3: right wing tip top    ( 0.78,  0.05, -0.78)
    #   4: left wing tip top     (-0.78,  0.05, -0.78)
    #   5: tip bottom            ( 0.00, -0.10,  0.96)
    #   6: tail notch bottom     ( 0.00, -0.16, -0.52)
    #   7: right wing tip bottom ( 0.74, -0.15, -0.74)
    #   8: left wing tip bottom  (-0.74, -0.15, -0.74)
    #   9: shaft center ridge    ( 0.00,  0.18, -0.22)
    verts = [
        ( 0.00,  0.03,  1.08),  # 0 tip
        ( 0.00,  0.27,  0.10),  # 1 high spine peak
        ( 0.00,  0.13, -0.50),  # 2 inner tail notch top
        ( 0.80,  0.04, -0.82),  # 3 right wing top
        (-0.80,  0.04, -0.82),  # 4 left wing top
        ( 0.00, -0.11,  0.96),  # 5 tip bottom
        ( 0.00, -0.16, -0.46),  # 6 tail notch bottom
        ( 0.76, -0.16, -0.78),  # 7 right wing bottom
        (-0.76, -0.16, -0.78),  # 8 left wing bottom
    ]
    # Counter-clockwise outward-facing triangles (indices into verts) + surface brightness tint
    faces = [
        # Top beveled facets (bright metallic white/silver)
        ((0, 1, 3), 1.00),  # front-right top slope
        ((0, 4, 1), 1.00),  # front-left top slope
        ((1, 2, 3), 0.94),  # rear-right top slope
        ((1, 4, 2), 0.94),  # rear-left top slope
        # Extruded forged side walls (slightly darker metallic bevel)
        ((0, 3, 7), 0.72),
        ((0, 7, 5), 0.72),
        ((0, 5, 8), 0.72),
        ((0, 8, 4), 0.72),
        # Rear notch side walls
        ((3, 2, 6), 0.65),
        ((3, 6, 7), 0.65),
        ((2, 4, 8), 0.65),
        ((2, 8, 6), 0.65),
        # Underside
        ((5, 7, 6), 0.45),
        ((5, 6, 8), 0.45),
    ]

    # Camera pitched down 38 deg looking at origin so +z (forward) projects UP into the distance!
    pitch = math.radians(38.0)
    cp, sp = math.cos(pitch), math.sin(pitch)
    cam_dist = 4.2
    focal = 186.0

    # Key light from upper-left-front + bright top fill so neutral silver is bright (215-255) for crisp SetVertexColor!
    def norm3(v):
        l = math.sqrt(v[0]*v[0] + v[1]*v[1] + v[2]*v[2]) or 1.0
        return (v[0]/l, v[1]/l, v[2]/l)
    L1 = norm3((-0.38, 0.88, -0.30))
    L2 = norm3(( 0.48, 0.72,  0.50))

    sheet = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    cell_hi = 128

    for idx in range(64):
        # idx=0: straight ahead (+z -> UP!), idx=16: left (-x), idx=32: toward viewer (-z -> DOWN!), idx=48: right (+x)
        yaw = (idx / 64.0) * (2.0 * math.pi)
        cy, sy = math.cos(yaw), math.sin(yaw)

        wverts = []
        cverts = []
        pverts = []
        sverts = []
        for (vx, vy, vz) in verts:
            rx = vx * cy - vz * sy
            ry = vy
            rz = vx * sy + vz * cy
            wverts.append((rx, ry, rz))

            # Pitch camera: +z (farther away) projects HIGHER on screen (+cy_c) and slightly smaller (+cz_c)
            cx = rx
            cy_c = ry * cp + rz * sp
            cz_c = -ry * sp + rz * cp + cam_dist
            cverts.append((cx, cy_c, cz_c))
            sc = focal / max(cz_c, 0.5)
            pverts.append((cell_hi * 0.5 + cx * sc, cell_hi * 0.50 - cy_c * sc))

            sy_c = (-0.40) * cp + rz * sp
            sz_c = -(-0.40) * sp + rz * cp + cam_dist
            ssc = focal / max(sz_c, 0.5)
            sverts.append((cell_hi * 0.5 + rx * ssc, cell_hi * 0.50 - sy_c * ssc))

        sh_img = Image.new("RGBA", (cell_hi, cell_hi), (0, 0, 0, 0))
        sd = ImageDraw.Draw(sh_img)
        sd.polygon([sverts[0], sverts[3], sverts[2], sverts[4]], fill=(0, 0, 0, 140))
        sh_img = sh_img.filter(ImageFilter.GaussianBlur(radius=4.5))

        cell = Image.new("RGBA", (cell_hi, cell_hi), (0, 0, 0, 0))
        cell = Image.alpha_composite(cell, sh_img)
        draw = ImageDraw.Draw(cell)

        draw_list = []
        for (i0, i1, i2), base_tint in faces:
            v0, v1, v2 = wverts[i0], wverts[i1], wverts[i2]
            e1 = (v1[0]-v0[0], v1[1]-v0[1], v1[2]-v0[2])
            e2 = (v2[0]-v0[0], v2[1]-v0[1], v2[2]-v0[2])
            nx = e1[1]*e2[2] - e1[2]*e2[1]
            ny = e1[2]*e2[0] - e1[0]*e2[2]
            nz = e1[0]*e2[1] - e1[1]*e2[0]
            p0, p1, p2 = pverts[i0], pverts[i1], pverts[i2]
            # Verify camera-facing via dot product of world normal with vector from face to camera (0, camY, -camZ)
            fcx, fcy, fcz = (v0[0]+v1[0]+v2[0])/3.0, (v0[1]+v1[1]+v2[1])/3.0, (v0[2]+v1[2]+v2[2])/3.0
            vx_c, vy_c, vz_c = -fcx, cam_dist * sp - fcy, -cam_dist * cp - fcz
            if (nx * vx_c + ny * vy_c + nz * vz_c) <= 0:
                continue
            n = norm3((nx, ny, nz))
            avg_z = (cverts[i0][2] + cverts[i1][2] + cverts[i2][2]) / 3.0
            d1 = max(0.0, n[0]*L1[0] + n[1]*L1[1] + n[2]*L1[2])
            d2 = max(0.0, n[0]*L2[0] + n[1]*L2[1] + n[2]*L2[2])
            hvec = norm3((L1[0], L1[1] + 0.65, L1[2] - 0.55))
            spec = max(0.0, n[0]*hvec[0] + n[1]*hvec[1] + n[2]*hvec[2]) ** 8
            # Bright metallic neutral white/silver so SetVertexColor produces vivid glowing Emerald/Gold/Coral!
            lum = base_tint * (0.58 + 0.34 * d1 + 0.18 * d2) + 0.24 * spec
            lum = max(0.38, min(1.0, lum))
            r = int(round(min(255, 248 * lum + 12 * spec)))
            g = int(round(min(255, 253 * lum + 12 * spec)))
            b = int(round(min(255, 255 * lum + 12 * spec)))
            draw_list.append((avg_z, [p0, p1, p2], (r, g, b, 255)))

        draw_list.sort(key=lambda item: item[0], reverse=True)
        for _, poly, col in draw_list:
            draw.polygon(poly, fill=col)

        # Crisp dark metallic outline around outer silhouette edges + bright center spine ridge
        outline_edges = [(0, 3), (3, 2), (2, 4), (4, 0), (0, 1), (1, 2)]
        for a, b in outline_edges[:4]:
            draw.line([pverts[a], pverts[b]], fill=(18, 26, 34, 225), width=2)
        draw.line([pverts[0], pverts[1]], fill=(255, 255, 255, 210), width=2)
        draw.line([pverts[1], pverts[2]], fill=(235, 245, 250, 175), width=2)

        tile = cell.resize((64, 64), Image.LANCZOS)
        gx, gy = (idx % 8) * 64, (idx // 8) * 64
        sheet.paste(tile, (gx, gy))

    save_tga(sheet, "arrow3d.tga")
    # Save a quick preview PNG so we can inspect the 64-angle 3D sprite sheet visually!
    prev_dir = MEDIA_DIR.parent.parent.parent / "dist" / "previews"
    prev_dir.mkdir(parents=True, exist_ok=True)
    sheet.save(prev_dir / "_arrow3d_sheet.png")


def main():
    print(f"Building EZGG Emerald-Forged Concept-2 exact TGA textures in {MEDIA_DIR}...")
    build_medallion(SOURCES["medallion"])
    build_corner(SOURCES["concept2"])
    build_filigree_bar(SOURCES["concept2"])
    build_backdrop(SOURCES["bg_dungeons"], "bg-dungeons.tga", brightness=1.18, max_alpha=0.82)
    build_backdrop(SOURCES["bg_azeroth"],  "bg-azeroth.tga",  brightness=1.12, max_alpha=0.74)
    build_backdrop(SOURCES["bg_secrets"],  "bg-secrets.tga",  brightness=1.16, max_alpha=0.80)
    build_backdrop(SOURCES["bg_crafting"], "bg-crafting.tga", brightness=1.18, max_alpha=0.80)
    build_forged_borders()
    build_forged_buttons()
    build_procedural()
    build_arrow3d()
    print("Done!")


if __name__ == "__main__":
    main()
