#!/usr/bin/env python3
"""Generate OpenVault logo 1A assets from one geometry.

1A: royal-blue (#003BC3) rounded square, white split-O (two thick C arcs
separated by a vertical slit) and a small white centre dot.
Variants keep the same mark: Default (blue/white), Toi gian / stealth
(slate/white), Titan (silver/blue).

Usage: python generate_logo.py [repo_root]   (default: two levels up)
Requires Pillow.
"""
import math, struct, sys
from pathlib import Path
from PIL import Image, ImageDraw

BLUE = (0, 59, 195)        # #003BC3
WHITE = (255, 255, 255)
STEALTH = (51, 65, 85)     # #334155 slate
TITAN = (185, 196, 214)    # #B9C4D6 silver
VARIANTS = {  # name -> (tile, mark)
    "default": (BLUE, WHITE),
    "stealth": (STEALTH, WHITE),
    "titan": (TITAN, BLUE),
}
# Mark proportions, relative to outer radius R (adaptive-icon units:
# R=26, inner r=15, half-slit=3, dot r=4.5 on a 108 canvas).
INNER, HALF_SLIT, DOT = 15/26, 3/26, 4.5/26
TILE_MARK = 0.58   # mark diameter / tile size for tile artwork
CORNER = 0.22      # tile corner radius / tile size
SS = 4             # supersampling

def mark_mask(size, R):
    """Alpha mask of the split-O + dot, centred, outer radius R."""
    s = size * SS
    m = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(m)
    c, Rr = s/2, R*SS
    d.ellipse([c-Rr, c-Rr, c+Rr, c+Rr], fill=255)
    r = Rr*INNER
    d.ellipse([c-r, c-r, c+r, c+r], fill=0)
    hs = Rr*HALF_SLIT
    d.rectangle([c-hs, 0, c+hs, s], fill=0)          # vertical slit
    dr = Rr*DOT
    d.ellipse([c-dr, c-dr, c+dr, c+dr], fill=255)   # centre dot
    return m.resize((size, size), Image.LANCZOS)

def tile(size, tile_rgb, mark_rgb, rounded=True):
    s = size * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if rounded:
        d.rounded_rectangle([0, 0, s-1, s-1], radius=s*CORNER,
                            fill=tile_rgb + (255,))
    else:
        d.rectangle([0, 0, s, s], fill=tile_rgb + (255,))
    img = img.resize((size, size), Image.LANCZOS)
    mask = mark_mask(size, size*TILE_MARK/2)
    img.paste(Image.new("RGBA", (size, size), mark_rgb + (255,)), (0, 0), mask)
    return img

def save(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    print(" ", path)

def arc_paths(c, R):
    """Left/right C-arc + dot path data (SVG/Android vector syntax)."""
    r, hs, dr = R*INNER, R*HALF_SLIT, R*DOT
    yo, yi = math.sqrt(R*R-hs*hs), math.sqrt(r*r-hs*hs)
    f = lambda v: f"{v:.2f}"
    left = (f"M{f(c-hs)},{f(c-yo)} A{f(R)},{f(R)} 0 0,0 {f(c-hs)},{f(c+yo)} "
            f"L{f(c-hs)},{f(c+yi)} A{f(r)},{f(r)} 0 0,1 {f(c-hs)},{f(c-yi)} Z")
    right = (f"M{f(c+hs)},{f(c-yo)} A{f(R)},{f(R)} 0 0,1 {f(c+hs)},{f(c+yo)} "
             f"L{f(c+hs)},{f(c+yi)} A{f(r)},{f(r)} 0 0,0 {f(c+hs)},{f(c-yi)} Z")
    dot = f"M{f(c)},{f(c-dr)} A{f(dr)},{f(dr)} 0 1,1 {f(c-0.01)},{f(c-dr)} Z"
    return left, right, dot

def hexc(rgb): return "#%02X%02X%02X" % rgb

def android_vector(paths_colors, viewport=108, dp=108, comment=""):
    body = "\n".join(
        f'    <path android:fillColor="{hexc(col)}" android:pathData="{p}" />'
        for p, col in paths_colors)
    return (f'<?xml version="1.0" encoding="utf-8"?>\n<!-- {comment} -->\n'
            f'<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            f'    android:width="{dp}dp"\n    android:height="{dp}dp"\n'
            f'    android:viewportWidth="{viewport}"\n'
            f'    android:viewportHeight="{viewport}">\n{body}\n</vector>\n')

def main():
    root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else \
        Path(__file__).resolve().parents[2]
    app = root / "apps/openvault_app"
    res = app / "android/app/src/main/res"
    (res/"drawable").mkdir(parents=True, exist_ok=True)
    (res/"mipmap-anydpi-v26").mkdir(parents=True, exist_ok=True)
    print("repo:", root)

    # --- SVG master (source of truth alongside this script) ---
    left, right, dot = arc_paths(512, 512*TILE_MARK)
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">\n'
           f'  <!-- OpenVault logo 1A: royal blue rounded square, white '
           f'split-O, centre dot -->\n'
           f'  <rect width="1024" height="1024" rx="{1024*CORNER:.0f}" '
           f'fill="{hexc(BLUE)}"/>\n'
           f'  <path fill="{hexc(WHITE)}" d="{left}"/>\n'
           f'  <path fill="{hexc(WHITE)}" d="{right}"/>\n'
           f'  <path fill="{hexc(WHITE)}" d="{dot}"/>\n</svg>\n')
    p = app / "assets/images/openvault_logo.svg"
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(svg); print(" ", p)

    # --- In-app assets (splash/unlock/Home/About + variant previews) ---
    save(tile(1024, *VARIANTS["default"]), app/"assets/images/openvault_logo.png")
    save(tile(512, *VARIANTS["stealth"]),
         app/"assets/images/openvault_logo_stealth.png")
    save(tile(512, *VARIANTS["titan"]),
         app/"assets/images/openvault_logo_titan.png")

    # --- Android adaptive icon: solid background + mark foreground ---
    # Mark R=26/108 keeps it inside the 66dp safe zone.
    fg = {"default": "ic_launcher_foreground",
          "stealth": "ic_launcher_foreground_stealth",
          "titan": "ic_launcher_foreground_aurora"}
    bg = {"default": "ic_launcher_background",
          "stealth": "ic_launcher_background_stealth",
          "titan": "ic_launcher_background_aurora"}
    paths = arc_paths(54, 26)
    for name, (tile_rgb, mark_rgb) in VARIANTS.items():
        (res/"drawable"/f"{bg[name]}.xml").write_text(android_vector(
            [("M0,0h108v108h-108z", tile_rgb)],
            comment=f"Logo 1A {name} adaptive background (solid)."))
        (res/"drawable"/f"{fg[name]}.xml").write_text(android_vector(
            [(p, mark_rgb) for p in paths],
            comment=f"Logo 1A {name} split-O foreground, safe-zone sized."))
        print(" ", bg[name], fg[name])
    # Monochrome (themed icons): alpha-only mark, system applies tint.
    (res/"drawable/ic_launcher_monochrome.xml").write_text(android_vector(
        [(p, (0, 0, 0)) for p in paths],
        comment="Logo 1A monochrome layer for themed icons."))
    for name in VARIANTS:
        suffix = {"default": "", "stealth": "_stealth", "titan": "_aurora"}[name]
        for rnd in ("", "_round"):
            xml = ('<?xml version="1.0" encoding="utf-8"?>\n'
                   '<adaptive-icon xmlns:android='
                   '"http://schemas.android.com/apk/res/android">\n'
                   f'    <background android:drawable="@drawable/{bg[name]}" />\n'
                   f'    <foreground android:drawable="@drawable/{fg[name]}" />\n'
                   '    <monochrome android:drawable='
                   '"@drawable/ic_launcher_monochrome" />\n</adaptive-icon>\n')
            (res/f"mipmap-anydpi-v26/ic_launcher{suffix}{rnd}.xml").write_text(xml)
    print("  adaptive-icon xml x6")

    # --- Splash vector (72 viewport, 112dp; matches Flutter splash) ---
    sp = arc_paths(36, 36*TILE_MARK)
    tile_path = (f"M{72*CORNER:.2f},0 H{72-72*CORNER:.2f} "
                 f"A{72*CORNER:.2f},{72*CORNER:.2f} 0 0,1 72,{72*CORNER:.2f} "
                 f"V{72-72*CORNER:.2f} A{72*CORNER:.2f},{72*CORNER:.2f} 0 0,1 "
                 f"{72-72*CORNER:.2f},72 H{72*CORNER:.2f} "
                 f"A{72*CORNER:.2f},{72*CORNER:.2f} 0 0,1 0,{72-72*CORNER:.2f} "
                 f"V{72*CORNER:.2f} A{72*CORNER:.2f},{72*CORNER:.2f} 0 0,1 "
                 f"{72*CORNER:.2f},0 Z")
    (res/"drawable/splash_logo.xml").write_text(android_vector(
        [(tile_path, BLUE)] + [(p, WHITE) for p in sp],
        viewport=72, dp=112, comment="Logo 1A splash (matches in-app asset)."))
    print("  splash_logo.xml")

    # --- Legacy mipmap PNGs (pre-adaptive launchers) ---
    for dpi, size in [("mdpi",48),("hdpi",72),("xhdpi",96),
                      ("xxhdpi",144),("xxxhdpi",192)]:
        for name, suffix in [("default",""),("stealth","_stealth"),
                             ("titan","_aurora")]:
            save(tile(size, *VARIANTS[name]),
                 res/f"mipmap-{dpi}/ic_launcher{suffix}.png")

    # --- iOS (full-bleed, no alpha) / macOS / docs ---
    ios = app/"ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for f in sorted(ios.glob("*.png")):
        with Image.open(f) as im: size = im.width
        save(tile(size, *VARIANTS["default"], rounded=False).convert("RGB"), f)
    mac = app/"macos/Runner/Assets.xcassets/AppIcon.appiconset"
    for f in sorted(mac.glob("*.png")):
        with Image.open(f) as im: size = im.width
        save(tile(size, *VARIANTS["default"]), f)
    save(tile(256, *VARIANTS["default"]), root/"docs/screenshots/icon.png")

    # --- Windows ICO (PNG-compressed entries) ---
    import io
    sizes = [16, 24, 32, 48, 64, 128, 256]
    blobs = []
    for s in sizes:
        buf = io.BytesIO(); tile(s, *VARIANTS["default"]).save(buf, "PNG")
        blobs.append(buf.getvalue())
    ico = app/"windows/runner/resources/app_icon.ico"
    with open(ico, "wb") as fh:
        fh.write(struct.pack("<HHH", 0, 1, len(sizes)))
        offset = 6 + 16*len(sizes)
        for s, blob in zip(sizes, blobs):
            fh.write(struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0,
                                 1, 32, len(blob), offset))
            offset += len(blob)
        for blob in blobs: fh.write(blob)
    print(" ", ico)

if __name__ == "__main__":
    main()
