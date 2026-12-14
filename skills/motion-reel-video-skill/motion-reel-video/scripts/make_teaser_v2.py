#!/usr/bin/env python3
"""Podcast teaser in the reel-skill house style (see motion_reel_video skill).
30s vertical, scene images + Ken Burns + dark overlay, staggered spring
Bengali typography, real episode-1 audio excerpt, waveform bars, end card
with the @dmabdulkayum Page profile picture.
"""
import math, subprocess, sys, glob
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance

W, H, FPS, DUR = 720, 1280, 24, 30
FONT_BLACK = "/usr/share/fonts/truetype/noto/NotoSansBengali-Black.ttf"
FONT_BOLD = "/usr/share/fonts/truetype/noto/NotoSansBengali-Bold.ttf"
FONT_MED = "/usr/share/fonts/truetype/noto/NotoSansBengali-Medium.ttf"
AUDIO = "/home/hatch/workspace/podcasts/episode-658af770-2026-12-09/episode-658af770-2026-12-09.mp3"
PROFILE = "/home/hatch/workspace/podcast-video/ep1/work/page_profile_dmabdulkayum.jpg"
SCENE_IMGS = sorted(glob.glob("/home/hatch/workspace/podcast-video/ep1/scenes/*.webp"))

# (start, end, kicker, [(line,size,color)], footer, img_index)
SCENES = [
    (0, 6, "পডকাস্ট", [("আমার স্বপ্নের", 86, (255,255,255)), ("যাত্রা", 150, (255,209,102))],
     "পর্ব ১", 0),
    (6, 12, "একটা বড় স্বপ্ন", [("প্রতি মাসে", 80, (255,255,255)), ("৭০ কোটি টাকা!", 96, (255,209,102))],
     "শুনলে প্রথমে অবাক লাগতে পারে", 1),
    (12, 18, "কবে থেকে?", [("২০২৭ সালের", 88, (255,255,255)), ("মার্চ থেকে", 110, (255,209,102))],
     "দিন গুনে গুনে এগিয়ে যাওয়া", 3),
    (18, 24, "প্রতিদিনের অভ্যাস", [("রাত ১০টায়", 96, (255,255,255)), ("স্বপ্নের তালিকা", 88, (255,209,102))],
     "লিখে রাখা, প্রতিদিন দেখা, প্রতিদিন ভাবা", 2),
    (24, 30, "পুরো পর্ব শুনুন", [("আমার স্বপ্নের", 80, (255,255,255)), ("যাত্রা", 130, (255,209,102))],
     "@dmabdulkayum", 0),
]

def font(p, s): return ImageFont.truetype(p, s)
def clamp01(x): return max(0.0, min(1.0, x))
def ease_out_back(x):
    c = 1.70158
    return 1 + (c + 1) * (x - 1) ** 3 + c * (x - 1) ** 2

# Pre-load scene backgrounds larger than frame for Ken Burns crop
BGS = []
for path in SCENE_IMGS:
    im = Image.open(path).convert("RGB")
    # cover-crop to 864x1536 (1.2x frame)
    scale = max(864 / im.width, 1536 / im.height)
    im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
    x = (im.width - 864) // 2; y = (im.height - 1536) // 2
    im = im.crop((x, y, x + 864, y + 1536))
    im = ImageEnhance.Brightness(im).enhance(0.55)
    im = ImageEnhance.Color(im).enhance(1.1)
    BGS.append(im)

PROFILE_CIRCLE = None
try:
    p = Image.open(PROFILE).convert("RGB").resize((220, 220), Image.LANCZOS)
    mask = Image.new("L", (220, 220), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, 220, 220], fill=255)
    PROFILE_CIRCLE = (p, mask)
except Exception as e:
    print("profile pic skipped:", e)

import random
random.seed(7)
GRAIN = Image.new("L",(W,H),0)
GRAIN.putdata([random.randint(0,255) for _ in range(W*H)])
GRADE = Image.new("RGBA",(W,H),(255,170,60,0))
_gd = ImageDraw.Draw(GRADE)
for _y in range(H):
    _a = int(26*abs(_y/H-0.5)*2)
    _gd.line([(0,_y),(W,_y)], fill=(255,170,60,_a))

def background(idx, lt, scene_len):
    bg = BGS[idx % len(BGS)]
    # Ken Burns: crop window shrinks 864->760 wide over the scene, slight pan
    p = clamp01(lt / scene_len)
    cw = int(864 - 104 * p); ch = int(cw * H / W)
    x = (864 - cw) // 2 + int(20 * math.sin(p * math.pi))
    y = (1536 - ch) // 2
    crop = bg.crop((x, y, x + cw, y + ch)).resize((W, H), Image.LANCZOS)
    # vignette
    vig = Image.new("L", (W, H), 0)
    ImageDraw.Draw(vig).ellipse([-W*0.35, -H*0.25, W*1.35, H*1.25], fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(150))
    crop = Image.composite(crop, Image.new("RGB", (W, H), (0, 0, 0)),
                           vig.point(lambda v: int(v * 0.9 + 25)))
    return crop.convert("RGBA")

def draw_center(base, text, fnt, cy, color, alpha, dy, scale):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    bbox = d.textbbox((0, 0), text, font=fnt)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    d.text(((W - tw) / 2 - bbox[0] + 3, cy - th / 2 - bbox[1] + 3), text,
           font=fnt, fill=(0, 0, 0, 160))
    d.text(((W - tw) / 2 - bbox[0], cy - th / 2 - bbox[1]), text,
           font=fnt, fill=color + (255,))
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
        layer.putalpha(layer.split()[3].point(lambda v: int(v * alpha)))
    base.alpha_composite(layer)

def frame(t):
    for (start, end, kicker, lines, footer, idx) in SCENES:
        if not (start <= t < end):
            continue
        lt = t - start
        exit_a = clamp01((end - t) / 0.33)
        img = background(idx, lt, end - start)
        # crossfade-in from black at very start
        # kicker
        p = clamp01(lt / 0.5); e = ease_out_back(p)
        draw_center(img, kicker, font(FONT_BOLD, 42), 270, (255, 209, 102),
                    min(p, exit_a), (1 - e) * 60, 0.9 + 0.1 * e)
        ys = [520, 700]
        for i, (text, size, color) in enumerate(lines):
            p = clamp01((lt - 0.15 - i * 0.18) / 0.55)
            if p <= 0: continue
            e = ease_out_back(p)
            breathe = 1 + 0.015 * math.sin(t * 2.8 + i) if lt > 1.2 else 1.0
            if start == 6 and i == 1:
                cp = clamp01((lt - 0.4) / 1.4)
                ce = 1 - (1 - cp) ** 3
                bn = "০১২৩৪৫৬৭৮৯"
                num = "".join(bn[int(d)] for d in str(int(round(70 * ce))))
                text = num + " কোটি টাকা!"
            draw_center(img, text, font(FONT_BLACK, size), ys[i], color,
                        min(clamp01(p * 1.6), exit_a), (1 - e) * 90,
                        (0.85 + 0.15 * e) * breathe)
        # profile circle on last scene
        if start == 24 and PROFILE_CIRCLE:
            p = clamp01((lt - 0.7) / 0.5); e = ease_out_back(p)
            if p > 0:
                pic, mask = PROFILE_CIRCLE
                s = int(220 * (0.8 + 0.2 * e))
                pic_r = pic.resize((s, s), Image.LANCZOS)
                mask_r = mask.resize((s, s), Image.LANCZOS)
                if min(p, exit_a) < 1:
                    mask_r = mask_r.point(lambda v: int(v * min(p, exit_a)))
                ring = Image.new("RGBA", (s + 12, s + 12), (0, 0, 0, 0))
                ImageDraw.Draw(ring).ellipse([0, 0, s + 11, s + 11],
                                             outline=(255, 209, 102, int(255 * min(p, exit_a))), width=6)
                img.alpha_composite(ring, ((W - s) // 2 - 6, 830 - 6))
                img.paste(pic_r, ((W - s) // 2, 830), mask_r)
        # footer
        p = clamp01((lt - 0.8) / 0.5)
        if p > 0:
            e = ease_out_back(p)
            fy = 1120 if start == 24 else 1010
            fpath = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if footer.startswith("@") else FONT_MED
            draw_center(img, footer, font(fpath, 40), fy, (235, 238, 250),
                        min(p, exit_a), (1 - e) * 40, 1.0)
        # waveform bars
        d = ImageDraw.Draw(img)
        n = 28; bw = 12; gap = 8
        total = n * bw + (n - 1) * gap
        x0 = (W - total) // 2; cy = 1180 if start != 24 else 1205
        for i in range(n):
            h = 14 + 34 * abs(math.sin(t * 3.2 + i * 0.65)) * (0.6 + 0.4 * math.sin(t * 1.3 + i))
            d.rounded_rectangle([x0 + i * (bw + gap), cy - h / 2,
                                 x0 + i * (bw + gap) + bw, cy + h / 2], 6,
                                fill=(255, 209, 102, 200))
        # spark rays around profile on end card
        if start == 24:
            cx, cy2 = W // 2, 940
            for i in range(12):
                rp = clamp01((lt - 0.8 - i * 0.05) / 0.5)
                if rp <= 0: continue
                ang = 2 * math.pi * i / 12 + lt * 0.15
                r1, r2 = 150, 150 + 55 * ease_out_back(rp)
                d.line([cx + r1 * math.cos(ang), cy2 + r1 * math.sin(ang),
                        cx + r2 * math.cos(ang), cy2 + r2 * math.sin(ang)],
                       fill=(255, 209, 102, int(200 * exit_a)), width=7)
        # colour grade + film grain (top layers)
        img.alpha_composite(GRADE)
        goff = int(t * FPS)
        grain = Image.new("RGBA", (W, H), (255, 255, 255, 0))
        grain.putalpha(GRAIN.point(lambda v: int(v * 0.07)))
        img.alpha_composite(grain)
        # progress bar
        d.rectangle([0, H - 8, W * (t / DUR), H], fill=(255, 209, 102, 255))
        return img.convert("RGB")
    return Image.new("RGB", (W, H), (0, 0, 0))

def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "teaser_porbo1.mp4"
    cmd = ["ffmpeg", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
           "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
           "-ss", "0", "-t", str(DUR), "-i", AUDIO,
           "-i", "/home/hatch/workspace/reel-skill-test/sfx_hits.wav",
           "-filter_complex", "[1:a]afade=t=in:st=0:d=0.8,afade=t=out:st=28:d=2[vo];[vo][2:a]amix=inputs=2:duration=first:normalize=0[a]",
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
