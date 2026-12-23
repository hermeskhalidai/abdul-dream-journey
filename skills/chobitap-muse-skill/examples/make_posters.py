#!/usr/bin/env python3
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math, os

W,H=1080,1350
NAVY=(18,32,63); NAVY2=(10,20,42); ORANGE=(245,130,32); ORANGE2=(255,160,60)
WHITE=(255,255,255); CREAM=(255,246,235); INK=(18,32,63); MUT=(190,203,228)
TEAL=(24,184,166); PINK=(240,98,146); GOLD=(255,193,7); LIGHT=(235,241,255)
OUT=os.path.expanduser("~/workspace/chobitap/viral")
LOGO=os.path.expanduser("~/workspace/chobitap/chobitap-logo-v2-dark.png")

FB="/usr/share/fonts/truetype/noto/NotoSansBengali-ExtraBold.ttf"
FB2="/usr/share/fonts/truetype/noto/NotoSansBengali-Bold.ttf"
FR="/usr/share/fonts/truetype/noto/NotoSansBengali-Regular.ttf"
FM="/usr/share/fonts/truetype/noto/NotoSansBengali-Medium.ttf"
FS="/usr/share/fonts/truetype/noto/NotoSansBengali-SemiBold.ttf"
EN="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
ENR="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

def font(path,size): return ImageFont.truetype(path,size)
def tw(d,text,f):
    b=d.textbbox((0,0),text,font=f); return b[2]-b[0]
def fit(d,text,path,size,maxw):
    while size>20 and tw(d,text,font(path,size))>maxw: size-=4
    return font(path,size)
def center(d,y,text,path,size,color,maxw=940,spacing=None):
    f=fit(d,text,path,size,maxw)
    d.text((W//2,y),text,font=f,fill=color,anchor="ma")
    return y+f.size+(spacing if spacing is not None else int(f.size*0.28))
def left(d,x,y,text,path,size,color,maxw=900):
    f=fit(d,text,path,size,maxw)
    d.text((x,y),text,font=f,fill=color,anchor="la")
    return y+f.size+int(f.size*0.3)
def rr(d,box,r,fill=None,outline=None,width=1):
    d.rounded_rectangle(box,radius=r,fill=fill,outline=outline,width=width)
def pill(d,cx,y,text,fill,tcolor,path=FB2,size=38,padx=34,h=72):
    f=fit(d,text,path,size,900); w=tw(d,text,f)+padx*2
    rr(d,[cx-w//2,y,cx+w//2,y+h],h//2,fill=fill)
    d.text((cx,y+h//2),text,font=f,fill=tcolor,anchor="mm")
    return y+h
def bullets(d,x,y,items,color=WHITE,check=ORANGE,size=42,gap=22,maxw=860):
    for it in items:
        f=fit(d,it,FS,size,maxw-70)
        cy=y+f.size//2+4
        d.ellipse([x,cy-19,x+38,cy+19],fill=check)
        d.line([(x+10,cy),(x+17,cy+8),(x+29,cy-9)],fill=WHITE,width=6,joint="curve")
        d.text((x+56,y),it,font=f,fill=color,anchor="la")
        y+=f.size+gap
    return y
def logo_img(size):
    im=Image.open(LOGO).convert("RGB").resize((size,size),Image.LANCZOS)
    mask=Image.new("L",(size,size),0); md=ImageDraw.Draw(mask)
    md.rounded_rectangle([0,0,size,size],radius=int(size*0.18),fill=255)
    out=Image.new("RGBA",(size,size),(0,0,0,0)); out.paste(im,(0,0)); out.putalpha(mask)
    return out
def footer(img,dark=True,cta="এখনই ব্যবহার করুন"):
    d=ImageDraw.Draw(img)
    # bottom band
    band=NAVY2 if dark else NAVY
    d.rectangle([0,H-150,W,H],fill=band)
    d.rectangle([0,H-150,W,H-142],fill=ORANGE)
    img.paste(logo_img(104),(56,H-128),logo_img(104))
    d=ImageDraw.Draw(img)
    d.text((182,H-118),"ছবিট্যাপ",font=font(FB,44),fill=WHITE,anchor="la")
    d.text((182,H-62),"chobitap.pages.dev",font=font(EN,34),fill=ORANGE2,anchor="la")
    # CTA right
    f=font(FB2,36); t=cta; w=tw(d,t,f)+56
    rr(d,[W-56-w,H-112,W-56,H-40],36,fill=ORANGE)
    d.text((W-56-w//2,H-76),t,font=f,fill=WHITE,anchor="mm")
def header_logo(img,x=56,y=44,size=92,light=False,en_color=None):
    img.paste(logo_img(size),(x,y),logo_img(size))
    d=ImageDraw.Draw(img)
    col=WHITE if not light else NAVY
    d.text((x+size+22,y+8),"ছবিট্যাপ",font=font(FB,46),fill=col,anchor="la")
    d.text((x+size+22,y+62),"ChobiTap",font=font(EN,28),fill=en_color or ORANGE,anchor="la")
    return d
def deco_circles(d,pts):
    for (x,y,r,c) in pts:
        d.ellipse([x-r,y-r,x+r,y+r],outline=c,width=3)
def photo_scene(d,box,pixel=False,sky=(135,206,250)):
    x0,y0,x1,y1=box
    # draw on temp then pixelate if needed
    w,h=x1-x0,y1-y0
    t=Image.new("RGB",(w,h),sky); td=ImageDraw.Draw(t)
    td.ellipse([w*0.66,h*0.10,w*0.66+h*0.34,h*0.10+h*0.34],fill=(255,180,40))
    td.polygon([(0,h),(w*0.42,h*0.34),(w*0.72,h)],fill=(28,70,120))
    td.polygon([(w*0.36,h),(w*0.70,h*0.46),(w,h)],fill=(18,32,63))
    td.rectangle([0,h*0.86,w,h],fill=(38,160,110))
    if pixel:
        small=t.resize((max(8,w//28),max(8,h//28)),Image.NEAREST)
        t=small.resize((w,h),Image.NEAREST).filter(ImageFilter.GaussianBlur(2))
    return t
def paste_rounded(img,src,box,r=28,border=None,bw=6):
    x0,y0,x1,y1=box; w,h=x1-x0,y1-y0
    src=src.resize((w,h),Image.LANCZOS)
    mask=Image.new("L",(w,h),0); md=ImageDraw.Draw(mask)
    md.rounded_rectangle([0,0,w,h],radius=r,fill=255)
    img.paste(src,(x0,y0),mask)
    if border:
        d=ImageDraw.Draw(img); rr(d,box,r,outline=border,width=bw)
def badge(d,cx,cy,text,fill,tcolor,size=34):
    f=fit(d,text,FB2,size,420); w=tw(d,text,f)+44; h=62
    rr(d,[cx-w//2,cy-h//2,cx+w//2,cy+h//2],31,fill=fill)
    d.text((cx,cy),text,font=f,fill=tcolor,anchor="mm")

# ---------- 1 PROBLEM ----------
def p1():
    img=Image.new("RGB",(W,H),NAVY); d=ImageDraw.Draw(img)
    deco_circles(d,[(980,120,150,(35,55,95)),(60,1080,120,(35,55,95)),(1010,760,70,(35,55,95))])
    d=header_logo(img)
    y=176
    y=center(d,y,"মেসেঞ্জারে ছবি পাঠালে",FB,84,WHITE)
    y=center(d,y,"কোয়ালিটি নষ্ট?",FB,96,ORANGE)
    y+=8
    y=center(d,y,"ছবিট্যাপে পাঠান অরিজিনাল কোয়ালিটিতে",FS,44,MUT)
    # comparison cards
    y+=26
    # left pixel
    rr(d,[70,y,510,y+330],32,fill=WHITE)
    paste_rounded(img,photo_scene(d,(0,0,400,230),pixel=True),[90,y+20,490,y+250],22)
    d=ImageDraw.Draw(img)
    center_x=290
    d.text((center_x,y+282),"আগে: ঝাপসা",font=font(FB2,40),fill=(200,60,60),anchor="mm")
    # right sharp
    rr(d,[570,y,1010,y+330],32,fill=WHITE)
    paste_rounded(img,photo_scene(d,(0,0,400,230),pixel=False),[590,y+20,990,y+250],22)
    d=ImageDraw.Draw(img)
    d.text((790,y+282),"ছবিট্যাপ: অরিজিনাল",font=font(FB2,40),fill=(20,140,90),anchor="mm")
    badge(d,540,y+165,"বনাম",ORANGE,WHITE,34)
    y=y+330+42
    bullets(d,120,y,["প্রতি ফাইল সর্বোচ্চ ৪৫ এমবি","অ্যাপ খুলে এক ট্যাপে গ্যালারিতে সেভ","ফ্রি — প্রতিদিন ১০টা পাঠানো যায়"],size=44,gap=20)
    footer(img)
    img.save(f"{OUT}/poster-1-problem.png")

# ---------- 2 WEDDING ----------
def p2():
    img=Image.new("RGB",(W,H),CREAM); d=ImageDraw.Draw(img)
    # orange top arc
    d.ellipse([-220,-330,1300,240],fill=ORANGE)
    d.ellipse([-220,-360,1300,210],fill=(255,145,50))
    d=header_logo(img,light=False,en_color=WHITE)
    # rings
    cx,cy=855,118
    d.ellipse([cx-62,cy-42,cx+22,cy+42],outline=WHITE,width=13)
    d.ellipse([cx-8,cy-42,cx+76,cy+42],outline=GOLD,width=13)
    d.polygon([(cx+34,cy-78),(cx+52,cy-48),(cx+16,cy-48)],fill=WHITE)
    y=268
    y=center(d,y,"বিয়ের ছবি সবার কাছে",FB,88,NAVY)
    y=center(d,y,"অরিজিনাল কোয়ালিটিতে",FB,88,ORANGE)
    y+=6
    y=center(d,y,"পরিবার-বন্ধুদের গ্রুপে একবারেই পাঠান",FS,44,(90,100,125))
    # three tilted-ish photo cards (straight, overlapping)
    y+=30
    cards=[(70,y,430,y+300,(255,205,210)),(360,y+36,720,y+336,(135,206,250)),(650,y,1010,y+300,(255,224,178))]
    for i,(x0,y0,x1,y1,sky) in enumerate(cards):
        rr(d,[x0-8,y0-8,x1+8,y1+44],30,fill=WHITE)
        paste_rounded(img,photo_scene(d,(0,0,x1-x0,y1-y0),sky=sky),[x0,y0,x1,y1],22)
        d=ImageDraw.Draw(img)
    # heart
    hx,hy=540,y+150
    d.ellipse([hx-52,hy-40,hx-2,hy+10],fill=PINK); d.ellipse([hx+2,hy-40,hx+52,hy+10],fill=PINK)
    d.polygon([(hx-50,hy-6),(hx+50,hy-6),(hx,hy+62)],fill=PINK)
    y=y+400
    bullets(d,110,y,["গ্রুপে পাঠান — সবাই একসাথে পাবেন","কিউআর / ইনভাইট / নম্বর দিয়ে যোগ করুন","অ্যাপ খুলে এক ট্যাপে গ্যালারিতে সেভ"],color=NAVY,size=44,gap=20)
    footer(img)
    img.save(f"{OUT}/poster-2-wedding.png")

# ---------- 3 PHOTOGRAPHER ----------
def p3():
    img=Image.new("RGB",(W,H),NAVY2); d=ImageDraw.Draw(img)
    # diagonal orange stripe right
    d.polygon([(760,0),(1080,0),(1080,1350),(980,1350)],fill=(24,42,78))
    d.polygon([(1010,0),(1080,0),(1080,1350),(1040,1350)],fill=ORANGE)
    d=header_logo(img)
    pill(d,270,168,"ফটোগ্রাফারদের জন্য",ORANGE,WHITE,size=38,h=68)
    y=268
    y=left(d,70,y,"ক্লায়েন্টকে ছবি পাঠাতে",FB,82,WHITE,maxw=940)
    y=left(d,70,y,"কোয়ালিটি হারাবেন কেন?",FB,82,ORANGE,maxw=940)
    y+=10
    y=left(d,70,y,"অরিজিনাল ফাইল পাঠান সরাসরি ক্লায়েন্টের কাছে",FS,42,MUT,maxw=920)
    # camera illustration left + phone right
    y+=18
    # camera body
    cx0,cy0=90,y+40
    rr(d,[cx0,cy0+60,cx0+520,cy0+320],44,fill=(32,52,92),outline=(70,95,145),width=4)
    rr(d,[cx0+170,cy0,cx0+350,cy0+90],28,fill=(32,52,92),outline=(70,95,145),width=4)
    d.ellipse([cx0+160,cy0+95,cx0+360,cy0+295],fill=NAVY2,outline=ORANGE,width=12)
    d.ellipse([cx0+210,cy0+145,cx0+310,cy0+245],fill=(45,90,160))
    d.ellipse([cx0+235,cy0+165,cx0+275,cy0+205],fill=(170,215,255))
    d.ellipse([cx0+430,cy0+105,cx0+478,cy0+153],fill=ORANGE)
    rr(d,[cx0+36,cy0+105,cx0+120,cy0+140],16,fill=GOLD)
    # arrow to phone
    ay=cy0+190
    d.line([(640,ay),(730,ay)],fill=ORANGE,width=14)
    d.polygon([(730,ay-26),(782,ay),(730,ay+26)],fill=ORANGE)
    # phone
    px0,py0=800,y
    rr(d,[px0,py0,px0+200,py0+360],36,fill=WHITE)
    paste_rounded(img,photo_scene(d,(0,0,168,260)),[px0+16,py0+30,px0+184,py0+290],20)
    d=ImageDraw.Draw(img)
    d.ellipse([px0+82,py0+308,px0+118,py0+344],outline=NAVY,width=5)
    badge(d,350,cy0+352,"সর্বোচ্চ ৪৫ এমবি / ফাইল",ORANGE,WHITE,34)
    y=y+412
    bullets(d,90,y,["গ্রুপে ক্লায়েন্ট-পরিবার সবাইকে একসাথে","নেট না থাকলে অফলাইন কিউ — পরে নিজে যাবে","মাঝপথে থামলে আবার সেখান থেকেই শুরু"],size=41,gap=14,maxw=920)
    footer(img)
    img.save(f"{OUT}/poster-3-photographer.png")

# ---------- 4 REFERRAL ----------
def p4():
    img=Image.new("RGB",(W,H),ORANGE); d=ImageDraw.Draw(img)
    deco_circles(d,[(90,180,110,(255,165,80)),(990,1050,140,(255,165,80)),(980,160,70,(255,165,80))])
    d=header_logo(img,en_color=NAVY)
    y=190
    y=center(d,y,"বন্ধুকে আনুন,",FB,92,WHITE)
    y=center(d,y,"প্রতিদিন আরও",FB,92,NAVY)
    # huge +10
    y+=6
    f=font(FB,230)
    d.text((W//2-150,y),"+১০",font=f,fill=WHITE,anchor="ma",stroke_width=3,stroke_fill=NAVY)
    d.text((W//2+215,y+118),"টা করে",font=font(FB,64),fill=NAVY,anchor="ma")
    y+=300
    # white card conditions
    rr(d,[80,y,1000,y+330],40,fill=WHITE)
    yy=y+36
    yy=center(d,yy,"ফ্রি প্রতিদিন ১০টা দিয়ে শুরু",FB2,48,NAVY)
    yy=center(d,yy,"প্রতি বন্ধুর জন্য প্রতিদিন +১০",FB2,48,ORANGE)
    yy=center(d,yy,"সর্বোচ্চ প্রতিদিন ৫০টা পর্যন্ত",FB2,48,NAVY)
    yy+=8
    center(d,yy,"শর্ত: বন্ধু প্রথম ছবি/ভিডিও পাঠালে বা পেলে বোনাস চালু হবে",FM,34,(100,110,135),maxw=860)
    y=y+330+36
    center(d,y,"ইনভাইট লিংক পাঠান — বন্ধু যোগ দিলেই হিসাব শুরু",FS,40,WHITE)
    footer(img)
    img.save(f"{OUT}/poster-4-referral.png")

# ---------- 5 PREMIUM ----------
def p5():
    img=Image.new("RGB",(W,H),NAVY); d=ImageDraw.Draw(img)
    # gold rays / circles
    for r in (520,420,320):
        d.ellipse([W//2-r,430-r,W//2+r,430+r],outline=(35,55,95),width=3)
    d=header_logo(img)
    pill(d,W//2,176,"প্রিমিয়াম",GOLD,NAVY,size=42,h=72)
    y=278
    y=center(d,y,"মাত্র",FB,64,MUT)
    # huge price
    d.text((W//2,y),"৪৯ টাকা",font=font(FB,215),fill=ORANGE,anchor="ma")
    y+=275
    y=center(d,y,"প্রতি মাসে — আনলিমিটেড পাঠান",FB,62,WHITE)
    y+=14
    y=center(d,y,"ছবি হোক বা ভিডিও, অরিজিনাল কোয়ালিটিতে",FS,42,MUT)
    y+=34
    # payment pills row
    pays=["বিকাশ","নগদ","রকেট","উপায়"]
    widths=[]
    for p in pays:
        widths.append(tw(d,p,font(FB2,44))+64)
    total=sum(widths)+3*24; x=(W-total)//2
    for p,w in zip(pays,widths):
        rr(d,[x,y,x+w,y+84],42,fill=WHITE)
        d.text((x+w//2,y+42),p,font=font(FB2,44),fill=NAVY,anchor="mm")
        x+=w+24
    y+=84+44
    bullets(d,150,y,["প্রতি ফাইল সর্বোচ্চ ৪৫ এমবি","অ্যাপ খুলে এক ট্যাপে গ্যালারিতে সেভ"],size=44,gap=18)
    footer(img,cta="প্রিমিয়াম নিন")
    img.save(f"{OUT}/poster-5-premium49.png")

# ---------- 6 VIDEO ----------
def p6():
    img=Image.new("RGB",(W,H),(14,26,54)); d=ImageDraw.Draw(img)
    # teal/orange blobs
    d.ellipse([-180,820,420,1420],fill=(16,60,70))
    d.ellipse([760,-220,1260,280],fill=(22,44,84))
    d=header_logo(img)
    y=182
    y=center(d,y,"ভিডিওও পাঠান",FB,98,WHITE)
    y=center(d,y,"অরিজিনাল কোয়ালিটিতে",FB,84,TEAL)
    y+=20
    # video player card
    rr(d,[90,y,990,y+430],40,fill=WHITE)
    paste_rounded(img,photo_scene(d,(0,0,860,320),sky=(90,160,230)),[115,y+25,965,y+345],26)
    d=ImageDraw.Draw(img)
    # play button
    cx,cy=W//2,y+185
    d.ellipse([cx-72,cy-72,cx+72,cy+72],fill=ORANGE,outline=WHITE,width=6)
    d.polygon([(cx-26,cy-40),(cx-26,cy+40),(cx+44,cy)],fill=WHITE)
    badge(d,240,y+70,"ভিডিও",NAVY,WHITE,34)
    # progress bar
    rr(d,[140,y+372,940,y+392],10,fill=(220,228,245))
    rr(d,[140,y+372,620,y+392],10,fill=ORANGE)
    d.ellipse([600,y+362,640,y+402],fill=ORANGE,outline=WHITE,width=4)
    y=y+430+42
    bullets(d,110,y,["প্রতি ফাইল সর্বোচ্চ ৪৫ এমবি","নেট কেটে গেলে আবার সেখান থেকেই শুরু","অ্যাপ খুলে এক ট্যাপে গ্যালারিতে সেভ"],size=44,gap=20)
    footer(img)
    img.save(f"{OUT}/poster-6-video.png")

for fn in (p1,p2,p3,p4,p5,p6): fn()

# contact sheet 3x2
names=["poster-1-problem.png","poster-2-wedding.png","poster-3-photographer.png",
       "poster-4-referral.png","poster-5-premium49.png","poster-6-video.png"]
thumb_w,thumb_h=540,675
sheet=Image.new("RGB",(thumb_w*3+40,thumb_h*2+30),(240,240,240))
for i,n in enumerate(names):
    im=Image.open(f"{OUT}/{n}").resize((thumb_w,thumb_h),Image.LANCZOS)
    sheet.paste(im,(10+(i%3)*(thumb_w+10),10+(i//3)*(thumb_h+10)))
sheet.save(f"{OUT}/contact-sheet.png")
print("done",names)
