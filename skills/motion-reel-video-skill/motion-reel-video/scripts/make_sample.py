#!/usr/bin/env python3
"""Proof sample: code-rendered motion typography, no manual frame editing.
Applies the reel's 3 rules + remotion-motion-graphics principles:
spring/eased entrances (never linear), staggered lines, 2-3 properties
together (opacity+translate+scale), fast exits, layered background.
"""
import math, subprocess, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H, FPS, DUR = 720, 1280, 30, 15
FONT_BLACK = "/usr/share/fonts/truetype/noto/NotoSansBengali-Black.ttf"
FONT_BOLD = "/usr/share/fonts/truetype/noto/NotoSansBengali-Bold.ttf"
FONT_MED = "/usr/share/fonts/truetype/noto/NotoSansBengali-Medium.ttf"

def font(path, size): return ImageFont.truetype(path, size)

# scenes: (start, end, kicker, [(line, size, color)], footer)
SCENES = [
    (0, 3, "রিলটা দেখে যা শিখলাম",
     [("একটাও ফ্রেম", 84, (255,255,255)), ("এডিট না করে", 84, (255,209,102)), ("প্রো ভিডিও!", 96, (255,255,255))],
     "শুধু প্রম্পট দিলেই হয় না"),
    (3, 6, "নিয়ম ১",
     [("সঠিক", 80, (255,255,255)), ("স্কিল", 130, (94,234,212))],
     "কাজের নিয়মের খাতা আগে বসাতে হয়"),
    (6, 9, "নিয়ম ২",
     [("রেফারেন্স", 92, (255,255,255)), ("স্টাইল", 130, (255,209,102))],
     "ভালো ভিডিও দেখিয়ে ধরনটা শেখাতে হয়"),
    (9, 12, "নিয়ম ৩",
     [("রেন্ডারের", 92, (255,255,255)), ("জায়গা", 130, (147,197,253))],
     "শেষ ভিডিওটা নিজের কম্পিউটারেই তৈরি হয়"),
    (12, 15, "আর আমি?",
     [("আমার স্বপ্নের", 84, (255,255,255)), ("যাত্রা", 140, (255,209,102))],
     "এইভাবেই প্রতিদিনের পর্ব বানানো যাবে"),
]

def ease_out_back(x):
    c = 1.70158
    return 1 + (c + 1) * (x - 1) ** 3 + c * (x - 1) ** 2

def clamp01(x): return max(0.0, min(1.0, x))

def background(t):
    img = Image.new("RGB", (W, H), (10, 12, 28))
    # moving colour blobs (layer 1: mesh)
    blobs = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(blobs)
    cols = [(38, 60, 160), (120, 40, 140), (10, 110, 110)]
    for i, c in enumerate(cols):
        cx = W * (0.25 + 0.5 * ((i * 0.37 + t * 0.03) % 1.0))
        cy = H * (0.2 + 0.55 * ((i * 0.29 + t * 0.02) % 1.0))
        r = 340
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c)
    blobs = blobs.filter(ImageFilter.GaussianBlur(120))
    img = Image.blend(img, Image.blend(img, blobs, 0.85), 0.9)
    # vignette (layer 5)
    vig = Image.new("L", (W, H), 0)
    dv = ImageDraw.Draw(vig)
    dv.ellipse([-W*0.35, -H*0.25, W*1.35, H*1.25], fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(160))
    black = Image.new("RGB", (W, H), (0, 0, 0))
    img = Image.composite(img, black, vig.point(lambda v: int(v * 0.92 + 20)))
    return img

def draw_center(base, text, fnt, cy, color, alpha, dy, scale):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    bbox = d.textbbox((0, 0), text, font=fnt)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    d.text(((W - tw) / 2 - bbox[0], cy - th / 2 - bbox[1]), text, font=fnt,
           fill=color + (255,))
    if scale != 1.0:
        nw, nh = int(W * scale), int(H * scale)
        layer = layer.resize((nw, nh), Image.LANCZOS)
        canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        canvas.alpha_composite(layer, ((W - nw) // 2, (H - nh) // 2 + int(dy)))
        layer = canvas
    elif dy:
        canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        canvas.alpha_composite(layer, (0, int(dy)))
        layer = canvas
    if alpha < 1.0:
        a = layer.split()[3].point(lambda v: int(v * alpha))
        layer.putalpha(a)
    base.alpha_composite(layer)

def frame(t):
    img = background(t).convert("RGBA")
    for (start, end, kicker, lines, footer) in SCENES:
        if not (start <= t < end):
            continue
        lt = t - start
        # fast exit in last 0.33s
        exit_a = clamp01((end - t) / 0.33)
        # kicker pill
        p = clamp01(lt / 0.5)
        e = ease_out_back(p)
        draw_center(img, kicker, font(FONT_BOLD, 40), 300,
                    (255, 209, 102), min(p, exit_a), (1 - e) * 60, 0.9 + 0.1 * e)
        # staggered lines
        ys = [520, 660, 810][:len(lines)] if len(lines) == 3 else [560, 730]
        for i, (text, size, color) in enumerate(lines):
            p = clamp01((lt - 0.15 - i * 0.18) / 0.55)
            if p <= 0: continue
            e = ease_out_back(p)
            draw_center(img, text, font(FONT_BLACK, size), ys[i], color,
                        min(clamp01(p * 1.6), exit_a), (1 - e) * 90, 0.85 + 0.15 * e)
        # footer
        p = clamp01((lt - 0.8) / 0.5)
        if p > 0:
            e = ease_out_back(p)
            draw_center(img, footer, font(FONT_MED, 38), 1010,
                        (210, 215, 235), min(p, exit_a), (1 - e) * 40, 1.0)
    # progress bar
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([60, H - 70, W - 60, H - 58], 6, fill=(255, 255, 255, 60))
    d.rectangle([60, H - 70, 60 + (W - 120) * (t / DUR), H - 58],
                fill=(255, 209, 102, 255))
    return img.convert("RGB")

def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "sample.mp4"
    # soft chord pad generated locally (no paid audio)
    audio = ("sine=frequency=261.63:duration=15,sine=frequency=329.63:duration=15,"
             "sine=frequency=392:duration=15")
    cmd = ["ffmpeg", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
           "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
           "-f", "lavfi", "-i", "sine=frequency=261.63:duration=15",
           "-f", "lavfi", "-i", "sine=frequency=329.63:duration=15",
           "-f", "lavfi", "-i", "sine=frequency=392:duration=15",
           "-filter_complex",
           "[1][2][3]amix=inputs=3:duration=first,volume=0.12,"
           "afade=t=in:st=0:d=1,afade=t=out:st=13.5:d=1.5[a]",
           "-map", "0:v", "-map", "[a]", "-c:v", "libx264", "-crf", "18",
           "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", out]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for n in range(FPS * DUR):
        proc.stdin.write(frame(n / FPS).tobytes())
    proc.stdin.close(); proc.wait()
    print("done", out, proc.returncode)

if __name__ == "__main__":
    main()
