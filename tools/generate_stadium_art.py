#!/usr/bin/env python3
"""Generate the layered pixel-art stadium assets for PIXEL FOOTBALL 26.

Everything is original and drawn procedurally (no photos, no logos, no text baked in).
Deterministic: the same config always produces the same pixels.

Outputs (per stadium id, in assets/stadiums/<id>/):
  north.png  world x -150..W+150, y -150..0      (far stand: seats, hospitality, roof, scenery)
  north_glow.png  same frame: lamps + lit windows only (added on top at evening/night)
  south.png  world x -150..W+150, y H..H+150     (near side: walkway, near stand from behind)
  west.png   world x -150..0,     y 0..H          (stand behind the left goal)
  east.png   world x W..W+150,    y 0..H          (stand behind the right goal)
  snow.png   same frame as north.png: snow caps on roof/ledges (drawn only in snowy weather)
  preview_day.png / preview_evening.png / preview_night.png  426x240 establishing view
  layout.lua seat rows the game fills with the animated crowd + zones to keep clear
Shared: assets/stadiums/crowd_atlas.png + crowd_atlas.lua (spectator sprites; shirts tinted in game).

Run:  python3 tools/generate_stadium_art.py            (all stadiums)
      python3 tools/generate_stadium_art.py global_crown
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "stadiums")

# Must match src/gameplay/match/match.lua and src/presentation/stadium/stadium.lua
W, H = 1120, 660
OX = OY = 150
GOAL_HALF = 50


def rgb(h, k=1.0):
    h = h.lstrip("#")
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return (max(0, min(255, int(r * k))), max(0, min(255, int(g * k))), max(0, min(255, int(b * k))), 255)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


# --------------------------------------------------------------------------- stadium identities
# Each config changes the silhouette the camera actually sees in the 84px band around the pitch:
# tier count, roof style, seat colours, what shows above an open stand (sky, peaks, skyline, sea).
STADIUMS = {
    "global_crown": dict(
        name="WORLD CROWN ARENA", seed=11, arch="Enclosed two-tier bowl", env="Metropolitan",
        capacity=82000, roof="cantilever", tiers=2,
        seats=["#1b3f8f", "#1f4aa3", "#16357a"], seat_accent="#e5b84b",
        concrete="#3a4356", concrete_dark="#252b3a", trim="#e5b84b", glass="#16233d",
        roof_col="#1a2132", roof_edge="#c9d6ea", scenery="none", corner="tower", density=0.95),
    "euro_arena": dict(
        name="ALPINE GRAND ARENA", seed=23, arch="Traditional steep-sided ground", env="Alpine city",
        capacity=54000, roof="classic_gable", tiers=2,
        seats=["#8f1d24", "#a1252d", "#741820"], seat_accent="#f2f2f2",
        concrete="#4a4744", concrete_dark="#2f2c2a", trim="#f2f2f2", glass="#1d1a1a",
        roof_col="#2a2f38", roof_edge="#d8d8d8", scenery="none", corner="open_mast", density=0.93),
    "sa_cauldron": dict(
        name="ESTADIO SOL DEL SUR", seed=37, arch="Open-air three-tier cauldron", env="Coastal city",
        capacity=71000, roof="none", tiers=3,
        seats=["#e0b21c", "#d19f12", "#1d8a45"], seat_accent="#1d8a45",
        concrete="#6a5a4c", concrete_dark="#463a30", trim="#f6d24a", glass="#2d2620",
        roof_col="#463a30", roof_edge="#f6d24a", scenery="coast", corner="open_mast", density=0.97),
    "asia_dome": dict(
        name="SKYLINE NATIONAL BOWL", seed=41, arch="Covered arched-roof bowl", env="Urban skyline",
        capacity=66000, roof="arch", tiers=2,
        seats=["#b81f34", "#c92a40", "#951a2b"], seat_accent="#f6f8fc",
        concrete="#3c4252", concrete_dark="#262a36", trim="#f6f8fc", glass="#141b2c",
        roof_col="#e7ecf3", roof_edge="#ffffff", scenery="none", corner="tower", density=0.92),
    "africa_fortress": dict(
        name="SAVANNA UNITY STADIUM", seed=53, arch="Single-tier scalloped bowl", env="Savanna plains",
        capacity=45000, roof="scallop", tiers=1,
        seats=["#d4692a", "#e07a32", "#b85820"], seat_accent="#2f9a4a",
        concrete="#7a5d44", concrete_dark="#4f3b2b", trim="#f0c060", glass="#3a2a1e",
        roof_col="#f2e6d0", roof_edge="#fff6e4", scenery="savanna", corner="open_mast", density=0.90),
    "na_coliseum": dict(
        name="LIBERTY METRO PARK", seed=67, arch="Modern enclosed glass bowl", env="Downtown",
        capacity=74000, roof="glass", tiers=2,
        seats=["#20303f", "#26394a", "#1a2734"], seat_accent="#2fb6e8",
        concrete="#3b4450", concrete_dark="#252c35", trim="#2fb6e8", glass="#0f2233",
        roof_col="#9fc3da", roof_edge="#e8f6ff", scenery="none", corner="tower", density=0.92),
    "oceania_park": dict(
        name="HARBOUR BREEZE OVAL", seed=79, arch="Compact open ground", env="Harbourside",
        capacity=24000, roof="none", tiers=1,
        seats=["#1b7f8f", "#22909f", "#156a78"], seat_accent="#f6f8fc",
        concrete="#56636b", concrete_dark="#374047", trim="#f6f8fc", glass="#203038",
        roof_col="#374047", roof_edge="#f6f8fc", scenery="mountains", corner="open_mast", density=0.86),
}


# --------------------------------------------------------------------------- crowd atlas
SKINS = ["#f1c7a5", "#e0a982", "#c68a5e", "#9a6440", "#6b4226", "#4a2d1a"]
HAIRS = ["#1a1410", "#3b2616", "#6b4a2a", "#c9a24a", "#8a8a8a", "#2a1a10", "#a33a1a"]
# Pose names used by the game (src/presentation/stadium/stadium_art.lua)
POSES = ["idle", "idle2", "clapA", "clapB", "armsup", "flagL", "flagR", "slump"]


def person_front(cls, pose, skin, hair):
    """Return (body_pixels, mask_pixels) as dict {(x,y): rgba}; mask = shirt/flag (tinted in game)."""
    body, mask = {}, {}
    S, Hh = rgb(skin), rgb(hair)
    if cls == "S":       # upper tier: 3x4 (+2 above for arms/flag)
        w, top = 3, 2
        body[(1, top)] = Hh
        body[(0, top + 1)] = S; body[(1, top + 1)] = S; body[(2, top + 1)] = S
        for x in range(3):
            for y in (top + 2, top + 3):
                mask[(x, y)] = (255, 255, 255, 255)
        if pose in ("armsup",):
            body[(0, top)] = S; body[(2, top)] = S
        if pose in ("flagL", "flagR"):
            body[(2, top)] = S
            mask[(2, top - 1)] = (255, 255, 255, 255); mask[(1 if pose == "flagL" else 2, top - 2)] = (255, 255, 255, 255)
        if pose == "slump":
            body.pop((1, top), None); body[(1, top + 1)] = Hh
        return w, 6, body, mask
    if cls == "M":       # lower tier / ends: 4x6 (+3 above)
        w, top = 4, 3
        for x in (1, 2):
            body[(x, top)] = Hh
            body[(x, top + 1)] = S
            body[(x, top + 2)] = S
        body[(1, top + 1)] = Hh if pose == "slump" else S
        if pose == "idle2":
            body[(1, top)] = S; body[(1, top + 1)] = Hh  # head turned
        for x in range(4):
            for y in (top + 3, top + 4, top + 5):
                mask[(x, y)] = (255, 255, 255, 255)
        if pose == "clapA":
            body[(0, top + 3)] = S; body[(3, top + 3)] = S
        if pose == "clapB":
            body[(1, top + 2)] = S; body[(2, top + 2)] = S
            body[(1, top + 1)] = S
        if pose == "armsup":
            body[(0, top)] = S; body[(0, top - 1)] = S; body[(3, top)] = S; body[(3, top - 1)] = S
        if pose in ("flagL", "flagR"):
            body[(3, top)] = S
            for y in range(top - 3, top):
                body[(3, y)] = (205, 205, 205, 255)          # pole
            fx = 0 if pose == "flagL" else 4
            for dx in range(3):
                for dy in range(2):
                    mask[(fx + dx - (1 if pose == "flagL" else 0), top - 3 + dy)] = (255, 255, 255, 255)
        if pose == "slump":
            body[(1, top)] = Hh; body[(2, top)] = Hh
        return w + 3, 9, body, mask
    # "L": near stand seen from behind: 6x9 (+3 above)
    w, top = 6, 3
    for x in range(1, 5):
        for y in range(top, top + 3):
            body[(x, y)] = Hh
    body[(2, top + 3)] = S; body[(3, top + 3)] = S          # neck
    for x in range(6):
        for y in range(top + 4, top + 9):
            mask[(x, y)] = (255, 255, 255, 255)
    if pose == "armsup":
        for y in range(top - 3, top + 2):
            body[(0, y)] = S; body[(5, y)] = S
    if pose in ("clapA", "clapB"):
        body[(0, top + 4)] = S; body[(5, top + 4)] = S
    if pose in ("flagL", "flagR"):
        for y in range(top - 3, top + 3):
            body[(5, y)] = (205, 205, 205, 255)
        fx = 6 if pose == "flagR" else 1
        for dx in range(4):
            for dy in range(3):
                mask[(fx + dx - (2 if pose == "flagL" else 0), top - 3 + dy)] = (255, 255, 255, 255)
    if pose == "slump":
        for x in range(1, 5):
            body[(x, top)] = (0, 0, 0, 0)
        body = {k: v for k, v in body.items() if v[3] > 0}
        for x in range(1, 5):
            body[(x, top + 1)] = Hh
    return w + 4, 12, body, mask


def build_atlas():
    """Atlas rows: class x pose x (skin,hair) variant. Each cell = body sprite, mask sprite next to it."""
    variants = [(s, h) for s in SKINS for h in HAIRS[:4]] + [(s, HAIRS[(i * 3) % len(HAIRS)]) for i, s in enumerate(SKINS)]
    cells = []
    for cls in ("S", "M", "L"):
        for pose in POSES:
            for vi, (s, h) in enumerate(variants):
                w, hgt, body, mask = person_front(cls, pose, s, h)
                cells.append((cls, pose, vi, w, hgt, body, mask))
    # pack: fixed cell size per class
    cw = {"S": 4, "M": 8, "L": 11}
    ch = {"S": 6, "M": 9, "L": 12}
    x, y, rowh, maxw = 0, 0, 0, 1024
    placed = []
    for c in cells:
        cls = c[0]
        w2 = cw[cls] * 2 + 2
        if x + w2 > maxw:
            x, y, rowh = 0, y + rowh + 1, 0
        placed.append((c, x, y))
        x += w2
        rowh = max(rowh, ch[cls])
    img = Image.new("RGBA", (maxw, y + rowh + 1), (0, 0, 0, 0))
    px = img.load()
    entries = []
    for (cls, pose, vi, w, hgt, body, mask), ax, ay in placed:
        for (bx, by), col in body.items():
            if 0 <= bx < cw[cls] and 0 <= by < ch[cls]:
                px[ax + bx, ay + by] = col
        for (mx, my), col in mask.items():
            if 0 <= mx < cw[cls] and 0 <= my < ch[cls] and (mx, my) not in body:
                px[ax + cw[cls] + 1 + mx, ay + my] = col
        entries.append((cls, pose, vi, ax, ay, cw[cls], ch[cls]))
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, "crowd_atlas.png"))
    lines = ["-- Generated by tools/generate_stadium_art.py. Do not edit by hand.",
             "-- Each sprite: body at (x,y,w,h); shirt/flag mask at (x+w+1, y, w, h) (white, tinted in game).",
             "return {", "  variants = %d," % len(variants), "  sprites = {"]
    for cls, pose, vi, ax, ay, w, h in entries:
        lines.append('    { cls = "%s", pose = "%s", v = %d, x = %d, y = %d, w = %d, h = %d },' % (cls, pose, vi + 1, ax, ay, w, h))
    lines += ["  },", "}", ""]
    with open(os.path.join(OUT, "crowd_atlas.lua"), "w") as f:
        f.write("\n".join(lines))
    return len(variants)


# --------------------------------------------------------------------------- helpers
class Layer:
    """RGBA image addressed in world coordinates."""

    def __init__(self, x0, y0, w, h):
        self.x0, self.y0 = x0, y0
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def rect(self, x0, y0, x1, y1, col):
        """Fill world rect [x0,x1) x [y0,y1)."""
        a = (int(math.floor(x0 - self.x0)), int(math.floor(y0 - self.y0)))
        b = (int(math.ceil(x1 - self.x0)) - 1, int(math.ceil(y1 - self.y0)) - 1)
        if b[0] >= a[0] and b[1] >= a[1]:
            self.d.rectangle([a, b], fill=col)

    def poly(self, pts, col):
        self.d.polygon([(x - self.x0, y - self.y0) for x, y in pts], fill=col)

    def px(self, x, y, col):
        ix, iy = int(x - self.x0), int(y - self.y0)
        if 0 <= ix < self.img.width and 0 <= iy < self.img.height:
            self.img.putpixel((ix, iy), col)

    def line(self, x0, y0, x1, y1, col):
        self.d.line([(x0 - self.x0, y0 - self.y0), (x1 - self.x0, y1 - self.y0)], fill=col)


def seat_rows(y_front, y_top, n, shrink):
    """Perspective rows from front (bottom) to top: list of (y_bottom, height)."""
    total = sum(shrink ** i for i in range(n))
    unit = (y_front - y_top) / total
    rows, y = [], y_front
    for i in range(n):
        h = unit * shrink ** i
        rows.append((y, h))
        y -= h
    return rows


# --------------------------------------------------------------------------- scenery above open stands
def draw_scenery(L, cfg, y_bottom):
    kind = cfg["scenery"]
    rnd = random.Random(cfg["seed"] * 7)
    sky_top, sky_bot = rgb("#5aa7e6"), rgb("#bfe0f5")
    for y in range(-150, int(y_bottom)):
        t = (y + 150) / max(1, (y_bottom + 150))
        L.rect(-OX, y, W + OX, y + 1, mix(sky_top, sky_bot, t))
    if kind == "mountains":
        for layer, (col, base, amp) in enumerate([("#8ea7c2", y_bottom - 2, 34), ("#6f879f", y_bottom, 22)]):
            pts = [(-OX, y_bottom + 4)]
            x = -OX
            while x <= W + OX:
                h = amp * (0.55 + 0.45 * math.sin(x * 0.011 + layer * 2 + cfg["seed"])) + rnd.randint(0, 6)
                pts.append((x, base - h))
                x += 26
            pts.append((W + OX, y_bottom + 4))
            L.poly(pts, rgb(col))
            if layer == 0:   # snow caps
                for i in range(1, len(pts) - 1):
                    xx, yy = pts[i]
                    if base - yy > amp * 0.8:
                        L.poly([(xx - 7, yy + 6), (xx + 7, yy + 6), (xx, yy)], rgb("#f4f8fc"))
    elif kind == "coast":
        L.rect(-OX, y_bottom - 10, W + OX, y_bottom + 2, rgb("#2f7fb8"))
        for x in range(-OX, W + OX, 9):
            L.px(x + rnd.randint(0, 6), y_bottom - 8 + rnd.randint(0, 6), rgb("#cfe8f7"))
        for x in range(-OX + 40, W + OX, 210):      # distant headland + palms
            L.poly([(x, y_bottom - 10), (x + 60, y_bottom - 22), (x + 120, y_bottom - 10)], rgb("#4f7d52"))
            L.rect(x + 30, y_bottom - 30, x + 31, y_bottom - 10, rgb("#6b4a2a"))
            L.poly([(x + 22, y_bottom - 28), (x + 39, y_bottom - 28), (x + 31, y_bottom - 33)], rgb("#2f7f3c"))
    elif kind == "savanna":
        L.rect(-OX, y_bottom - 8, W + OX, y_bottom + 2, rgb("#c9a45a"))
        for x in range(-OX + 30, W + OX, 150):
            tx = x + rnd.randint(0, 60)
            L.rect(tx, y_bottom - 20, tx + 2, y_bottom - 6, rgb("#5a3d22"))
            L.rect(tx - 12, y_bottom - 24, tx + 14, y_bottom - 19, rgb("#5f7d34"))
    elif kind == "skyline":
        x = -OX
        while x < W + OX:
            bw, bh = rnd.randint(16, 40), rnd.randint(14, 44)
            L.rect(x, y_bottom - bh, x + bw, y_bottom + 2, rgb("#4b5a72"))
            for wy in range(int(y_bottom - bh + 3), int(y_bottom), 4):
                for wx in range(x + 3, x + bw - 2, 4):
                    if rnd.random() < 0.5:
                        L.px(wx, wy, rgb("#e8eef6"))
            x += bw + rnd.randint(2, 8)


# --------------------------------------------------------------------------- north (far) stand
def build_north(cfg):
    L = Layer(-OX, -OY, W + 2 * OX, OY)
    G = Layer(-OX, -OY, W + 2 * OX, OY)      # emissive: lamps + lit windows (kept bright at night)
    rnd = random.Random(cfg["seed"])
    conc, conc_d = rgb(cfg["concrete"]), rgb(cfg["concrete_dark"])
    trim, glass = rgb(cfg["trim"]), rgb(cfg["glass"])
    seats = [rgb(c) for c in cfg["seats"]]
    accent = rgb(cfg["seat_accent"])
    rows_out, clear = [], []
    tiers, roof = cfg["tiers"], cfg["roof"]

    # Vertical budget inside the visible 84px band (world y -84..0).
    # Visible band is world y -84..0: roof fascia sits at the very top of it.
    if tiers == 1:
        lower = seat_rows(-24, -76, 14, 0.965)
        upper, conc_band, roof_y = [], None, -76
    elif tiers == 2:
        lower = seat_rows(-24, -53, 9, 0.96)
        conc_band = (-60, -53)
        upper = seat_rows(-60, -78, 6, 0.95)
        roof_y = -78
    else:
        lower = seat_rows(-24, -46, 7, 0.96)
        conc_band = (-51, -46)
        upper = seat_rows(-51, -65, 5, 0.95) + seat_rows(-67, -79, 4, 0.94)
        roof_y = -79

    # Backdrop above the stand: roof underside or open sky/scenery.
    if roof == "none":
        draw_scenery(L, cfg, roof_y)
    else:
        L.rect(-OX, -OY, W + OX, roof_y, rgb(cfg["roof_col"], 0.55))

    # Stand body (behind seats) — darker concrete gradient.
    L.rect(-OX, roof_y, W + OX, -16, conc_d)

    def paint_rows(rows, cls, tier):
        for i, (yb, h) in enumerate(rows):
            y0 = yb - h
            seat = seats[(i + tier) % len(seats)]
            L.rect(-OX, y0, W + OX, yb, seat)
            L.rect(-OX, yb - 1, W + OX, yb, conc)                # riser edge
            L.rect(-OX, y0, W + OX, y0 + 1, mix(seat, (255, 255, 255, 255), 0.18))  # seat-back highlight
            rows_out.append(dict(side="north", y=round(yb - 1, 1), x0=-OX + 2, x1=W + OX - 2,
                                 step=4 if cls == "M" else 3, cls=cls, tier=tier))
        # accent seat stripes (abstract pattern, no text)
        for x in range(-OX, W + OX, 96):
            for (yb, h) in rows[::3]:
                L.rect(x, yb - h, x + 12, yb - 1, accent)

    paint_rows(lower, "M", 1)
    if upper:
        paint_rows(upper, "S", 2)

    # Hospitality / concourse band with glass boxes and warm windows.
    if conc_band:
        a, b = conc_band
        L.rect(-OX, a, W + OX, b, glass)
        L.rect(-OX, a, W + OX, a + 1, trim)
        L.rect(-OX, b - 2, W + OX, b - 1, rgb("#0a0e16"))
        for x in range(-OX + 4, W + OX, 14):
            if rnd.random() < 0.8:
                col = rgb("#f6dc9a", 0.85 + rnd.random() * 0.15)
                L.rect(x, a + 2, x + 9, b - 2, col)
                G.rect(x, a + 2, x + 9, b - 2, col)
                L.rect(x + 9, a + 2, x + 10, b - 2, rgb("#0a0e16"))
        L.rect(-OX, b - 1, W + OX, b, rgb("#c9d6ea"))      # glass balustrade

    # Aisles (stairways) and vomitories.
    lower_top = lower[-1][0] - lower[-1][1]
    for x in range(-OX + 60, W + OX, 120):
        L.rect(x, lower_top, x + 3, -24, conc)
        for (yb, h) in lower:
            L.rect(x, yb - 1, x + 3, yb, mix(conc, (255, 255, 255, 255), 0.25))
        clear.append(dict(side="north", x0=x - 2, x1=x + 5, y0=lower_top, y1=-20))
    for x in range(-OX + 120, W + OX, 240):
        vy0 = lower[3][0] - lower[3][1] if len(lower) > 4 else lower_top
        L.rect(x - 8, vy0, x + 8, lower[1][0], rgb("#0b0e14"))
        L.rect(x - 9, vy0 - 1, x + 9, vy0, conc)
        clear.append(dict(side="north", x0=x - 10, x1=x + 10, y0=vy0 - 1, y1=lower[1][0]))
    if upper:
        up_top = upper[-1][0] - upper[-1][1]
        for x in range(-OX + 30, W + OX, 150):
            L.rect(x, up_top, x + 2, upper[0][0], conc)
            clear.append(dict(side="north", x0=x - 2, x1=x + 4, y0=up_top, y1=upper[0][0]))

    # Front wall + tunnel + dugouts (technical area) at halfway.
    L.rect(-OX, -24, W + OX, -16, conc)
    L.rect(-OX, -24, W + OX, -23, mix(conc, (255, 255, 255, 255), 0.3))
    L.rect(-OX, -17, W + OX, -16, conc_d)
    mid = W // 2
    L.rect(mid - 16, -38, mid + 16, -16, rgb("#07090d"))          # tunnel mouth
    L.rect(mid - 18, -40, mid + 18, -38, trim)
    L.rect(mid - 14, -16, mid + 14, -4, rgb("#2b3242"))            # extendable tunnel canopy
    for x in range(mid - 14, mid + 14, 4):
        L.rect(x, -16, x + 1, -4, rgb("#3d4659"))
    L.rect(mid - 14, -5, mid + 14, -4, trim)
    clear.append(dict(side="north", x0=mid - 20, x1=mid + 20, y0=-42, y1=0))
    for side in (-1, 1):                                            # dugouts with clear roofs
        x0 = mid + side * 34 if side > 0 else mid - 34 - 86
        L.rect(x0, -16, x0 + 86, -6, rgb("#141a24"))
        L.rect(x0, -16, x0 + 86, -15, rgb("#bcd2e6"))               # perspex roof edge
        for sx in range(x0 + 3, x0 + 84, 5):
            L.rect(sx, -12, sx + 3, -8, rgb("#c93a3a") if side < 0 else rgb("#2f6fd0"))
        L.rect(x0, -7, x0 + 86, -6, conc_d)
    clear.append(dict(side="north", x0=mid - 124, x1=mid + 124, y0=-26, y1=0, boards=True))

    # Roof / fascia / floodlights.
    if roof != "none":
        edge = rgb(cfg["roof_edge"])
        if roof in ("cantilever", "glass"):
            L.rect(-OX, roof_y - 12, W + OX, roof_y, rgb(cfg["roof_col"]))
            for x in range(-OX, W + OX, 24):                       # truss diagonals
                L.line(x, roof_y - 11, x + 12, roof_y - 2, rgb(cfg["roof_col"], 1.6))
                L.line(x + 12, roof_y - 2, x + 24, roof_y - 11, rgb(cfg["roof_col"], 1.6))
            if roof == "glass":
                L.rect(-OX, roof_y - 12, W + OX, roof_y - 8, rgb("#9fc3da", 0.9))
        elif roof == "classic_gable":
            L.rect(-OX, roof_y - 12, W + OX, roof_y, rgb(cfg["roof_col"]))
            for x in range(-OX, W + OX, 40):
                L.poly([(x, roof_y - 12), (x + 20, roof_y - 18), (x + 40, roof_y - 12)], rgb(cfg["roof_col"], 1.25))
                L.rect(x, roof_y - 12, x + 1, roof_y, rgb("#15181e"))
        elif roof == "arch":
            L.rect(-OX, roof_y - 12, W + OX, roof_y, rgb("#2a3140"))
            for x in range(-OX, W + OX, 2):
                yy = roof_y - 10 - 6 * math.sin(math.pi * (x + OX) / (W + 2 * OX))
                L.rect(x, yy, x + 2, yy + 3, rgb(cfg["roof_col"]))
        elif roof == "scallop":
            L.rect(-OX, roof_y - 4, W + OX, roof_y, rgb("#5a4634"))
            for x in range(-OX, W + OX, 30):
                L.poly([(x, roof_y - 4), (x + 15, roof_y - 13), (x + 30, roof_y - 4)], rgb(cfg["roof_col"]))
                L.line(x + 15, roof_y - 13, x + 15, roof_y - 4, rgb("#c8b89c"))
        L.rect(-OX, roof_y - 3, W + OX, roof_y, edge)              # bold fascia edge
        L.rect(-OX, roof_y, W + OX, roof_y + 1, rgb("#0a0e16"))    # shadow line under the roof
        for x in range(-OX + 6, W + OX, 11):                       # roof-line floodlight lamps
            L.rect(x, roof_y - 6, x + 4, roof_y - 4, rgb("#fffbe6"))
            G.rect(x, roof_y - 6, x + 4, roof_y - 4, rgb("#fffbe6"))
    else:
        # Open stand: back rail + standalone light masts behind it.
        L.rect(-OX, roof_y - 2, W + OX, roof_y, rgb(cfg["roof_edge"], 0.85))

    # Corners: stair tower blocks with floodlight masts.
    for cx in (-OX, W):
        x0, x1 = (cx, 0) if cx < 0 else (W, W + OX)
        L.rect(x0, roof_y, x1, -16, conc_d)
        for y in range(int(roof_y) + 2, -18, 5):
            L.rect(x0 + 6, y, x1 - 6, y + 1, conc)
        if cfg["corner"] == "tower":
            L.rect(x0 + 30, roof_y - 30, x1 - 30, -16, conc)
            for y in range(int(roof_y) - 26, -20, 8):
                L.rect(x0 + 36, y, x1 - 36, y + 3, rgb("#f3d28a", 0.8))
                G.rect(x0 + 36, y, x1 - 36, y + 3, rgb("#f3d28a", 0.8))
        # giant video screen on the corner block (content drawn live in game)
        sx0, sx1 = (x0 + 46, x0 + 106) if cx < 0 else (x0 + 44, x0 + 104)
        sx0, sx1 = (-104, -44) if cx < 0 else (W + 44, W + 104)
        L.rect(sx0 - 2, -76, sx1 + 2, -36, rgb("#9aa3ad"))
        L.rect(sx0, -74, sx1, -38, rgb("#0b0e14"))
        clear.append(dict(side="north", x0=sx0, x1=sx1, y0=-74, y1=-38, screen=True))
        mx = (x0 + x1) // 2
        L.rect(mx - 1, -OY, mx + 2, -76, rgb("#9aa3ad"))           # mast
        L.rect(mx - 9, -OY + 2, mx + 10, -OY + 12, rgb("#2a2f38"))  # lamp head (above view; seen in previews)
        clear.append(dict(side="north", x0=x0, x1=x1, y0=-100, y1=0))
    return L, rows_out, clear, roof_y, G


def build_snow(cfg, roof_y):
    L = Layer(-OX, -OY, W + 2 * OX, OY)
    white = rgb("#f4f8fc")
    if cfg["roof"] != "none":
        L.rect(-OX, roof_y - 14, W + OX, roof_y - 11, white)
    L.rect(-OX, -25, W + OX, -23, white)
    for x in range(-OX, W + OX, 5):
        L.px(x, -16, white)
    return L


# --------------------------------------------------------------------------- south (near) side
def build_south(cfg):
    L = Layer(-OX, H, W + 2 * OX, OY)
    rnd = random.Random(cfg["seed"] + 5)
    conc, conc_d = rgb(cfg["concrete"]), rgb(cfg["concrete_dark"])
    rows_out, clear = [], []
    # Walkway (H+16..H+30) with stewards (hi-vis) facing the crowd, photographers near the goals.
    L.rect(-OX, H + 16, W + OX, H + 30, mix(conc, (0, 0, 0, 255), 0.25))
    L.rect(-OX, H + 16, W + OX, H + 17, mix(conc, (255, 255, 255, 255), 0.2))
    for x in range(-OX + 50, W + OX, 110):
        L.rect(x, H + 19, x + 3, H + 22, rgb("#2a1a10"))           # head (back)
        L.rect(x - 1, H + 22, x + 4, H + 27, rgb("#e8ff2a"))       # hi-vis vest
    for gx in (0, W):
        for i in range(5):
            x = gx + (-1 if gx == 0 else 1) * 20 + (i * 14 if gx == 0 else -i * 14) - (0 if gx == 0 else 10)
            x = x + (30 if gx == 0 else -30)
            L.rect(x, H + 18, x + 6, H + 22, rgb("#20242c"))       # photographer + camera
            L.rect(x + 1, H + 22, x + 5, H + 28, rgb("#3a4150"))
            L.rect(x + 5, H + 18, x + 8, H + 20, rgb("#111318"))
    # Near-stand front wall then rows seen from behind, growing as they approach the camera.
    L.rect(-OX, H + 30, W + OX, H + 35, conc)
    L.rect(-OX, H + 30, W + OX, H + 31, mix(conc, (255, 255, 255, 255), 0.3))
    y, h = H + 35, 7.0
    seat = rgb(cfg["seats"][0], 0.55)
    while y < H + OY:
        L.rect(-OX, y, W + OX, y + h, seat if int(y) % 2 else rgb(cfg["seats"][1], 0.5))
        L.rect(-OX, y, W + OX, y + 1, mix(conc, (0, 0, 0, 255), 0.35))
        rows_out.append(dict(side="south", y=round(y + h - 1, 1), x0=-OX + 2, x1=W + OX - 2, step=6, cls="L", tier=0))
        y += h
        h = min(11.0, h * 1.08)
    for x in range(-OX + 90, W + OX, 180):                          # aisles
        L.rect(x, H + 35, x + 5, H + OY, mix(conc, (0, 0, 0, 255), 0.2))
        clear.append(dict(side="south", x0=x - 3, x1=x + 8, y0=H + 35, y1=H + OY))
    return L, rows_out, clear


# --------------------------------------------------------------------------- ends (behind goals)
def build_end(cfg, side):
    x0 = -OX if side == "west" else W
    L = Layer(x0, 0, OX, H)
    rnd = random.Random(cfg["seed"] + (1 if side == "west" else 2))
    conc, conc_d = rgb(cfg["concrete"]), rgb(cfg["concrete_dark"])
    seats = [rgb(c) for c in cfg["seats"]]
    rows_out, clear = [], []
    sgn = -1 if side == "west" else 1          # outward direction
    def X(d):                                   # distance from goal line -> world x
        return (0 - d) if side == "west" else (W + d)
    # body behind seats
    a, b = sorted((X(44), X(OX)))
    L.rect(a, 0, b, H, conc_d)
    # track strip behind the goal (LED boards are drawn live on top at 30..36)
    a, b = sorted((X(30), X(38)))
    L.rect(a, 0, b, H, mix(conc_d, (0, 0, 0, 255), 0.25))
    # front wall
    a, b = sorted((X(38), X(44)))
    L.rect(a, 0, b, H, conc)
    # seat columns going outward, each ~5px wide (perspective: slightly wider outward)
    d, wcol = 44, 5.0
    n = 0
    while d + wcol < 112:
        a, b = sorted((X(d), X(d + wcol)))
        L.rect(a, 0, b, H, seats[n % len(seats)])
        edge = X(d) if side == "east" else X(d) - 1
        L.rect(min(edge, edge + 1), 0, max(edge, edge + 1), H, conc)
        cx = (a + b) / 2
        rows_out.append(dict(side=side, x=round(cx - 2, 1), y0=4, y1=H - 4, step=4, cls="M", tier=n))
        d += wcol
        wcol *= 1.04
        n += 1
    # back wall / roof underside
    a, b = sorted((X(d), X(OX)))
    L.rect(a, 0, b, H, rgb(cfg["roof_col"], 0.6) if cfg["roof"] != "none" else conc_d)
    # aisles across the stand
    for y in range(40, H, 110):
        a, b = sorted((X(44), X(d)))
        L.rect(a, y, b, y + 3, conc)
        clear.append(dict(side=side, x0=a - 1, x1=b + 1, y0=y - 4, y1=y + 4))
    return L, rows_out, clear


# --------------------------------------------------------------------------- establishing preview
class Cam:
    """Simple perspective camera for the 3/4 aerial establishing view (world: x right, y far, z up)."""

    def __init__(self, pos, target, focal, cx, cy):
        self.p = pos
        f = [target[i] - pos[i] for i in range(3)]
        n = math.sqrt(sum(v * v for v in f)); self.f = [v / n for v in f]
        self.r = [1.0, 0.0, 0.0]
        # up = r x f
        r, f = self.r, self.f
        self.u = [r[1] * f[2] - r[2] * f[1], r[2] * f[0] - r[0] * f[2], r[0] * f[1] - r[1] * f[0]]
        self.focal, self.cx, self.cy = focal, cx, cy

    def proj(self, x, y, z):
        d = (x - self.p[0], y - self.p[1], z - self.p[2])
        xc = sum(d[i] * self.r[i] for i in range(3))
        yc = sum(d[i] * self.u[i] for i in range(3))
        zc = sum(d[i] * self.f[i] for i in range(3))
        zc = max(zc, 1.0)
        return (self.cx + self.focal * xc / zc, self.cy - self.focal * yc / zc, zc)


def contour(a, b, rad, n):
    """Rounded rectangle (half sizes a,b, corner radius rad) sampled anticlockwise from +x."""
    pts = []
    corners = [(a - rad, b - rad, 0), (-(a - rad), b - rad, 90), (-(a - rad), -(b - rad), 180), ((a - rad), -(b - rad), 270)]
    per = max(2, n // 4)
    for cx, cy, start in corners:
        for k in range(per):
            ang = math.radians(start + 90 * k / (per - 1))
            pts.append((cx + rad * math.cos(ang), cy + rad * math.sin(ang)))
    return pts


def build_preview(cfg, lighting):
    """426x240 3/4 aerial view of the bowl (stadium select + pre-match intro)."""
    PW, PH = 426, 240
    img = Image.new("RGBA", (PW, PH), (0, 0, 0, 255))
    d = ImageDraw.Draw(img)
    rnd = random.Random(cfg["seed"] + 99)
    dark = {"day": 1.0, "evening": 0.80, "night": 0.52}[lighting]
    skies = {"day": ("#3f8fd8", "#cde6f7"), "evening": ("#2f2752", "#f2a062"), "night": ("#050814", "#17233f")}
    top, bot = rgb(skies[lighting][0]), rgb(skies[lighting][1])
    horizon = 70
    for y in range(PH):
        d.line([(0, y), (PW, y)], fill=mix(top, bot, min(1, y / horizon)))
    if lighting == "night":
        for _ in range(70):
            d.point((rnd.randint(0, PW - 1), rnd.randint(0, horizon - 10)), fill=(230, 236, 255, 255))
    # far scenery on the horizon
    sc = cfg["scenery"]
    if sc == "mountains":
        pts = [(0, horizon + 8)] + [(x, horizon - 4 - 26 * abs(math.sin(x * 0.024 + cfg["seed"]))) for x in range(0, PW + 12, 10)] + [(PW, horizon + 8)]
        d.polygon(pts, fill=rgb("#7088a6", dark))
        for x in range(0, PW, 10):
            yy = horizon - 4 - 26 * abs(math.sin(x * 0.024 + cfg["seed"]))
            if horizon - yy > 20:
                d.polygon([(x - 5, yy + 6), (x + 5, yy + 6), (x, yy)], fill=rgb("#eef4fa", dark))
    elif sc == "coast":
        d.rectangle([0, horizon - 2, PW, horizon + 10], fill=rgb("#2c78b0", dark))
        for _ in range(40):
            x = rnd.randint(0, PW); d.line([(x, horizon + rnd.randint(0, 8)), (x + 3, horizon + rnd.randint(0, 8))], fill=rgb("#cfe8f7", dark))
    elif sc == "savanna":
        d.rectangle([0, horizon - 3, PW, horizon + 10], fill=rgb("#c9a45a", dark))
        for x in range(10, PW, 70):
            d.rectangle([x, horizon - 10, x + 1, horizon - 2], fill=rgb("#4a3420", dark))
            d.ellipse([x - 8, horizon - 14, x + 10, horizon - 8], fill=rgb("#5f7d34", dark))
    else:
        x = 0
        while x < PW:
            bw, bh = rnd.randint(9, 22), rnd.randint(8, 38)
            d.rectangle([x, horizon + 6 - bh, x + bw, horizon + 10], fill=rgb("#3a465c", dark))
            for wy in range(horizon + 8 - bh, horizon + 8, 3):
                for wx in range(x + 2, x + bw - 1, 3):
                    if rnd.random() < (0.65 if lighting != "day" else 0.22):
                        d.point((wx, wy), fill=rgb("#ffe7a8") if lighting != "day" else rgb("#cfd9e6"))
            x += bw + 1
    # ground plane
    d.rectangle([0, horizon + 9, PW, PH], fill=rgb("#2b3326", dark * 0.9))
    d.rectangle([0, 150, PW, PH], fill=rgb("#4a4f57", dark * 0.9))          # plaza in front

    cam = Cam((0, -1750, 1150), (0, 120, 0), 400, PW / 2, 118)
    A, B = 560 + 70, 330 + 70           # inner rim (pitch half sizes + apron)
    tiers = cfg["tiers"]
    seats = [rgb(c, dark) for c in cfg["seats"]]
    conc, conc_d = rgb(cfg["concrete"], dark), rgb(cfg["concrete_dark"], dark)
    trim = rgb(cfg["trim"], dark)
    quads = []
    N = 72
    # ring levels: (offset outward, height, kind)
    levels = []
    rows_lower = 9 if tiers > 1 else 14
    for k in range(rows_lower + 1):
        levels.append((k * 15, k * 9, "lower"))
    base_o, base_z = levels[-1][0], levels[-1][1]
    if tiers > 1:
        levels.append((base_o + 10, base_z + 14, "band"))
        for k in range(1, 8):
            levels.append((base_o + 10 + k * 13, base_z + 14 + k * 11, "upper"))
    if tiers > 2:
        o, z = levels[-1][0], levels[-1][1]
        levels.append((o + 8, z + 12, "band"))
        for k in range(1, 6):
            levels.append((o + 8 + k * 12, z + 12 + k * 11, "upper"))
    outer_o, outer_z = levels[-1][0], levels[-1][1]
    contours = [contour(A + o, B + o, 90 + o * 0.6, N) for o, z, kind in levels]
    for li in range(len(levels) - 1):
        o0, z0, k0 = levels[li]
        o1, z1, k1 = levels[li + 1]
        c0, c1 = contours[li], contours[li + 1]
        for i in range(len(c0)):
            j = (i + 1) % len(c0)
            pts = [cam.proj(c0[i][0], c0[i][1], z0), cam.proj(c0[j][0], c0[j][1], z0),
                   cam.proj(c1[j][0], c1[j][1], z1), cam.proj(c1[i][0], c1[i][1], z1)]
            depth = sum(p[2] for p in pts) / 4
            if k1 == "band":
                col = rgb(cfg["glass"], dark)
            else:
                col = seats[li % len(seats)]
                col = mix(col, (0, 0, 0, 255), 0.15 * (li % 2))
            quads.append((depth, pts, col, k1))
    # outer wall (vertical) behind the top ring
    ct = contours[-1]
    for i in range(len(ct)):
        j = (i + 1) % len(ct)
        pts = [cam.proj(ct[i][0], ct[i][1], outer_z), cam.proj(ct[j][0], ct[j][1], outer_z),
               cam.proj(ct[j][0], ct[j][1], 0), cam.proj(ct[i][0], ct[i][1], 0)]
        quads.append((sum(p[2] for p in pts) / 4 + 400, pts, conc, "wall"))
    # roof ring (overhang inward) + its fascia lamps
    roof_pts = []
    if cfg["roof"] != "none":
        cin = contour(A + outer_o - 95, B + outer_o - 95, 90 + outer_o * 0.6 - 60, N)
        rz = outer_z + 26
        for i in range(len(ct)):
            j = (i + 1) % len(ct)
            pts = [cam.proj(ct[i][0], ct[i][1], rz), cam.proj(ct[j][0], ct[j][1], rz),
                   cam.proj(cin[j][0], cin[j][1], rz), cam.proj(cin[i][0], cin[i][1], rz)]
            quads.append((sum(p[2] for p in pts) / 4 - 5, pts, rgb(cfg["roof_col"], dark), "roof"))
            roof_pts.append(cam.proj(cin[i][0], cin[i][1], rz))
    quads.sort(key=lambda q: -q[0])
    # pitch first (it is lowest), then stands back-to-front
    pc = [cam.proj(x, y, 0) for x, y in ((-A, -B), (A, -B), (A, B), (-A, B))]
    d.polygon([p[:2] for p in pc], fill=rgb("#2b6b33", max(dark, 0.7)))
    stripes = 14
    for sidx in range(stripes):
        if sidx % 2:
            continue
        x0 = -560 + 1120 * sidx / stripes
        x1 = -560 + 1120 * (sidx + 1) / stripes
        pts = [cam.proj(x0, -330, 0), cam.proj(x1, -330, 0), cam.proj(x1, 330, 0), cam.proj(x0, 330, 0)]
        d.polygon([p[:2] for p in pts], fill=rgb("#34843e", max(dark, 0.75)))
    for sidx in range(stripes):
        if sidx % 2 == 0:
            continue
        x0 = -560 + 1120 * sidx / stripes
        x1 = -560 + 1120 * (sidx + 1) / stripes
        pts = [cam.proj(x0, -330, 0), cam.proj(x1, -330, 0), cam.proj(x1, 330, 0), cam.proj(x0, 330, 0)]
        d.polygon([p[:2] for p in pts], fill=rgb("#2f7a39", max(dark, 0.75)))
    white = rgb("#eef2ee", max(dark, 0.8))
    edge = [cam.proj(x, y, 0)[:2] for x, y in ((-560, -330), (560, -330), (560, 330), (-560, 330), (-560, -330))]
    d.line(edge, fill=white)
    d.line([cam.proj(0, -330, 0)[:2], cam.proj(0, 330, 0)[:2]], fill=white)
    circ = [cam.proj(70 * math.cos(t / 20 * 2 * math.pi), 70 * math.sin(t / 20 * 2 * math.pi), 0)[:2] for t in range(21)]
    d.line(circ, fill=white)
    for sx in (-1, 1):
        box = [cam.proj(sx * 560, -150, 0), cam.proj(sx * 400, -150, 0), cam.proj(sx * 400, 150, 0), cam.proj(sx * 560, 150, 0)]
        d.line([p[:2] for p in box], fill=white)
    for depth, pts, col, kind in quads:
        poly = [p[:2] for p in pts]
        d.polygon(poly, fill=col)
        if kind in ("lower", "upper"):
            # crowd speckle inside the quad
            xs = [p[0] for p in poly]; ys = [p[1] for p in poly]
            area = (max(xs) - min(xs)) * (max(ys) - min(ys))
            for _ in range(int(area * 0.35 * cfg["density"])):
                u, v = rnd.random(), rnd.random()
                a0 = (poly[0][0] + (poly[1][0] - poly[0][0]) * u, poly[0][1] + (poly[1][1] - poly[0][1]) * u)
                a1 = (poly[3][0] + (poly[2][0] - poly[3][0]) * u, poly[3][1] + (poly[2][1] - poly[3][1]) * u)
                x = a0[0] + (a1[0] - a0[0]) * v; y = a0[1] + (a1[1] - a0[1]) * v
                c = rnd.choice(["#e6e6e6", "#2a2f3a", "#5b6576", "#9a3a34", "#2d4f80", "#c9b48f", "#f1c7a5", "#6b4226", cfg["seat_accent"]])
                d.point((x, y), fill=rgb(c, dark * (0.8 + rnd.random() * 0.25)))
        elif kind == "band":
            xs = [p[0] for p in poly]
            for _ in range(int((max(xs) - min(xs)) * 0.5)):
                u = rnd.random()
                x = poly[0][0] + (poly[1][0] - poly[0][0]) * u
                y = poly[0][1] + (poly[1][1] - poly[0][1]) * u - 1
                d.point((x, y), fill=rgb("#f6dc9a") if lighting != "day" else rgb("#cdb27a", dark))
        elif kind == "wall":
            # facade: vertical ribs, a trim band and concourse windows
            top_a, top_b, bot_b, bot_a = poly
            d.line([top_a, bot_a], fill=conc_d)
            mid_a = (top_a[0] + (bot_a[0] - top_a[0]) * 0.35, top_a[1] + (bot_a[1] - top_a[1]) * 0.35)
            mid_b = (top_b[0] + (bot_b[0] - top_b[0]) * 0.35, top_b[1] + (bot_b[1] - top_b[1]) * 0.35)
            d.line([mid_a, mid_b], fill=trim)
            win = (rgb("#f6dc9a") if lighting != "day" else rgb(cfg["glass"], dark))
            for t in (0.55, 0.75):
                wa = (top_a[0] + (bot_a[0] - top_a[0]) * t, top_a[1] + (bot_a[1] - top_a[1]) * t)
                wb = (top_b[0] + (bot_b[0] - top_b[0]) * t, top_b[1] + (bot_b[1] - top_b[1]) * t)
                n = max(1, int(abs(wb[0] - wa[0]) / 4))
                for k in range(n):
                    u = (k + 0.5) / n
                    d.point((wa[0] + (wb[0] - wa[0]) * u, wa[1] + (wb[1] - wa[1]) * u), fill=win)
        elif kind == "roof":
            d.line([poly[2], poly[3]], fill=rgb(cfg["roof_edge"], dark))
    # floodlight lamps along the roof's inner edge (or masts for open grounds)
    lamp = rgb("#fffbe6") if lighting != "day" else rgb("#e8ecf2")
    lamps = roof_pts[::4] if roof_pts else []
    if not roof_pts:
        for (x, y) in ((-A - outer_o, B + outer_o), (A + outer_o, B + outer_o), (-A - outer_o, -B - outer_o), (A + outer_o, -B - outer_o)):
            base = cam.proj(x, y, 0); top_ = cam.proj(x, y, outer_z + 120)
            d.line([base[:2], top_[:2]], fill=rgb("#9aa3ad", dark))
            lamps.append(top_)
            d.rectangle([top_[0] - 4, top_[1] - 3, top_[0] + 4, top_[1]], fill=lamp)
    for p in lamps:
        d.rectangle([p[0] - 1, p[1] - 1, p[0] + 1, p[1]], fill=lamp)
    if lighting != "day":
        glow = Image.new("RGBA", (PW, PH), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        for p in lamps:
            for r in range(14, 0, -2):
                gd.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=(255, 244, 205, 7 if lighting == "night" else 5))
        img = Image.alpha_composite(img, glow)
    return img


# --------------------------------------------------------------------------- driver
def lua_rows(rows):
    out = []
    for r in rows:
        kv = ", ".join("%s = %s" % (k, ('"%s"' % v) if isinstance(v, str) else ("true" if v is True else v)) for k, v in r.items())
        out.append("    { %s }," % kv)
    return out


def build_stadium(sid):
    cfg = STADIUMS[sid]
    d = os.path.join(OUT, sid)
    os.makedirs(d, exist_ok=True)
    north, nrows, nclear, roof_y, glow = build_north(cfg)
    south, srows, sclear = build_south(cfg)
    west, wrows, wclear = build_end(cfg, "west")
    east, erows, eclear = build_end(cfg, "east")
    north.img.save(os.path.join(d, "north.png"))
    glow.img.save(os.path.join(d, "north_glow.png"))
    south.img.save(os.path.join(d, "south.png"))
    west.img.save(os.path.join(d, "west.png"))
    east.img.save(os.path.join(d, "east.png"))
    build_snow(cfg, roof_y).img.save(os.path.join(d, "snow.png"))
    for lt in ("day", "evening", "night"):
        build_preview(cfg, lt).convert("RGB").save(os.path.join(d, "preview_%s.png" % lt))
    lines = ["-- Generated by tools/generate_stadium_art.py (%s). Do not edit by hand." % sid,
             "return {",
             '  id = "%s", name = "%s", arch = "%s", env = "%s", capacity = %d,' % (sid, cfg["name"], cfg["arch"], cfg["env"], cfg["capacity"]),
             '  roof = "%s", tiers = %d, density = %s, roofY = %s,' % (cfg["roof"], cfg["tiers"], cfg["density"], roof_y),
             "  rows = {"]
    lines += lua_rows(nrows + srows + wrows + erows)
    lines += ["  },", "  clear = {"]
    lines += lua_rows(nclear + sclear + wclear + eclear)
    lines += ["  },", "}", ""]
    with open(os.path.join(d, "layout.lua"), "w") as f:
        f.write("\n".join(lines))
    print("built", sid, "rows=%d" % len(nrows + srows + wrows + erows))


def build_mountain_venue():
    """assets/venues/mountain.png: original alpine ground (snow peaks, pine forest, timber fence)."""
    VW_, VH_ = 480, 270
    img = Image.new("RGBA", (VW_, VH_))
    d = ImageDraw.Draw(img)
    rnd = random.Random(7)
    for y in range(VH_):
        d.line([(0, y), (VW_, y)], fill=mix(rgb("#3d86d6"), rgb("#bfe0f6"), min(1, y / 130)))
    for cx, cy, r in ((70, 34, 16), (100, 30, 20), (128, 36, 14), (330, 44, 14), (356, 38, 19), (384, 46, 12)):
        d.ellipse([cx - r * 1.6, cy - r * 0.7, cx + r * 1.6, cy + r * 0.7], fill=(248, 251, 255, 255))
    def ridge(base, amp, freq, phase, col, snow=None):
        pts = [(0, VH_)]
        tops = []
        for x in range(0, VW_ + 4, 4):
            y = base - amp * (0.55 * abs(math.sin(x * freq + phase)) + 0.45 * abs(math.sin(x * freq * 2.3 + phase * 1.7)))
            pts.append((x, y)); tops.append((x, y))
        pts.append((VW_, VH_))
        d.polygon(pts, fill=col)
        if snow:
            for x, y in tops:
                if y < base - amp * 0.55:
                    depth = (base - amp * 0.55 - y)
                    d.polygon([(x - 2, y), (x + 3, y), (x + 2, y + depth * 0.8), (x - 1, y + depth * 0.6)], fill=snow)
    ridge(120, 75, 0.011, 0.4, rgb("#7d93b5"), rgb("#f4f8fc"))
    ridge(140, 55, 0.016, 2.1, rgb("#5c7396"), rgb("#e6eef7"))
    ridge(165, 30, 0.021, 4.0, rgb("#3f6b45"))
    # pine forest band
    for layer, (y0, col) in enumerate(((172, "#2f5a36"), (182, "#264d2e"), (190, "#1f4226"))):
        for x in range(-6, VW_ + 6, 7 - layer):
            h = rnd.randint(14, 26) + layer * 4
            xx = x + rnd.randint(-2, 2)
            d.polygon([(xx, y0 - h), (xx - 5 - layer, y0 + 4), (xx + 5 + layer, y0 + 4)], fill=rgb(col))
    # big foreground pines at the sides
    for x, top in ((22, 60), (452, 64), (46, 96), (430, 100)):
        for k in range(5):
            yy = top + k * 20
            w = 8 + k * 6
            d.polygon([(x, yy - 6), (x - w, yy + 22), (x + w, yy + 22)], fill=rgb("#1d4a29") if k % 2 else rgb("#24572f"))
        d.rectangle([x - 2, min(top + 100, 190), x + 2, 205], fill=rgb("#5a3b22"))
    # pitch
    d.rectangle([0, 196, VW_, VH_], fill=rgb("#4f9a3c"))
    for k in range(0, VW_, 40):
        if (k // 40) % 2:
            d.polygon([(k, 196), (k + 40, 196), (k + 40 + (k - 240) * 0.25, VH_), (k + (k - 240) * 0.25, VH_)], fill=rgb("#5aa845"))
    white = rgb("#f2f6ee")
    d.line([(60, 204), (420, 204)], fill=white); d.line([(0, 262), (VW_, 262)], fill=white)
    d.line([(60, 204), (0, 250)], fill=white); d.line([(420, 204), (VW_, 250)], fill=white)
    d.line([(240, 204), (240, 262)], fill=white)
    d.ellipse([200, 222, 280, 246], outline=white)
    for gx, sgn in ((38, -1), (442, 1)):
        d.rectangle([gx - 10, 204, gx + 10, 230], outline=white)
        for yy in range(206, 230, 3):
            d.line([(gx - 9, yy), (gx + 9, yy)], fill=rgb("#cfd6cc"))
    # timber fence along the far touchline
    for x in range(0, VW_, 12):
        d.rectangle([x, 186, x + 2, 199], fill=rgb("#7a5230"))
    d.rectangle([0, 189, VW_, 190], fill=rgb("#8d6038")); d.rectangle([0, 194, VW_, 195], fill=rgb("#8d6038"))
    img.convert("RGB").save(os.path.join(ROOT, "assets", "venues", "mountain.png"))


def main():
    if sys.argv[1:] == ["mountain_venue"]:
        return build_mountain_venue()
    ids = sys.argv[1:] or list(STADIUMS.keys())
    n = build_atlas()
    print("atlas variants", n)
    for sid in ids:
        build_stadium(sid)


if __name__ == "__main__":
    main()
