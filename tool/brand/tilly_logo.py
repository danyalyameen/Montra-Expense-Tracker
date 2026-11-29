"""Writes the Tilly logo SVGs into assets/brand/.

One geometry for everything (1024 grid): a budget ring in three segments
around a T whose crossbar rises to the right. The Flutter painter
(lib/core/design_system/brand/tilly_logo.dart) uses the same numbers.
Run from the repo root:
  python3 tool/brand/tilly_logo.py && node tool/brand/render_icons.js
"""
import math, pathlib

OUT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "brand"
RING_R, RING_W = 296, 76
SEGMENTS = [(-78, 138, 1.0), (158, 214, 0.6), (232, 262, 0.32)]
BAR_CX, BAR_CY, BAR_W, BAR_H, BAR_ANGLE = 514, 425, 252, 74, -7
STEM_X, STEM_TOP, STEM_W, STEM_BOTTOM, RADIUS = 475, 440, 78, 646, 24
TOP, BOTTOM = "#0E8F7D", "#0A6B5E"

def arc(a0, a1):
    p = lambda a: (512 + RING_R * math.cos(math.radians(a)), 512 + RING_R * math.sin(math.radians(a)))
    (x0, y0), (x1, y1) = p(a0), p(a1)
    large = 1 if (a1 - a0) % 360 > 180 else 0
    return f"M{x0:.1f} {y0:.1f} A{RING_R} {RING_R} 0 {large} 1 {x1:.1f} {y1:.1f}"

def mark(color="#fff", fade=True):
    ring = "".join(
        f'<path d="{arc(a0, a1)}" fill="none" stroke="{color}" stroke-opacity="{op if fade else 1}" '
        f'stroke-width="{RING_W}" stroke-linecap="round"/>' for a0, a1, op in SEGMENTS)
    bar = (f'<rect x="{BAR_CX - BAR_W / 2}" y="{BAR_CY - BAR_H / 2}" width="{BAR_W}" height="{BAR_H}" '
           f'rx="{RADIUS}" fill="{color}" transform="rotate({BAR_ANGLE} {BAR_CX} {BAR_CY})"/>')
    stem = (f'<rect x="{STEM_X}" y="{STEM_TOP}" width="{STEM_W}" height="{STEM_BOTTOM - STEM_TOP}" '
            f'rx="{RADIUS}" fill="{color}"/>')
    return ring + stem + bar

GRAD = (f'<defs><linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{TOP}"/>'
        f'<stop offset="1" stop-color="{BOTTOM}"/></linearGradient></defs>')

def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">{GRAD}{body}</svg>\n'

def scaled(body, s):
    return f'<g transform="translate(512 512) scale({s}) translate(-512 -512)">{body}</g>'

FILES = {
    "tilly_icon.svg": svg(f'<rect width="1024" height="1024" rx="230" fill="url(#bg)"/>{mark()}'),
    "tilly_icon_square.svg": svg(f'<rect width="1024" height="1024" fill="url(#bg)"/>{mark()}'),
    "tilly_adaptive_foreground.svg": svg(scaled(mark(), 0.78)),
    "tilly_adaptive_background.svg": svg('<rect width="1024" height="1024" fill="url(#bg)"/>'),
    "tilly_adaptive_monochrome.svg": svg(scaled(mark(fade=False), 0.78)),
    "tilly_mark_white.svg": svg(mark()),
    "tilly_mark_teal.svg": svg(mark("#0B8574")),
}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, content in FILES.items():
        (OUT / name).write_text(content)
    print("wrote", ", ".join(FILES))
