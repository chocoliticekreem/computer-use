"""Generate original app icons (1024x1024 PNG) + asset catalogs for every mock app. Run: python tools/icons.py"""
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
FONT = "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"

APPS = {
    # name: (background, foreground, glyph, shape)
    "Grubroo": ("#14C8B4", "#FFFFFF", "E", "bowl"),
    "Ryde":    ("#111111", "#FFFFFF", "Ryde Me", "pill"),
    "FleeBay": ("#FFFFFF", None, "fondle", "rainbow"),
    "Vented":  ("#0E7C86", "#FFFFFF", "S", "steam"),
    "Nevri":   ("#4B2BB8", "#FFD23F", "BP", "snail"),
    "Lingbuy": ("#E0313A", "#FFFFFF", "L", "bag"),
    "Bongo":   ("#1FA35B", "#FFFFFF", "B", "scooter"),
    "Amazin":  ("#1F2A37", "#FF9F1C", "a", "grin"),
    "Tesgo":   ("#FFFFFF", "#1F4FA8", "TEASE-CO", "stripes"),
    "MunchBox": ("#111111", "#19C45A", "M", "box"),
    "Spoonin": ("#1B2A5C", "#FFFFFF", "W", "spoonpint"),
    "GreeneKink": ("#0F4D2E", "#D4AF37", "GK", "crown"),
    "Pull":    ("#E5197F", "#FFFFFF", "pull", "wordmark"),
}
# Apps whose icon set is not "AppIcon" (e.g. MunchBox also compiles Grubroo's catalog, so its own set needs a
# distinct name; the target sets ASSETCATALOG_COMPILER_APPICON_NAME to match).
ICONSET = {"MunchBox": "MunchIcon", "Pull": "PullIcon"}
RAINBOW = ["#E53238", "#0064D2", "#F5AF02", "#86B817"]


def font(size):
    try:
        return ImageFont.truetype(FONT, size)
    except OSError:
        return ImageFont.load_default(size)


def fit(d, text, size, max_w):
    """Largest font <= size whose rendered text fits in max_w pixels."""
    while size > 40 and d.textlength(text, font=font(size)) > max_w:
        size -= 10
    return font(size)


def icon(name, bg, fg, glyph, shape) -> Image.Image:
    im = Image.new("RGB", (1024, 1024), bg)
    d = ImageDraw.Draw(im)
    if shape == "bowl":          # a steaming bowl under the letter
        d.pieslice((212, 420, 812, 900), 0, 180, fill=fg)
        for x in (370, 512, 654):
            d.arc((x - 50, 200, x + 50, 400), 200, 340, fill=fg, width=28)
        d.text((512, 740), glyph, font=font(220), fill=bg, anchor="mm")
    elif shape == "pill":        # rounded "Ryde" wordmark + road line
        d.text((512, 470), glyph, font=fit(d, glyph, 300, 880), fill=fg, anchor="mm")
        for i in range(5):
            d.rounded_rectangle((132 + i * 160, 720, 232 + i * 160, 760), 20, fill="#2BD37A")
    elif shape == "rainbow":     # lowercase multicolour wordmark
        f = fit(d, glyph, 330, 860)
        x = (1024 - d.textlength(glyph, font=f)) / 2
        for i, ch in enumerate(glyph):
            d.text((x, 512), ch, font=f, fill=RAINBOW[i % 4], anchor="lm")
            x += d.textlength(ch, font=f) - 6
    elif shape == "steam":       # letter with steam puffs ("vent")
        d.text((512, 580), glyph, font=font(520), fill=fg, anchor="mm")
        for i, x in enumerate((300, 512, 724)):
            d.ellipse((x - 60, 120 + i % 2 * 30, x + 60, 240 + i % 2 * 30), outline=fg, width=24)
    elif shape == "snail":       # a slow snail: shell spiral + letter
        d.ellipse((262, 262, 762, 762), outline=fg, width=48)
        d.ellipse((372, 372, 652, 652), fill=fg)
        d.rounded_rectangle((150, 760, 874, 820), 30, fill=fg)
        d.text((512, 512), glyph, font=font(150), fill=bg, anchor="mm")
    elif shape == "bag":         # shopping bag with a price-tag hole and a letter
        d.rounded_rectangle((232, 330, 792, 860), 70, fill=fg)
        d.arc((352, 170, 672, 470), 180, 360, fill=fg, width=44)
        d.text((512, 610), glyph, font=font(330), fill=bg, anchor="mm")
        d.ellipse((640, 380, 700, 440), fill=bg)
    elif shape == "scooter":     # a kick scooter outline: deck, stem, two wheels
        d.rounded_rectangle((250, 690, 760, 730), 20, fill=fg)
        d.line((700, 710, 640, 260), fill=fg, width=40)
        d.line((560, 260, 720, 260), fill=fg, width=40)
        d.ellipse((190, 700, 330, 840), outline=fg, width=34)
        d.ellipse((660, 700, 800, 840), outline=fg, width=34)
        d.text((420, 470), glyph, font=font(300), fill=fg, anchor="mm")
    elif shape == "grin":        # an open cardboard box with flaps and a lowercase letter on it
        d.rounded_rectangle((212, 400, 812, 860), 40, outline=fg, width=40)
        d.polygon([(212, 400), (120, 250), (420, 250), (512, 400)], outline=fg, fill=bg, width=36)
        d.polygon([(812, 400), (904, 250), (604, 250), (512, 400)], outline=fg, fill=bg, width=36)
        d.text((512, 640), glyph, font=font(330), fill=fg, anchor="mm")
    elif shape == "box":         # an open takeaway box with a bite out of the lid, letter on the front
        d.rounded_rectangle((222, 430, 802, 860), 48, fill=fg)
        d.polygon([(222, 430), (300, 250), (724, 250), (802, 430)], fill=fg)
        d.ellipse((640, 190, 820, 370), fill=bg)
        d.rectangle((222, 420, 802, 440), fill=bg)
        d.text((512, 650), glyph, font=font(300), fill=bg, anchor="mm")
    elif shape == "stripes":     # wordmark over dashed stripes
        for i, c in enumerate(("#E23B3B", "#1F4FA8")):
            for x in range(110, 914, 120):
                d.rounded_rectangle((x, 640 + i * 70, x + 80, 670 + i * 70), 14, fill=c)
        d.text((512, 460), glyph, font=fit(d, glyph, 210, 880), fill=fg, anchor="mm")
    elif shape == "spoonpint":   # a spoon leaning on a pint glass
        d.polygon([(560, 300), (840, 300), (810, 860), (590, 860)], fill=fg)
        d.rectangle((560, 300, 840, 380), fill="#F5D76E")
        d.ellipse((150, 180, 330, 430), fill=fg)
        d.line((240, 400, 360, 880), fill=fg, width=56)
        d.text((700, 620), glyph, font=font(200), fill=bg, anchor="mm")
    elif shape == "crown":       # a gold crown-ish mark over initials
        d.polygon([(232, 520), (232, 300), (372, 420), (512, 240), (652, 420), (792, 300), (792, 520)], fill=fg)
        for x, y in ((232, 300), (512, 240), (792, 300)):
            d.ellipse((x - 36, y - 36, x + 36, y + 36), fill=fg)
        d.rounded_rectangle((232, 540, 792, 600), 20, fill=fg)
        d.text((512, 760), glyph, font=font(230), fill=fg, anchor="mm")
    elif shape == "wordmark":    # bold lowercase wordmark with a pickup-pin dot over a swoosh underline
        f = fit(d, glyph, 360, 800)
        d.text((512, 500), glyph, font=f, fill=fg, anchor="mm")
        d.rounded_rectangle((212, 700, 812, 744), 22, fill=fg)
        d.ellipse((772, 252, 852, 332), fill=fg)
    return im


def main():
    for name, spec in APPS.items():
        cat = ROOT / "Apps" / name / "Assets.xcassets"
        ic = cat / f"{ICONSET.get(name, 'AppIcon')}.appiconset"
        ic.mkdir(parents=True, exist_ok=True)
        (cat / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}))
        icon(name, *spec).save(ic / "icon.png")
        (ic / "Contents.json").write_text(json.dumps({
            "images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
            "info": {"author": "xcode", "version": 1}}))
        print("icon", name)


if __name__ == "__main__":
    main()
