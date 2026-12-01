#!/usr/bin/env python3
"""Génère toutes les icônes de l'appli (Android, Windows, Linux) à partir d'un seul dessin.

Motif « Galet » : le disque clair du minuteur, entouré d'un anneau avec un arc de progression
braise, sur une tuile sombre bordée d'un liseré clair (visible sur fond clair comme sur fond
sombre). Les petites tailles (≤ 32 px) ont des traits épaissis pour rester lisibles.

Usage : python3 tool/make_icons.py          (depuis la racine du dépôt ; nécessite Pillow)
"""
import os
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

# Couleurs du thème Galet (voir lib/ui/theme.dart).
GROUND_TOP = (0x1C, 0x1F, 0x2A)
GROUND_BOTTOM = (0x11, 0x13, 0x19)
RIM = (0x3A, 0x3F, 0x52)
TRACK = (0x34, 0x39, 0x49)
BRAISE = (0xFF, 0x6A, 0x4A)
DISC = (0xF1, 0xEF, 0xF5)
SHADOW = (0x0A, 0x0B, 0x0F)
GROUND_FLAT = '#1E212B'  # fond de l'icône adaptative, un peu plus clair que le thème pour se détacher d'un fond noir

PROGRESS = 0.72  # part de l'anneau couverte par l'arc braise
SS = 4  # suréchantillonnage pour l'anticrénelage


def _arc(d, cx, cy, r, w, frac, color):
    """Arc épais à extrémités arrondies, depuis midi dans le sens horaire."""
    box = (cx - r, cy - r, cx + r, cy + r)
    start, end = -90.0, -90.0 + 360.0 * frac
    d.arc(box, start, end, fill=color, width=int(w))
    import math
    for a in (start, end):
        rad = math.radians(a)
        # PIL dessine le trait vers l'intérieur du cadre : son axe est à r - w/2.
        mr = r - w / 2
        x, y = cx + mr * math.cos(rad), cy + mr * math.sin(rad)
        d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=color)


def _motif(d, cx, cy, ring_outer, stroke, disc_r, mono=False):
    """Anneau (piste + arc) et disque central. `mono` : silhouette blanche (icône Android thémée)."""
    track = (255, 255, 255, 90) if mono else TRACK
    arc = (255, 255, 255, 255) if mono else BRAISE
    disc = (255, 255, 255, 255) if mono else DISC
    box = (cx - ring_outer, cy - ring_outer, cx + ring_outer, cy + ring_outer)
    d.ellipse(box, outline=track, width=int(stroke))
    _arc(d, cx, cy, ring_outer, stroke, PROGRESS, arc)
    if not mono:
        off = disc_r * 0.06  # ombre douce sous le disque
        d.ellipse((cx - disc_r, cy - disc_r + off, cx + disc_r, cy + disc_r + off), fill=SHADOW)
    d.ellipse((cx - disc_r, cy - disc_r, cx + disc_r, cy + disc_r), fill=disc)


def full_icon(size):
    """Icône complète (tuile + motif), fond transparent autour de la tuile."""
    n = size * SS
    small = size <= 32
    inset = 0 if small else round(n * 0.06)
    tile = n - 2 * inset
    radius = tile * 0.24

    img = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    # Tuile en dégradé vertical, découpée en carré arrondi.
    grad = Image.new('RGBA', (n, n))
    gd = ImageDraw.Draw(grad)
    for y in range(n):
        t = y / max(1, n - 1)
        c = tuple(round(GROUND_TOP[i] + (GROUND_BOTTOM[i] - GROUND_TOP[i]) * t) for i in range(3))
        gd.line((0, y, n, y), fill=c + (255,))
    mask = Image.new('L', (n, n), 0)
    ImageDraw.Draw(mask).rounded_rectangle((inset, inset, n - inset - 1, n - inset - 1), radius, fill=255)
    img.paste(grad, (0, 0), mask)

    d = ImageDraw.Draw(img)
    rim_w = max(SS, tile * (0.035 if small else 0.018))
    d.rounded_rectangle((inset, inset, n - inset - 1, n - inset - 1), radius, outline=RIM, width=int(rim_w))

    c = n / 2
    if small:
        _motif(d, c, c, tile * 0.40, tile * 0.13, tile * 0.20)
    else:
        _motif(d, c, c, tile * 0.355, tile * 0.075, tile * 0.235)
    return img.resize((size, size), Image.LANCZOS)


def adaptive_layer(size, mono=False):
    """Calque avant d'une icône adaptative Android (108 dp, motif dans la zone sûre de 66 dp)."""
    n = size * SS
    img = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = n / 2
    ring_outer = n * 0.29
    _motif(d, c, c, ring_outer, n * 0.062, n * 0.19, mono=mono)
    return img.resize((size, size), Image.LANCZOS)


def write(path, img):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    print('écrit', path.relative_to(ROOT))


def main():
    res = Path('android/app/src/main/res')
    # Icône « legacy » (Android < 8) : tuile complète.
    for folder, px in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)):
        write(res / f'mipmap-{folder}/ic_launcher.png', full_icon(px))
    # Icône adaptative (Android 8+) et monochrome (icônes thémées, Android 13+).
    for folder, px in (('mdpi', 108), ('hdpi', 162), ('xhdpi', 216), ('xxhdpi', 324), ('xxxhdpi', 432)):
        write(res / f'mipmap-{folder}/ic_launcher_foreground.png', adaptive_layer(px))
        write(res / f'mipmap-{folder}/ic_launcher_monochrome.png', adaptive_layer(px, mono=True))
    (ROOT / res / 'mipmap-anydpi-v26').mkdir(parents=True, exist_ok=True)
    (ROOT / res / 'mipmap-anydpi-v26/ic_launcher.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
        '</adaptive-icon>\n')
    (ROOT / res / 'values').mkdir(parents=True, exist_ok=True)
    (ROOT / res / 'values/ic_launcher_background.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources>\n'
        f'    <color name="ic_launcher_background">{GROUND_FLAT}</color>\n'
        '</resources>\n')
    print('écrit', res / 'mipmap-anydpi-v26/ic_launcher.xml', 'et values/ic_launcher_background.xml')

    # Windows : un .ico multi-tailles, chaque taille dessinée pour elle-même.
    sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    imgs = [full_icon(s) for s in sizes]
    ico = ROOT / 'windows/runner/resources/app_icon.ico'
    imgs[-1].save(ico, format='ICO', sizes=[(s, s) for s in sizes], append_images=imgs[:-1])
    print('écrit', ico.relative_to(ROOT))

    # Linux : icône de fenêtre et d'entrée de bureau.
    write(Path('linux/runner/resources/app_icon.png'), full_icon(256))
    # Aperçu pour le dépôt (README).
    write(Path('assets/icon/app_icon_512.png'), full_icon(512))


if __name__ == '__main__':
    os.chdir(ROOT)
    main()
