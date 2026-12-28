"""Puts each raw simulator screenshot on a branded App Store canvas with a caption.
Usage: python3 frame.py <raw_dir> <out_dir> <lora.ttf>   (raw files are named <screen>.png)"""
import sys, os
from PIL import Image, ImageDraw, ImageFont

RAW, OUT, FONT = sys.argv[1:4]
W, H = 1320, 2868                      # 6.9" iPhone (App Store's main size)
PAPER, INK, RED, GOLD = "#FBFAF8", "#2B2522", "#C8102E", "#B8975A"
SHOTS = [
    ("locker",    "Your family's jewellery,\nin one place",      "A box for each person"),
    ("billcheck", "Is your bill fair?\nKnow in seconds",         "Maths, rate, making, GST and HUID checked"),
    ("value",     "What your gold is\nworth today",              "Invested vs today, with resale estimate"),
    ("item",      "Every bill, safe\nwith its piece",            "Weight, purity and proof together"),
    ("person",    "Filed under\nwho it belongs to",              "Mom, Wife, Daughter, you"),
    ("sell",      "Proof ready when\nyou sell or insure",        "One-tap PDF with today's value"),
]
os.makedirs(OUT, exist_ok=True)
title = ImageFont.truetype(FONT, 100); sub = ImageFont.truetype(FONT, 56)
for n, (key, head, line) in enumerate(SHOTS, 1):
    path = os.path.join(RAW, f"{key}.png")
    if not os.path.exists(path):
        print("missing", key); continue
    shot = Image.open(path).convert("RGB")
    c = Image.new("RGB", (W, H), PAPER); d = ImageDraw.Draw(c)
    d.multiline_text((W // 2, 170), head, font=title, fill=RED, anchor="ma", align="center", spacing=18)
    d.text((W // 2, 470), line, font=sub, fill=INK, anchor="ma")
    d.line((W // 2 - 90, 572, W // 2 + 90, 572), fill=GOLD, width=3)
    # phone screen, scaled to fit under the caption
    top = 650; h = H - top - 80; w = int(shot.width * h / shot.height)
    shot = shot.resize((w, h), Image.LANCZOS)
    mask = Image.new("L", (w, h), 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), 70, fill=255)
    x = (W - w) // 2
    d.rounded_rectangle((x - 4, top - 4, x + w + 3, top + h + 3), 74, outline=GOLD, width=3)
    c.paste(shot, (x, top), mask)
    c.save(os.path.join(OUT, f"{n:02d}-{key}.png"))
    print("framed", key)
