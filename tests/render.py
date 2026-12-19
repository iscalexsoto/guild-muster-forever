"""Renders what wowstub.lua sends (py_emit) into a PNG. Taken from the SoulscraftUI harness."""
import colorsys
import os
import re
import zlib

from PIL import Image, ImageChops, ImageDraw, ImageFont

SCALE = 2
SCREEN = (1600, 900)
OUT = "."

# ----------------------------------------------------------------------------- fonts and text

FALLBACK = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
_fonts = {}


def font_file(path):
    return FALLBACK


def font(path, size, scale=1):
    key = (path, size, scale)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(font_file(path), max(4, round(size * scale)))
    return _fonts[key]


CODE = re.compile(r"\|c([0-9a-fA-F]{8})|\|r|\|T[^|]*\|t|\|H[^|]*\|h|\|h|\|n")
ATLAS_MARK = re.compile(r"\|A:([^:|]+)[^|]*\|a")
MARK_COLOR = {"tank": "ff5a9bff", "heal": "ff5ae070", "dps": "fff06a55", "Tank": "ff5a9bff", "Healer": "ff5ae070",
              "DPS": "fff06a55", "Leader": "ffffd200"}


def _mark(m):
    name = m.group(1)
    for key, col in MARK_COLOR.items():
        if name.endswith(key):
            return "|c" + col + ("\u265b" if key == "Leader" else "\u25cf") + "|r"
    return "\u25a0"


def segments(text):
    """[(text, colour or None)] with WoW colour codes taken out; inline atlas icons as a dot."""
    text = ATLAS_MARK.sub(_mark, text)
    out, color, pos = [], None, 0
    for m in CODE.finditer(text):
        if m.start() > pos:
            out.append((text[pos:m.start()], color))
        tok = m.group(0)
        if tok.startswith("|c"):
            v = m.group(1)
            color = (int(v[2:4], 16), int(v[4:6], 16), int(v[6:8], 16))
        elif tok == "|r":
            color = None
        elif tok == "|n":
            out.append(("\n", color))
        pos = m.end()
    if pos < len(text):
        out.append((text[pos:], color))
    return out


def layout(text, f, width, wrap):
    """Lines of [(text, colour)]: explicit line breaks, plus word wrap when asked."""
    lines, line, used = [], [], 0.0
    for seg, color in segments(text):
        parts = seg.split("\n")
        for i, part in enumerate(parts):
            if i > 0:
                lines.append(line)
                line, used = [], 0.0
            if not part:
                continue
            if not (wrap and width > 0):
                line.append((part, color))
                used += f.getlength(part)
                continue
            for word in re.findall(r"\s*\S+|\s+", part):
                w = f.getlength(word)
                if used > 0 and used + w > width:
                    lines.append(line)
                    line, used = [], 0.0
                    word = word.lstrip()
                    w = f.getlength(word)
                line.append((word, color))
                used += w
    lines.append(line)
    return lines


def line_height(f):
    a, d = f.getmetrics()
    return a + d


def measure(path, size, text, width, wrap, spacing):
    f = font(path, size)
    lines = layout(text, f, width, wrap)
    w = max((sum(f.getlength(t) for t, _ in ln) for ln in lines), default=0)
    h = len(lines) * line_height(f) + (len(lines) - 1) * spacing
    return w, h


# ----------------------------------------------------------------------------- textures

_tex = {}


def placeholder(key):
    """Icon the pretend game has no art for: a small coloured tile."""
    h = (zlib.crc32(key.encode()) % 360) / 360
    r, g, b = colorsys.hsv_to_rgb(h, 0.45, 0.55)
    im = Image.new("RGBA", (64, 64), (int(r * 255), int(g * 255), int(b * 255), 255))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 63, 63], outline=(20, 16, 12, 255), width=3)
    d.ellipse([18, 14, 46, 42], fill=(int(r * 330) % 256, int(g * 300) % 256, int(b * 280) % 256, 255))
    d.rectangle([22, 40, 42, 54], fill=(int(r * 200), int(g * 200), int(b * 200), 255))
    return im


def _noise(size, base, spread, seed):
    import random
    rnd = random.Random(seed)
    im = Image.new("RGBA", size, base + (255,))
    px = im.load()
    for y in range(size[1]):
        for x in range(size[0]):
            d = rnd.randint(-spread, spread)
            px[x, y] = tuple(max(0, min(255, c + d)) for c in base) + (255,)
    return im


def _vgrad(size, top, bottom, alpha=255):
    im = Image.new("RGBA", size)
    d = ImageDraw.Draw(im)
    for y in range(size[1]):
        t = y / max(1, size[1] - 1)
        d.line([(0, y), (size[0], y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)) + (alpha,))
    return im


ROLE_COL = {"tank": (40, 90, 190), "heal": (40, 150, 60), "dps": (175, 45, 35)}


def _role_icon(kind, big):
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    col = ROLE_COL[kind]
    if big:
        d.ellipse([1, 1, 62, 62], fill=(70, 55, 30, 255))
        d.ellipse([5, 5, 58, 58], fill=(200, 165, 80, 255))
        d.ellipse([9, 9, 54, 54], fill=col + (255,))
    else:
        d.ellipse([4, 4, 59, 59], fill=(30, 25, 20, 255))
        d.ellipse([8, 8, 55, 55], fill=col + (255,))
    w = (245, 240, 230, 255)
    if kind == "tank":
        d.polygon([(20, 20), (44, 20), (44, 34), (32, 46), (20, 34)], fill=w)
    elif kind == "heal":
        d.rectangle([28, 18, 36, 46], fill=w)
        d.rectangle([18, 28, 46, 36], fill=w)
    else:
        d.line([(20, 44), (44, 20)], fill=w, width=6)
        d.line([(22, 30), (34, 42)], fill=w, width=4)
    return im


def _art(path):
    """Simple stand-ins for the game art the Blizzard templates use."""
    p = path.lower()
    if p.endswith("ui-background-rock"):
        return _noise((96, 96), (52, 46, 40), 7, 1)
    if p.endswith("ui-background-marble"):
        return _noise((96, 96), (22, 20, 19), 5, 2)
    if p.startswith("atlas:ui-frame-metal-edge"):
        return _vgrad((16, 16), (128, 124, 118), (78, 74, 70))
    if p == "atlas:ui-frame-metal-header":
        im = _vgrad((64, 23), (96, 92, 88), (44, 42, 40))
        ImageDraw.Draw(im).line([(0, 22), (64, 22)], fill=(150, 146, 140, 255))
        return im
    if p == "atlas:ui-frame-portraitmetal-ring":
        im = Image.new("RGBA", (78, 78), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.ellipse([0, 0, 77, 77], outline=(150, 146, 140, 255), width=6)
        d.ellipse([5, 5, 72, 72], outline=(70, 66, 62, 255), width=3)
        return im
    if p == "atlas:redbutton-exit":
        im = Image.new("RGBA", (28, 28), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rounded_rectangle([4, 4, 23, 23], 4, fill=(150, 25, 15, 255), outline=(60, 10, 5, 255), width=2)
        d.line([(9, 9), (18, 18)], fill=(240, 220, 200, 255), width=3)
        d.line([(18, 9), (9, 18)], fill=(240, 220, 200, 255), width=3)
        return im
    if p.endswith("ui-panel-button-up") or p.endswith("ui-panel-button-disabled"):
        off = p.endswith("disabled")
        im = _vgrad((120, 22), (70, 66, 62) if off else (165, 28, 14), (40, 38, 36) if off else (95, 12, 6))
        d = ImageDraw.Draw(im)
        d.rectangle([0, 0, 119, 21], outline=(30, 20, 15, 255), width=2)
        d.line([(3, 3), (116, 3)], fill=(120, 115, 110, 255) if off else (210, 90, 60, 255))
        return im
    if p == "atlas:ui-panel-button-highlight":
        return Image.new("RGBA", (8, 8), (255, 210, 90, 70))
    if p.endswith("ui-checkbox-up"):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rectangle([5, 5, 26, 26], fill=(18, 16, 14, 255), outline=(150, 140, 120, 255), width=2)
        return im
    if p.endswith("ui-checkbox-check"):
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        ImageDraw.Draw(im).line([(8, 16), (14, 23), (26, 6)], fill=(255, 210, 0, 255), width=4)
        return im
    if p.endswith("common-input-border"):
        im = Image.new("RGBA", (40, 20), (0, 0, 0, 0))
        ImageDraw.Draw(im).rounded_rectangle([0, 1, 39, 18], 3, fill=(8, 8, 8, 230), outline=(110, 105, 95, 255), width=1)
        return im
    if p.endswith("ui-dialogbox-background-dark"):
        return Image.new("RGBA", (8, 8), (6, 6, 8, 235))
    if p.startswith("atlas:dialog-edge"):
        im = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
        ImageDraw.Draw(im).rectangle([1, 1, 6, 6], fill=(150, 140, 120, 255))
        return im
    if p.startswith("atlas:insetframe-edge"):
        return Image.new("RGBA", (4, 4), (8, 7, 6, 255))
    if p == "atlas:common-sidetab":
        im = Image.new("RGBA", (48, 52), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rounded_rectangle([0, 3, 40, 48], 6, fill=(36, 32, 28, 255), outline=(120, 114, 106, 255), width=3)
        return im
    if p == "atlas:common-sidetab-selected":
        im = Image.new("RGBA", (48, 52), (0, 0, 0, 0))
        ImageDraw.Draw(im).rounded_rectangle([1, 4, 39, 47], 6, outline=(255, 205, 60, 255), width=3)
        return im
    for key, kind in (("tank", "tank"), ("healer", "heal"), ("heal", "heal"), ("dps", "dps")):
        if p.startswith("atlas:ui-lfg-roleicon-") and p.endswith(key):
            return _role_icon(kind, True)
        if p.startswith("atlas:groupfinder-icon-role-large-") and p.endswith(key):
            return _role_icon(kind, False)
    if p == "atlas:ui-lfg-roleicon-leader":
        im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        ImageDraw.Draw(im).polygon([(4, 24), (6, 10), (11, 17), (16, 6), (21, 17), (26, 10), (28, 24)], fill=(255, 205, 40, 255))
        return im
    if p.endswith("ui-questtitlehighlight"):
        return Image.new("RGBA", (8, 8), (255, 220, 120, 90))
    return None


def texture(path):
    if path not in _tex:
        if path.endswith("WHITE8X8"):
            _tex[path] = Image.new("RGBA", (8, 8), (255, 255, 255, 255))
        else:
            _tex[path] = _art(path) or placeholder(path)
    return _tex[path]


# ----------------------------------------------------------------------------- picture

class Picture:
    def __init__(self):
        self.items = []

    def emit(self, *a):
        self.items.append(a)

    def render(self, name, crop=None, background=True):
        W, H = SCREEN[0] * SCALE, SCREEN[1] * SCALE
        if background:
            # a pretend game world: so the torn edge and anything transparent can be seen
            im = Image.new("RGBA", (W, H))
            d = ImageDraw.Draw(im)
            for y in range(0, H, 4):
                t = y / H
                d.rectangle([0, y, W, y + 4], fill=(int(70 + 40 * t), int(110 - 20 * t), int(120 - 70 * t), 255))
            for i in range(0, W, 160):
                d.polygon([(i, H * 0.75), (i + 80, H * 0.35 + (i % 320) * 0.2), (i + 160, H * 0.75)], fill=(48, 74, 58, 255))
        else:
            im = Image.new("RGBA", (W, H), (0, 0, 0, 255))

        def box(l, b, r, t):
            return round(l * SCALE), round((SCREEN[1] - t) * SCALE), round(r * SCALE), round((SCREEN[1] - b) * SCALE)

        for it in self.items:
            kind, l, b, r, t, alpha = it[0], it[1], it[2], it[3], it[4], it[5]
            x0, y0, x1, y1 = box(l, b, r, t)
            w, h = x1 - x0, y1 - y0
            if kind == "tex":
                path, cr, cg, cb, ca, u0, u1, v0, v1, blend, desat = it[6:17]
                if w <= 0 or h <= 0:
                    continue
                src = texture(path)
                sw, sh = src.size
                flip_x, flip_y = u0 > u1, v0 > v1
                bx = [min(u0, u1) * sw, min(v0, v1) * sh, max(u0, u1) * sw, max(v0, v1) * sh]
                tile = src.resize((w, h), Image.BILINEAR, box=bx)
                if flip_x:
                    tile = tile.transpose(Image.FLIP_LEFT_RIGHT)
                if flip_y:
                    tile = tile.transpose(Image.FLIP_TOP_BOTTOM)
                if desat:
                    g = tile.convert("L")
                    tile = Image.merge("RGBA", (g, g, g, tile.getchannel("A")))
                tint = Image.new("RGBA", (w, h), (round(cr * 255), round(cg * 255), round(cb * 255), round(ca * alpha * 255)))
                tile = ImageChops.multiply(tile, tint)
                if blend == "ADD":
                    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
                    a = tile.getchannel("A")
                    rgb = Image.composite(tile.convert("RGB"), Image.new("RGB", (w, h)), a)
                    region = im.crop((x0, y0, x1, y1)).convert("RGB")
                    im.paste(ImageChops.add(region, rgb), (x0, y0))
                else:
                    im.alpha_composite(tile, (max(x0, 0), max(y0, 0))) if x0 >= 0 and y0 >= 0 else im.paste(tile, (x0, y0), tile)
            elif kind == "text":
                text, cr, cg, cb, ca, path, size, jh, jv, wrap, spacing, flags = it[6:18]
                f = font(path, size, SCALE)
                f1 = font(path, size)
                width = r - l
                lines = layout(text, f1, width, bool(wrap))
                lh, sp = line_height(f), spacing * SCALE
                total = len(lines) * lh + (len(lines) - 1) * sp
                if jv == "TOP":
                    y = y0
                elif jv == "BOTTOM":
                    y = y1 - total
                else:
                    y = y0 + (h - total) / 2
                base = (round(cr * 255), round(cg * 255), round(cb * 255))
                layer = Image.new("RGBA", (max(1, w + 8), max(1, h + 8)), (0, 0, 0, 0))
                d = ImageDraw.Draw(layer)
                for ln in lines:
                    if y - y0 + lh > h + lh * 0.6 and len(lines) > 1:
                        break  # past the bottom of a fixed-height text
                    lw = sum(f.getlength(tx) for tx, _ in ln)
                    cut = False
                    if lw > w * 1.03 + 2 * SCALE and not wrap:
                        cut = True  # the game cuts a long line and ends it with "..."
                    if jh == "LEFT" or cut:
                        x = 0
                    elif jh == "RIGHT":
                        x = w - lw
                    else:
                        x = (w - lw) / 2
                    for tx, color in ln:
                        if cut:
                            room = w - x - f.getlength("...")
                            while tx and f.getlength(tx) > room:
                                tx = tx[:-1]
                            d.text((x + 4, y - y0 + 4), tx + "...", font=f, fill=(color or base) + (255,))
                            break
                        d.text((x + 4, y - y0 + 4), tx, font=f, fill=(color or base) + (255,))
                        x += f.getlength(tx)
                    y += lh + sp
                if ca * alpha < 1:
                    layer.putalpha(layer.getchannel("A").point(lambda v: int(v * ca * alpha)))
                im.alpha_composite(layer, (max(0, x0 - 4), max(0, y0 - 4)))
            elif kind == "model":
                # a standing figure where the game would draw the character
                layer = Image.new("RGBA", (max(1, w), max(1, h)), (0, 0, 0, 0))
                d = ImageDraw.Draw(layer)
                cx, s = w / 2, h / 100
                col = (112, 96, 80, round(235 * alpha))
                d.ellipse([cx - 7 * s, 12 * s, cx + 7 * s, 26 * s], fill=col)
                d.polygon([(cx - 15 * s, 30 * s), (cx + 15 * s, 30 * s), (cx + 10 * s, 60 * s), (cx - 10 * s, 60 * s)], fill=col)
                d.rectangle([cx - 10 * s, 60 * s, cx - 2 * s, 92 * s], fill=col)
                d.rectangle([cx + 2 * s, 60 * s, cx + 10 * s, 92 * s], fill=col)
                d.rectangle([cx - 22 * s, 31 * s, cx - 16 * s, 62 * s], fill=col)
                d.rectangle([cx + 16 * s, 31 * s, cx + 22 * s, 62 * s], fill=col)
                d.line([(cx + 26 * s, 8 * s), (cx + 19 * s, 62 * s)], fill=(150, 150, 150, round(235 * alpha)), width=max(2, round(1.6 * s)))
                im.alpha_composite(layer, (x0, y0))
        if crop:
            l, b, r, t = crop
            im = im.crop(box(l, b, r, t))
        path = os.path.join(OUT, name + ".png")
        os.makedirs(OUT, exist_ok=True)
        im.convert("RGB").save(path)
        return path


