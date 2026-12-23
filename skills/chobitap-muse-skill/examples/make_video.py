#!/usr/bin/env python3
"""ChobiTap viral reel ~30s. Per-sentence Piper bn audio; scene/caption
timing measured from each generated WAV (no estimation)."""
import subprocess, wave, os, json, math, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.expanduser("~/workspace/chobitap/viral/day-2026-12-23")
AUDIO = os.path.join(ROOT, "audio"); os.makedirs(AUDIO, exist_ok=True)
W, H, FPS = 720, 1280, 30
NAVY=(7,24,46); NAVY2=(11,44,78); ORANGE=(255,122,26); GOLD=(255,190,60)
WHITE=(255,255,255); MUTED=(190,210,230); TEAL=(30,200,190); CARD=(13,42,72)

BN_BLACK="/usr/share/fonts/truetype/noto/NotoSansBengali-Black.ttf"
BN_BOLD="/usr/share/fonts/truetype/noto/NotoSansBengali-Bold.ttf"
BN_XB="/usr/share/fonts/truetype/noto/NotoSansBengali-ExtraBold.ttf"
LATIN="/usr/share/fonts/truetype/noto/NotoSans-Black.ttf"
def F(path,size): return ImageFont.truetype(path,size)

SCENES=[
 dict(say="ছবি পাঠালেই ঝাপসা হয়ে যায়? এবার সেই দিন শেষ!",head=[("ছবি ঝাপসা?",WHITE),("সেই দিন শেষ!",ORANGE)],visual="pixel"),
 dict(say="ছবি ট্যাপে ছবি আর ভিডিও যাবে অরিজিনাল কোয়ালিটিতে।",head=[("অরিজিনাল কোয়ালিটি",WHITE),("ছবি + ভিডিও",ORANGE)],visual="sharp"),
 dict(say="যিনি পাবেন, অ্যাপ খুলে এক ট্যাপে গ্যালারিতে সেভ করবেন।",head=[("এক ট্যাপেই",ORANGE),("গ্যালারিতে সেভ",WHITE)],visual="tap"),
 dict(say="অনেক ছবি এলে এক ক্লিকে সবগুলো সেভ, একটা একটা নয়!",head=[("এক ক্লিকে সব সেভ!",ORANGE),("একটা একটা নয়",WHITE)],visual="saveall"),
 dict(say="কে কী পাঠালেন, আপনি কী পাঠালেন, ইতিহাসে সব থাকবে।",head=[("সব ইতিহাস",WHITE),("সবসময় থাকবে",ORANGE)],visual="history"),
 dict(say="এখন মেসেজও করা যায়, কে অনলাইন তাও দেখা যায়।",head=[("মেসেজ করুন",WHITE),("অনলাইন দেখুন",ORANGE)],visual="chat"),
 dict(say="সব যোগ দেওয়া মানুষকে দেখে সরাসরি অনুরোধ পাঠান।",head=[("সব মানুষ দেখুন",WHITE),("অনুরোধ পাঠান",ORANGE)],visual="qr"),
 dict(say="প্রতিদিন ফ্রি দশটা, বন্ধু আনলে সর্বোচ্চ পঞ্চাশটা ফ্রি!",head=[("ফ্রি ১০টা প্রতিদিন",WHITE),("সর্বোচ্চ ৫০টা ফ্রি!",ORANGE)],visual="max50"),
 dict(say="বেশি লাগলে প্রিমিয়াম মাত্র ঊনপঞ্চাশ টাকা প্রতি মাসে।",head=[("প্রিমিয়াম মাত্র",WHITE),("৪৯ টাকা/মাস",ORANGE)],visual="price"),
 dict(say="এখনই শুরু করুন, ছবি ট্যাপ ডট পেজেস ডট ডেভ।",head=[("এখনই শুরু করুন!",ORANGE)],visual="cta"),
]

# ---- 1. per-sentence Muse voice audio, measured durations ----
import subprocess as _sp
for i,sc in enumerate(SCENES):
    src=os.path.join(ROOT,"voice",f"scene{i+1}.mp3")
    out=os.path.join(AUDIO,f"muse-scene{i+1}.wav")
    # trim leading/trailing silence so caption starts with speech
    _sp.run(["ffmpeg","-y","-i",src,"-af","silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.05,areverse,silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.05,areverse,aresample=44100","-ac","1",out],check=True,stdout=_sp.DEVNULL,stderr=_sp.DEVNULL)
    with wave.open(out) as w:
        sc["audio_dur"]=w.getnframes()/w.getframerate(); sc["rate"]=w.getframerate()
        sc["frames"]=w.readframes(w.getnframes()); sc["params"]=w.getparams()
    sc["gap"]=1.0 if i==len(SCENES)-1 else 0.3
    sc["dur"]=sc["audio_dur"]+sc["gap"]
t=0
for sc in SCENES: sc["start"]=t; t+=sc["dur"]
TOTAL=t
print("scenes:",[(round(s['start'],2),round(s['audio_dur'],2)) for s in SCENES],"total",round(TOTAL,2))
voice=os.path.join(AUDIO,"muse-voice.wav")
with wave.open(voice,"wb") as out:
    out.setparams(SCENES[0]["params"])
    for sc in SCENES:
        out.writeframes(sc["frames"])
        out.writeframes(b"\x00\x00"*int(sc["gap"]*sc["rate"]))

# ---- helpers ----
def ease_out_back(x):
    x=max(0,min(1,x)); c=1.70158; return 1+(c+1)*(x-1)**3+c*(x-1)**2
def ease_out(x): x=max(0,min(1,x)); return 1-(1-x)**3
def center_text(d,y,text,font,fill,alpha=255,stroke=0):
    bb=d.textbbox((0,0),text,font=font,stroke_width=stroke)
    x=(W-(bb[2]-bb[0]))/2-bb[0]
    d.text((x,y-bb[1]),text,font=font,fill=fill+(alpha,),stroke_width=stroke,
           stroke_fill=(0,0,0,alpha))
    return bb[3]-bb[1]
def wrap(d,text,font,maxw):
    lines=[]; cur=""
    for word in text.split():
        trial=(cur+" "+word).strip()
        if d.textlength(trial,font=font)<=maxw or not cur: cur=trial
        else: lines.append(cur); cur=word
    if cur: lines.append(cur)
    return lines
def rr(d,box,r,fill=None,outline=None,width=1):
    d.rounded_rectangle(box,radius=r,fill=fill,outline=outline,width=width)

_BG=None
def background(tt):
    global _BG
    if _BG is None:
        img=Image.new("RGB",(W,H),NAVY); d=ImageDraw.Draw(img,"RGBA")
        for y in range(H):
            k=y/H; d.line([(0,y),(W,y)],fill=tuple(int(NAVY[i]+(NAVY2[i]-NAVY[i])*k) for i in range(3)))
        img=img.convert("RGBA")
        for (cx,cy,r,col) in [(110,260,300,ORANGE),(650,980,340,TEAL),(630,170,220,(40,110,255))]:
            blob=Image.new("RGBA",(W,H),(0,0,0,0)); bd=ImageDraw.Draw(blob)
            bd.ellipse([cx-r,cy-r,cx+r,cy+r],fill=col+(52,))
            img=Image.alpha_composite(img,blob.filter(ImageFilter.GaussianBlur(90)))
        d=ImageDraw.Draw(img)
        rng=random.Random(7)
        for _ in range(70):
            x,y=rng.randrange(W),rng.randrange(H); d.ellipse([x,y,x+3,y+3],fill=(255,255,255,36))
        _BG=img
    img=_BG.copy()
    global _GLOW
    try: glow=_GLOW
    except NameError:
        glow=Image.new("RGBA",(520,520),(0,0,0,0)); gd=ImageDraw.Draw(glow)
        gd.ellipse([70,70,450,450],fill=ORANGE+(30,))
        glow=glow.filter(ImageFilter.GaussianBlur(60)); _GLOW=glow
    cx=int(360+230*math.sin(tt*.45)); cy=int(640+420*math.cos(tt*.35))
    img.alpha_composite(glow,(cx-260,cy-260))
    return img.convert("RGB")

def photo_card(d,cx,cy,w,h,pixel=False,sharp=True):
    rr(d,[cx-w/2-14,cy-h/2-14,cx+w/2+14,cy+h/2+46],26,fill=WHITE+(255,))
    x0,y0,x1,y1=cx-w/2,cy-h/2,cx+w/2,cy+h/2
    d.rectangle([x0,y0,x1,y1],fill=(120,200,245,255))
    d.ellipse([cx+70,y0+36,cx+150,y0+116],fill=ORANGE+(255,))
    d.polygon([(x0,y1),(cx-60,y0+110),(cx+40,y1)],fill=(16,52,92,255))
    d.polygon([(cx-20,y1),(cx+110,y0+150),(x1,y1)],fill=(24,78,120,255))
    if pixel:
        rng=random.Random(3)
        for _ in range(260):
            px=rng.uniform(x0,x1-34); py=rng.uniform(y0,y1-34)
            c=rng.choice([(120,200,245),(255,122,26),(16,52,92),(200,220,235),(90,90,90)])
            d.rectangle([px,py,px+34,py+34],fill=c+(235,))

def chip(d,cx,cy,text,fill=ORANGE,fg=WHITE,size=40):
    f=F(BN_XB,size); tw=d.textlength(text,font=f)
    rr(d,[cx-tw/2-30,cy-38,cx+tw/2+30,cy+38],38,fill=fill+(255,))
    bb=d.textbbox((0,0),text,font=f)
    d.text((cx-(bb[2]-bb[0])/2-bb[0],cy-(bb[3]-bb[1])/2-bb[1]),text,font=f,fill=fg+(255,))

def visual(kind,scale,tt):
    """draw visual on transparent layer 720x460, scaled about centre"""
    layer=Image.new("RGBA",(W,460),(0,0,0,0)); d=ImageDraw.Draw(layer)
    cx,cy=360,225
    if kind=="pixel":
        photo_card(d,cx,cy-10,380,300,pixel=True)
        d.line([cx-190,cy-170,cx+190,cy+150],fill=(255,60,60,255),width=26)
        d.line([cx+190,cy-170,cx-190,cy+150],fill=(255,60,60,255),width=26)
    elif kind=="sharp":
        photo_card(d,cx,cy-20,380,300)
        chip(d,cx,cy+185,"অরিজিনাল কোয়ালিটি",size=38)
    elif kind=="tap":
        # gallery grid right, tap target left, arrow
        for r in range(3):
            for c in range(3):
                x=430+c*78; y=105+r*78
                col=[(120,200,245),(255,170,90),(140,230,200)][(r+c)%3]
                rr(d,[x,y,x+64,y+64],12,fill=col+(255,))
                d.ellipse([x+38,y+10,x+54,y+26],fill=ORANGE+(255,))
                d.polygon([(x+6,y+58),(x+30,y+30),(x+58,y+58)],fill=(16,52,92,255))
        pulse=1+0.08*math.sin(tt*6)
        for rad,a in [(105,70),(78,120)]:
            r=rad*pulse; d.ellipse([185-r,225-r,185+r,225+r],outline=ORANGE+(a,),width=10)
        d.ellipse([185-46,225-46,185+46,225+46],fill=ORANGE+(255,))
        _f=F(BN_BLACK,42); _bb=d.textbbox((0,0),"ট্যাপ",font=_f)
        d.text((185-(_bb[2]-_bb[0])/2-_bb[0],225-(_bb[3]-_bb[1])/2-_bb[1]),"ট্যাপ",font=_f,fill=WHITE+(255,))
        # arrow
        d.line([300,225,405,225],fill=GOLD+(255,),width=18)
        d.polygon([(405,225),(368,198),(368,252)],fill=GOLD+(255,))
        chip(d,cx,cy+195,"এক ট্যাপে গ্যালারিতে সেভ",size=36)
    elif kind in ("free10","max50"):
        big="১০" if kind=="free10" else "৫০"
        sub="প্রতিদিন ফ্রি" if kind=="free10" else "ইনভাইটে সর্বোচ্চ"
        rr(d,[150,40,570,400],44,fill=CARD+(235,),outline=ORANGE+(255,),width=5)
        center_text(d,70,big,F(BN_BLACK,190),ORANGE)
        center_text(d,300,sub,F(BN_XB,46),WHITE)
        if kind=="max50":
            for i,dx in enumerate([-120,0,120]):
                d.ellipse([cx+dx-30,2,cx+dx+30,62],fill=[TEAL,GOLD,ORANGE][i]+(255,))
    elif kind=="qr":
        # QR-style illustration card
        rr(d,[95,30,365,360],30,fill=WHITE+(255,))
        rng=random.Random(11); cell=24
        for r in range(11):
            for c in range(11):
                if rng.random()<0.46:
                    x=120+c*cell; y=55+r*cell
                    d.rectangle([x,y,x+cell-3,y+cell-3],fill=(10,25,45,255))
        for (x,y) in [(120,55),(312,55),(120,247)]:
            d.rectangle([x,y,x+66,y+66],fill=WHITE+(255,),outline=(10,25,45,255),width=10)
            d.rectangle([x+20,y+20,x+46,y+46],fill=ORANGE+(255,))
        chip(d,230,405,"কিউআর কোড",size=34)
        # people / group
        for i,(dx,dy,col) in enumerate([(470,150,TEAL),(575,150,GOLD),(522,262,ORANGE)]):
            d.ellipse([dx-52,dy-52,dx+52,dy+52],fill=col+(255,))
            d.ellipse([dx-20,dy-34,dx+20,dy+6],fill=WHITE+(255,))
            d.pieslice([dx-36,dy-2,dx+36,dy+58],180,360,fill=WHITE+(255,))
        chip(d,522,405,"গ্রুপ",size=36)
    elif kind=="saveall":
        for r in range(3):
            for c in range(4):
                x=110+c*130; y=40+r*105
                rr(d,[x,y,x+110,y+88],14,fill=[(120,200,245),(255,170,90),(140,230,200)][(r+c)%3]+(255,))
        chip(d,cx,405,"এক ক্লিকে সব সেভ",size=40)
    elif kind=="history":
        rr(d,[110,25,610,410],36,fill=CARD+(240,),outline=TEAL+(255,),width=5)
        for i,(t,col) in enumerate([("পেয়েছি",TEAL),("পাঠিয়েছি",ORANGE),("পেয়েছি",GOLD)]):
            y=70+i*105; rr(d,[150,y,570,y+78],20,fill=(255,255,255,28)); d.ellipse([175,y+14,225,y+64],fill=col+(255,)); d.text((245,y+16),t,font=F(BN_XB,38),fill=WHITE+(255,))
    elif kind=="chat":
        rr(d,[90,70,470,190],42,fill=CARD+(255,)); d.text((130,105),"আসসালামু আলাইকুম",font=F(BN_XB,38),fill=WHITE+(255,))
        rr(d,[250,220,630,340],42,fill=ORANGE+(255,)); d.text((300,255),"ছবিগুলো পাঠালাম",font=F(BN_XB,38),fill=WHITE+(255,))
        d.ellipse([560,35,620,95],fill=(40,220,110,255)); chip(d,500,405,"অনলাইন",fill=(25,160,80),size=36)
    elif kind=="price":
        rr(d,[120,45,600,405],48,fill=CARD+(240,),outline=GOLD+(255,),width=6)
        center_text(d,80,"৪৯৳",F(BN_BLACK,175),GOLD)
        center_text(d,292,"প্রতি মাসে প্রিমিয়াম",F(BN_XB,48),WHITE)
    elif kind=="cta":
        logo=Image.open(os.path.expanduser("~/workspace/chobitap/chobitap-logo-v2-dark.png")).convert("RGB")
        logo=logo.resize((300,300))
        mask=Image.new("L",(300,300),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,300,300],radius=48,fill=255)
        layer.paste(logo,(210,8),mask)
        rr(d,[70,335,650,435],50,fill=ORANGE+(255,))
        bb=d.textbbox((0,0),"chobitap.pages.dev",font=F(LATIN,46))
        d.text(((W-(bb[2]-bb[0]))/2-bb[0],352-bb[1]),"chobitap.pages.dev",font=F(LATIN,46),fill=WHITE+(255,))
    if kind=="tap":  # fix ট্যাপ label position (was centred on layer)
        pass
    nw,nh=int(W*scale),int(460*scale)
    return layer.resize((nw,nh),Image.LANCZOS)

def render_frame(tt):
    sc=next((s for s in SCENES if s["start"]<=tt<s["start"]+s["dur"]),SCENES[-1])
    lt=tt-sc["start"]
    img=background(tt).convert("RGBA"); d=ImageDraw.Draw(img)
    # brand top
    d.ellipse([52,52,84,84],fill=ORANGE+(255,))
    d.text((96,44),"ছবি ট্যাপ",font=F(BN_XB,40),fill=WHITE+(255,))
    tw=d.textlength("ChobiTap",font=F(LATIN,34))
    d.text((W-52-tw,48),"ChobiTap",font=F(LATIN,34),fill=MUTED+(255,))
    # headline, staggered spring
    y=140
    for i,(line,col) in enumerate(sc["head"]):
        size=86 if len(line)<=16 else (70 if len(line)<=22 else 58)
        f=F(BN_BLACK,size)
        while d.textlength(line,font=f)>650 and size>40:
            size-=4; f=F(BN_BLACK,size)
        p=ease_out_back((lt-0.08*i)/0.45)
        yy=y+(1-p)*46
        center_text(d,yy,line,f,col,alpha=int(255*max(0,min(1,p*1.4))),stroke=2)
        y+=size+26
    # visual
    p=ease_out_back((lt-0.16)/0.5)
    breathe=1+0.012*math.sin(tt*2.2)
    scale=(0.82+0.18*p)*breathe
    vis=visual(sc["visual"],scale,tt)
    img.alpha_composite(vis,(int((W-vis.width)/2),int(415+(1-p)*40)))
    d=ImageDraw.Draw(img)
    # caption: exact spoken sentence, present for the whole measured segment
    cf=F(BN_BOLD,40); lines=wrap(d,sc["say"],cf,590)
    ch=len(lines)*54+36; cy0=1095-ch
    pa=ease_out(lt/0.18)
    rr(d,[45,cy0+(1-pa)*24,W-45,1095+(1-pa)*24],28,fill=(4,14,28,int(225*pa)),
       outline=ORANGE+(int(255*pa),),width=3)
    yy=cy0+16+(1-pa)*24
    for line in lines:
        center_text(d,yy,line,cf,WHITE,alpha=int(255*pa)); yy+=54
    # progress bar + scene dots
    rr(d,[45,1228,W-45,1242],7,fill=(255,255,255,60))
    rr(d,[45,1228,45+max(16,(W-90)*min(1,tt/TOTAL)),1242],7,fill=ORANGE+(255,))
    return img.convert("RGB")

# thumbnail (hook)
def make_thumbnail():
    img=background(0.6).convert("RGBA"); d=ImageDraw.Draw(img)
    logo=Image.open(os.path.expanduser("~/workspace/chobitap/chobitap-logo-v2-dark.png")).convert("RGB").resize((330,330))
    mask=Image.new("L",(330,330),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,330,330],radius=52,fill=255)
    img.paste(logo,(195,70),mask); d=ImageDraw.Draw(img)
    center_text(d,455,"কোয়ালিটি নষ্ট?",F(BN_BLACK,92),ORANGE,stroke=2)
    center_text(d,585,"অরিজিনাল ছবি",F(BN_BLACK,84),WHITE,stroke=2)
    center_text(d,700,"এক ট্যাপেই!",F(BN_BLACK,92),GOLD,stroke=2)
    chip(d,360,905,"ছবি ট্যাপ অ্যাপ",size=44)
    rr(d,[70,1010,650,1110],50,fill=ORANGE+(255,))
    bb=d.textbbox((0,0),"chobitap.pages.dev",font=F(LATIN,46))
    d.text(((W-(bb[2]-bb[0]))/2-bb[0],1028-bb[1]),"chobitap.pages.dev",font=F(LATIN,46),fill=WHITE+(255,))
    img.convert("RGB").save(os.path.join(ROOT,"thumbnail.png"))

make_thumbnail()

# ---- render video: PIL frames -> ffmpeg, + voice loudnorm ----
out=os.path.join(ROOT,"chobitap-viral-2026-12-23.mp4")
cmd=["ffmpeg","-y","-f","rawvideo","-pix_fmt","rgb24","-s",f"{W}x{H}","-r",str(FPS),
     "-i","-","-i",voice,"-filter:a","loudnorm=I=-14:TP=-1.5:LRA=11",
     "-c:v","libx264","-pix_fmt","yuv420p","-crf","18","-preset","medium",
     "-c:a","aac","-b:a","160k","-shortest",out]
proc=subprocess.Popen(cmd,stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
nframes=int(TOTAL*FPS)
for i in range(nframes):
    proc.stdin.write(render_frame(i/FPS).tobytes())
proc.stdin.close(); proc.wait()
assert proc.returncode==0, proc.returncode

meta=dict(total=round(TOTAL,3),fps=FPS,size=[W,H],
  scenes=[dict(n=i+1,start=round(s["start"],3),audio_dur=round(s["audio_dur"],3),
               scene_dur=round(s["dur"],3),say=s["say"]) for i,s in enumerate(SCENES)])
json.dump(meta,open(os.path.join(ROOT,"timing.json"),"w"),ensure_ascii=False,indent=1)
print(json.dumps(meta,ensure_ascii=False))
print("done",out)
