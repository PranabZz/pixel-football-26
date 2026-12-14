#!/usr/bin/env python3
"""Generate the original vector SVG source suite and transparent PNG exports
for PIXEL FOOTBALL 26 (Premium International Football Broadcast identity)."""
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_DIR = os.path.join(ROOT, "assets", "brand", "src")
OUT_DIR = os.path.join(ROOT, "assets", "brand", "logo")
os.makedirs(SRC_DIR, exist_ok=True)
os.makedirs(OUT_DIR, exist_ok=True)


def emblem_group(tx=0, ty=0, scale=1.0, mode="color"):
    """Original faceted stadium-shield + split pitch meridian + upward chevron emblem.
    Coordinates centered in 160x180 local box."""
    if mode == "mono_light":
        outer = "#FFFFFF"
        inner_fill = "none"
        stroke_inner = "#FFFFFF"
        accent = "#FFFFFF"
        cut = "#FFFFFF"
        shield_bg = "none"
    elif mode == "mono_dark":
        outer = "#0B1324"
        inner_fill = "none"
        stroke_inner = "#0B1324"
        accent = "#0B1324"
        cut = "#0B1324"
        shield_bg = "none"
    else:
        outer = "#E5B84B"       # Championship Gold
        inner_fill = "#0D182E"  # Deep Obsidian Navy
        stroke_inner = "#F4F7FC"
        accent = "#D62839"      # International Crimson
        cut = "#E5B84B"
        shield_bg = "#0B1324"

    if mode in ("mono_light", "mono_dark"):
        return f'''
  <g transform="translate({tx},{ty}) scale({scale})">
    <!-- Outer architectural stadium-crest shield -->
    <polygon points="80,8 146,32 138,116 80,170 22,116 14,32"
             fill="none" stroke="{outer}" stroke-width="8" stroke-linejoin="miter"/>
    <!-- Twin stadium roof crown bars -->
    <polygon points="34,26 76,12 76,22 38,34" fill="{outer}"/>
    <polygon points="126,26 84,12 84,22 122,34" fill="{outer}"/>
    <!-- Pitch meridian & center circle -->
    <line x1="80" y1="36" x2="80" y2="148" stroke="{outer}" stroke-width="5"/>
    <circle cx="80" cy="86" r="24" fill="none" stroke="{outer}" stroke-width="6"/>
    <circle cx="80" cy="86" r="5" fill="{outer}"/>
    <!-- Forward momentum chevron -->
    <polyline points="42,114 80,144 118,114" fill="none" stroke="{outer}" stroke-width="7" stroke-linecap="square" stroke-linejoin="miter"/>
    <!-- Side stadium tier ribs -->
    <line x1="30" y1="54" x2="48" y2="54" stroke="{outer}" stroke-width="5"/>
    <line x1="112" y1="54" x2="130" y2="54" stroke="{outer}" stroke-width="5"/>
    <line x1="32" y1="70" x2="44" y2="70" stroke="{outer}" stroke-width="4"/>
    <line x1="116" y1="70" x2="128" y2="70" stroke="{outer}" stroke-width="4"/>
  </g>'''

    return f'''
  <g transform="translate({tx},{ty}) scale({scale})">
    <!-- Solid obsidian stadium shield base -->
    <polygon points="80,6 148,30 140,118 80,172 20,118 12,30"
             fill="{shield_bg}" stroke="{outer}" stroke-width="6" stroke-linejoin="miter"/>
    <!-- Subtle inner architectural bevel -->
    <polygon points="80,16 138,36 131,113 80,160 29,113 22,36"
             fill="{inner_fill}" stroke="#233658" stroke-width="2"/>
    <!-- Twin stadium roof crowns -->
    <polygon points="28,32 76,15 76,25 32,40" fill="{outer}"/>
    <polygon points="132,32 84,15 84,25 128,40" fill="{outer}"/>
    <!-- Pitch meridian & center circle -->
    <line x1="80" y1="32" x2="80" y2="146" stroke="#2D466F" stroke-width="4"/>
    <circle cx="80" cy="84" r="24" fill="none" stroke="{stroke_inner}" stroke-width="5.5"/>
    <circle cx="80" cy="84" r="5.5" fill="{outer}"/>
    <!-- Crimson international competition stripe -->
    <polygon points="34,104 80,138 126,104 126,115 80,150 34,115" fill="{accent}"/>
    <!-- Gold precision chevron highlight -->
    <polyline points="42,102 80,131 118,102" fill="none" stroke="{cut}" stroke-width="3.5" stroke-linejoin="miter"/>
    <!-- Stadium tier architectural ribs -->
    <line x1="28" y1="54" x2="48" y2="54" stroke="{stroke_inner}" stroke-width="4" opacity="0.88"/>
    <line x1="112" y1="54" x2="132" y2="54" stroke="{stroke_inner}" stroke-width="4" opacity="0.88"/>
    <line x1="30" y1="68" x2="44" y2="68" stroke="{outer}" stroke-width="3.5" opacity="0.85"/>
    <line x1="116" y1="68" x2="130" y2="68" stroke="{outer}" stroke-width="3.5" opacity="0.85"/>
  </g>'''


FONT = "Helvetica Neue, Arial Narrow, Arial, sans-serif"

SVGS = {
    # 1. Primary Logo — Emblem + Full Game Title (stacked editorial lockup for Main Menu)
    "logo_primary": (840, 260, f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 840 260" width="840" height="260">
  {emblem_group(22, 34, 1.08, "color")}
  <!-- Editorial vertical divider -->
  <rect x="212" y="48" width="3" height="164" fill="#E5B84B" opacity="0.85"/>
  <!-- Main title typography -->
  <text x="238" y="114" font-family="{FONT}" font-size="68" font-weight="900" letter-spacing="6" fill="#F6F8FC">PIXEL</text>
  <text x="238" y="182" font-family="{FONT}" font-size="68" font-weight="900" letter-spacing="5" fill="#F6F8FC">FOOTBALL</text>
  <!-- Crisp '26' championship numeral badge -->
  <rect x="658" y="126" width="118" height="62" rx="4" fill="#E5B84B"/>
  <rect x="662" y="130" width="110" height="54" rx="2" fill="none" stroke="#0B1324" stroke-width="2.5"/>
  <text x="717" y="174" text-anchor="middle" font-family="{FONT}" font-size="48" font-weight="900" letter-spacing="2" fill="#0B1324">26</text>
  <!-- Subtle editorial subtitle -->
  <rect x="240" y="198" width="52" height="4" fill="#D62839"/>
  <text x="304" y="206" font-family="{FONT}" font-size="18" font-weight="700" letter-spacing="6" fill="#C9D6EA">INTERNATIONAL EDITION</text>
</svg>'''),

    # 2. Emblem-Only Logo (for small UI, HUD bug, icons)
    "logo_emblem": (256, 256, f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">
  {emblem_group(24, 16, 1.30, "color")}
</svg>'''),

    # 3. Horizontal Logo (for broadcast overlays, pre-match, halftime & full-time headers)
    "logo_horizontal": (920, 140, f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 920 140" width="920" height="140">
  {emblem_group(12, 8, 0.69, "color")}
  <rect x="136" y="26" width="3" height="88" fill="#E5B84B"/>
  <text x="158" y="84" font-family="{FONT}" font-size="54" font-weight="900" letter-spacing="5" fill="#F6F8FC">PIXEL FOOTBALL</text>
  <rect x="742" y="34" width="96" height="66" rx="4" fill="#E5B84B"/>
  <text x="790" y="83" text-anchor="middle" font-family="{FONT}" font-size="46" font-weight="900" letter-spacing="2" fill="#0B1324">26</text>
  <rect x="160" y="98" width="44" height="3.5" fill="#D62839"/>
  <text x="216" y="106" font-family="{FONT}" font-size="15" font-weight="700" letter-spacing="5" fill="#B8C7DE">WORLD BROADCAST</text>
</svg>'''),

    # 4. Monochrome Light (pure white on transparent for dark photography)
    "logo_mono_light": (920, 140, f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 920 140" width="920" height="140">
  {emblem_group(12, 8, 0.69, "mono_light")}
  <rect x="136" y="28" width="3" height="84" fill="#FFFFFF" opacity="0.75"/>
  <text x="158" y="86" font-family="{FONT}" font-size="54" font-weight="900" letter-spacing="5" fill="#FFFFFF">PIXEL FOOTBALL</text>
  <rect x="742" y="36" width="96" height="62" rx="4" fill="none" stroke="#FFFFFF" stroke-width="5"/>
  <text x="790" y="83" text-anchor="middle" font-family="{FONT}" font-size="44" font-weight="900" letter-spacing="2" fill="#FFFFFF">26</text>
</svg>'''),

    # 5. Monochrome Dark (deep obsidian on transparent for light surfaces)
    "logo_mono_dark": (920, 140, f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 920 140" width="920" height="140">
  {emblem_group(12, 8, 0.69, "mono_dark")}
  <rect x="136" y="28" width="3" height="84" fill="#0B1324" opacity="0.75"/>
  <text x="158" y="86" font-family="{FONT}" font-size="54" font-weight="900" letter-spacing="5" fill="#0B1324">PIXEL FOOTBALL</text>
  <rect x="742" y="36" width="96" height="62" rx="4" fill="none" stroke="#0B1324" stroke-width="5"/>
  <text x="790" y="83" text-anchor="middle" font-family="{FONT}" font-size="44" font-weight="900" letter-spacing="2" fill="#0B1324">26</text>
</svg>'''),

    # 6. Monochrome Light Emblem-Only (clean live broadcast corner watermark)
    "logo_emblem_mono_light": (256, 256, f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">
  {emblem_group(24, 16, 1.30, "mono_light")}
</svg>'''),
}

for name, (w, h, svg) in SVGS.items():
    svg_path = os.path.join(SRC_DIR, f"{name}.svg")
    png_path = os.path.join(OUT_DIR, f"{name}.png")
    with open(svg_path, "w", encoding="utf-8") as f:
        f.write(svg.strip() + "\n")
    subprocess.run(
        ["rsvg-convert", "-w", str(w), "-h", str(h), "-o", png_path, svg_path],
        check=True,
    )
    print(f"OK: {name}.svg -> {name}.png ({w}x{h})")
