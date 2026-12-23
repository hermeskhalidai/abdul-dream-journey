# মোশনকথা — মোশন-গ্রাফিক্স টেকনিক গবেষণা (টিউটোরিয়াল + খোলা সোর্স)

তারিখ: মঙ্গলবার ২২ ডিসেম্বর ২০২৬। লক্ষ্য: এক-ফাইল ক্যানভাস রেন্ডারার (`~/workspace/motionkotha/index.html`) MotionZ Pro-র চেয়ে ভালো করা — কারও কোড/অ্যাসেট নকল নয়, পেইড কিছু নয়। আগের নোট `opensource-research.md` পড়া হয়েছে; GSAP লাইসেন্স সতর্কতা সেখানে আছে, এখানে পুনরাবৃত্তি নয়।

## ০. বর্তমান কোডের অবস্থা (যা বদলাতে হবে)

- `ease` = easeOutCubic, `easeBack` s=1.70158 (শীর্ষ overshoot ঠিক ১০.০%, t≈0.58-এ), `easeOutExpo` আছে।
- `springP`: gentle [k=90,c=17] ζ=0.896, overshoot ০.২%, ৯০%-এ পৌঁছায় ০.৩৬s, settle(১%) ~০.৫৩s — **বেশি ধীর/ঢিলা**। snappy [170,19] ζ=0.729, overshoot ৩.৫%, t90=০.২১s, settle ~০.৫১s — ভালো। bouncy [150,13] ζ=0.531, overshoot ১৪.০%, settle ~০.৭১s — ব্যাজের জন্য ঠিক, কার্ড/টেক্সটে বেশি।
- ক্যামেরা: `sc = base*(1+zoom*q)` — **লিনিয়ার জুম** (নিচে §৬-এ exponential করতে হবে); pan লিনিয়ার q দিয়ে — শুরু/শেষে হঠাৎ থামে।
- ট্রানজিশন: শুধু alpha+blur+scale; exit সময় `min(.4,cut)` — enter-এর সমান লম্বা হতে পারে (নিয়ম: exit ৩০–৫০% ছোট)।
- আইটেম প্রবেশ `itemProgress`-এ শব্দ-সময়ে বাঁধা আছে — ভালো ভিত্তি; কিন্তু অ্যানিমেশন শব্দের মুহূর্তে *শুরু* হয়, *ল্যান্ড* করে না (§৮)।

---

## ১. প্রিমিয়াম গতির মূল নিয়ম (সব উৎসে একই)

1. **অসমতা (asymmetry):** ঢোকা = ease-out (দ্রুত শুরু, লম্বা নরম settle), বের হওয়া = ease-in এবং enter-এর **৫০–৭৫% সময়ে**, পর্দায় থাকা অবস্থায় সরা = ease-in-out। Material 3-র জোড়া: enter 400ms emphasized-decelerate, exit 200ms emphasized-accelerate, on-screen 500ms emphasized। উৎস: https://m3.material.io/styles/motion/easing-and-duration
2. **লিনিয়ার গতি = অপেশাদার চিহ্ন।** একমাত্র ব্যতিক্রম: ধীর ক্যামেরা push/pan (ধ্রুব বেগ) ও progress bar।
3. **এক মুহূর্তে একটাই প্রধান গতি** — চোখ একটাই অনুসরণ করতে পারে; বাকি সব হয় স্থির, নয়তো গৌণ (secondary)।
4. **দূরত্ব বাড়লে সময় বাড়ে**, কিন্তু রৈখিকভাবে নয়: `duration ≈ base + k*sqrt(distance)` ধাঁচে। ১২px ওঠা আর অর্ধেক-স্ক্রিন সরা এক সময়ে নয়।
5. **শেষ ফ্রেমে ঠিক মানে স্ন্যাপ** — settle-এর পর ১px জিটার থাকলে প্রিমিয়াম ভাব ভাঙে। `if(p>0.999) value=target` বাধ্যতামূলক।
6. **Hold-ই পড়ার সময়:** টেক্সট ল্যান্ড করার পর স্থির থাকাটাই আসল; প্রবেশ/প্রস্থান শুধু সাজ।

## ২. ইজিং মান — সরাসরি বসানোর টেবিল

cubic-bezier(x1,y1,x2,y2); x=সময়, y=অগ্রগতি। y>1 ⇒ overshoot, y<0 ⇒ anticipation।

| টোকেন | cubic-bezier | কাজ | সময়কাল (ভিডিও, 720×1280) |
|---|---|---|---|
| `enter` (easeOutExpo) | 0.16, 1, 0.30, 1 | টেক্সট/কার্ড প্রবেশের ডিফল্ট | 300–500ms |
| `heroEnter` (M3 emph-decel) | 0.05, 0.70, 0.10, 1 | দৃশ্যের একমাত্র হিরো উপাদান | 380–520ms |
| `enterSoft` (easeOutQuint) | 0.22, 1, 0.36, 1 | শান্ত/সিনেমাটিক স্টাইল | 450–650ms |
| `enterCubic` | 0.33, 1, 0.68, 1 | ছোট উপাদান, আইকন চিপ | 220–350ms |
| `move` (easeInOutCubic) | 0.65, 0, 0.35, 1 | পর্দায় থাকা অবস্থায় সরা/রিলেআউট | 300–450ms |
| `movePunch` (easeInOutQuart) | 0.76, 0, 0.24, 1 | ক্যামেরা push-through, whip | 350–550ms |
| `exit` (easeInExpo-ঘেঁষা) | 0.70, 0, 0.84, 0 | প্রস্থান (enter-এর ৫০–৭০%) | 160–280ms |
| `exitSoft` (M3 emph-accel) | 0.30, 0, 0.80, 0.15 | নরম ফেড-আউট | 200–300ms |
| `pop` (easeOutBack) | 0.34, 1.56, 0.64, 1 | শুধু ব্যাজ/কীওয়ার্ড/সংখ্যা | 300–450ms |
| `anticipate` (easeInOutBack) | 0.68, -0.60, 0.32, 1.60 | হিরো পপ (আগে টান, পরে overshoot) | 450–600ms |

উৎস: https://www.agskills.dev/iart-ai/motion-design-skills/animation-principles?file=references%2Feasing-curves.md ; https://m3.material.io/styles/motion/easing-and-duration/tokens-specs/ ; https://www.remotion.dev/docs/easing

বহুপদী (polynomial) রূপ — bezier solver ছাড়াই চলবে:
- easeOutCubic `1-(1-t)^3`; easeOutQuart `1-(1-t)^4`; easeOutQuint `1-(1-t)^5`
- easeOutExpo `t>=1?1:1-2^(-10t)` (t=0.5-এই ৯৬.৯% পৌঁছে যায় — লম্বা লেজটাই প্রিমিয়াম)
- easeInCubic `t^3`; easeInOutCubic `t<.5?4t^3:1-((-2t+2)^3)/2`
- easeOutBack(s): `1+(s+1)(t-1)^3+s(t-1)^2` — s=1.2 ⇒ overshoot ৫.৩%; s=1.70158 ⇒ ১০.০%; s=2.2 ⇒ ১৫.৪%; s=2.7 ⇒ ২১.৩%। **কার্ড/টেক্সটে s≤1.2, আইকনে 1.7, হিরো ব্যাজে সর্বোচ্চ 2.2।**

### After Effects Graph Editor থেকে অনুবাদ
- F9 Easy Ease = দুই দিকেই ~৩৩% influence — শুধু শুরু, শেষ নয়।
- পেশাদার মান: **outgoing influence ১০–২৫% (দ্রুত লঞ্চ), incoming ৭৫–৯০% (লম্বা settle)**; শান্ত ভাসমান গতিতে দুই দিক ৫০–৬৫%। উপরের `enter`/`heroEnter` bezier ঠিক এই আকারেরই গাণিতিক রূপ।
- উৎস: https://www.agskills.dev/iart-ai/motion-design-skills/animation-principles?file=references%2Feasing-graph-editor.md ; https://helpx.adobe.com/ro/after-effects/using/speed.html ; https://billoxd.site/articles/motion-design-easing-curves-graph-editor-mastery

### সময়কালের সিঁড়ি (উপাদান অনুযায়ী)
| উপাদান | enter | exit |
|---|---|---|
| মাইক্রো (আন্ডারলাইন, চেকমার্ক, কারেট) | 120–220ms | 100–160ms |
| আইকন/চিপ/শব্দ | 240–380ms | 160–240ms |
| কার্ড/সারি | 320–480ms | 200–300ms |
| হেডলাইন/হিরো | 400–600ms | 240–360ms |
| পূর্ণ-স্ক্রিন ট্রানজিশন | 400–650ms | — |
| ক্যামেরা push-through | 500–900ms | — |

প্রবেশ ৮০০ms-এর বেশি হলে ভিডিও ঢিলা লাগে; ২০০ms-এর কম হলে চোখ ধরতে পারে না (শুধু slam-ধাঁচে ব্যতিক্রম)।

## ৩. স্প্রিং পদার্থবিদ্যা — গণিত ও প্রিসেট

সমীকরণ: `m·a = -k·x - c·v`; ωn=√(k/m); **ζ = c/(2√(k·m))**।
- ζ<1: overshoot হয়; ζ=1: overshoot ছাড়া দ্রুততম settle; ζ>1: ধীরে গড়িয়ে আসে।
- Overshoot % = `100·exp(-πζ/√(1-ζ²))` (ζ=0.9⇒০.২%, 0.75⇒২.৮%, 0.64⇒৭.৩%, 0.53⇒১৪%, 0.5⇒১৬.৩%)।
- বিশ্লেষণাত্মক রূপ (বর্তমান `springP`-র মতোই, নির্ধারিত — এটাই ঠিক পথ):
  `x(t)=1-e^(-ζωn·t)·(cos(ωd·t)+(ζωn/ωd)·sin(ωd·t))`, ωd=ωn√(1-ζ²)।
- বেগ (velocity) দরকার motion-blur/smear-এর জন্য — একই সূত্রের অন্তরজ: `v(t)=(ωn²/ωd)·e^(-ζωn·t)·sin(ωd·t)`।

যাচাইকৃত নজির মান: react-spring default [170,26] ζ≈1.0 overshoot ০% settle ০.৭১s; gentle [120,14] ৭.৪%; wobbly [180,12] ২০.৮%; Motion scale default [550,30] ৭.৩% settle ০.৪৫s; Motion x/y [500,25] ১২%; snappy [400,30] ২.৮%। Remotion ডিফল্ট k=100,c=10 (ζ=0.5, ১৬% overshoot — ভিডিওর জন্য বেশি), damping 200 ≈ overshoot নেই। উৎস: https://vawe.dev/springs ; https://www.remotion.dev/docs/easing

### মোশনকথার প্রস্তাবিত প্রিসেট (বর্তমানের বদলে)
| প্রিসেট | k, c | ζ | overshoot | t90 | settle(১%) | ব্যবহার |
|---|---|---|---|---|---|---|
| `text` | 260, 30 | 0.93 | ~০% | 0.22s | 0.35s | হেডলাইন/শব্দ (পড়া নষ্ট নয়) |
| `card` | 220, 26 | 0.88 | ০.৩% | 0.22s | 0.32s | কার্ড/সারি/প্যানেল |
| `snappy` | 400, 30 | 0.75 | ২.৮% | 0.14s | 0.33s | আইটেম, চেকলিস্ট টিক |
| `icon` | 320, 22 | 0.62 | ৮.৬% | 0.13s | 0.35s | আইকন চিপ, অ্যাপ টাইল |
| `badge` | 280, 18 | 0.54 | ১৩.৫% | 0.13s | 0.52s | ব্যাজ/সিল/হিরো সংখ্যা শুধু |
| `camera` | 90, 19 | 1.00 | ০% | 0.41s | ০.৬৬s | ক্যামেরা সরা (কোনো দোলন নয়) |

নিয়ম: **বড় উপাদান = কম k, বেশি ζ** (ভারী জিনিস ধীরে, দোলে না); ছোট = বেশি k, কম ζ। Overshoot বাজেট: টেক্সট ০–২%, কার্ড ২–৪%, আইকন ৬–১০%, ব্যাজ ১০–১৫% — এর বেশি হলেই খেলনা-ভাব।

### Inertial bounce (AE টিউটোরিয়ালের ধারণা, নিজের সূত্রে)
কীফ্রেম থামার পর বেগ থেকে দোলন: `offset(t)=v0·A·sin(2πf·t)·e^(-d·t)`; প্রচলিত মান A≈0.1, f=1.5–2.0Hz, d=2 (নরম) থেকে 5–6 (দ্রুত থামে)। স্প্রিং প্রিসেট থাকলে আলাদা দরকার নেই; কাউন্টার থামার মুহূর্তে স্কেল-পালসে কাজের। উৎস: https://photography.tutsplus.com/tutorials/how-to-animate-inertial-bounce-expressions-in-after-effects--cms-41469

টিউটোরিয়াল নজির (পাবলিক বিবরণ/ট্রান্সক্রিপ্ট থেকে): overshoot কীফ্রেম ধাঁচ 0%→120% (0.3s)→95% (0.5s)→100% (0.7s), সঙ্গে rotation -12°→6°→0° — অর্থাৎ একবারের বেশি দোলন নয়, দ্বিতীয় দোলন প্রথমের ~১/৪। উৎস: https://www.cerdasinovasidigital.com/en/tutorial/after-effects-26-overshoot-bounce ; https://infinitecreation.io/tutorial-kinetic-ae

## ৪. উপাদান প্রবেশের ক্রম (choreography)

দৃশ্যের বিল্ড-ক্রম — প্রতিটি ধাপ আগেরটির ~৬০% শেষ হলে শুরু (overlap, অপেক্ষা নয়):
1. **পেছন/ক্যামেরা** প্রথমে স্থির হয় (0ms) — মঞ্চ আগে, অভিনেতা পরে।
2. **কন্টেইনার/কার্ড** (0–80ms দেরি) — খালি কার্ড আগে আসে, লেখা তার ভেতরে পরে।
3. **হিরো উপাদান** (আইকন/সংখ্যা/হেডলাইন) — দৃশ্যের একটাই।
4. **সহায়ক লেখা** হিরোর 60–120ms পরে।
5. **সারি/আইটেম** stagger-এ, শব্দের সময়ে (§৮)।
6. **অ্যাকসেন্ট শেষে**: আন্ডারলাইন আঁকা, রিং বার্স্ট, চেকমার্ক — payoff সবশেষে, তার আগে 0.3–0.75s নীরবতা (stillness) দিলে payoff বড় লাগে।

Stagger সংখ্যা:
- সারি/কার্ড: **50–90ms** ব্যবধান; শব্দ: **35–65ms**; গ্রিড: দূরত্ব অনুযায়ী `delay = 45ms * sqrt(dx²+dy²)/cellSize` (কেন্দ্র বা পড়ার দিক থেকে)।
- **মোট stagger ≤ 500ms** এবং দৃশ্যের দৈর্ঘ্যের ≤২৫%। বেশি আইটেম হলে ব্যবধান কমাও: `step = min(80, 420/(n-1)) ms`।
- Stagger-এর দেরিতেও ইজিং: পরেরগুলো ক্রমশ কাছাকাছি (`delay_i = total*(i/(n-1))^0.8`) — ঢেউয়ের মতো।
- বাংলা: **শব্দ-ভিত্তিকই নিয়ম** (যুক্তাক্ষর ভাঙবে অক্ষরে); অক্ষর লাগলে grapheme cluster, তবু ঝুঁকি।

হিরো বিল্ডের ধাপ (30fps ফ্রেমে): anticipation 2–4f (বিপরীতে ৫–৮%: scale 0.95 বা 8–12px ডিপ) → main 8–12f → overshoot 2–3f (6–10px বা scale 1.03–1.08) → settle 3–6f → hold ≥12–18f। মোট 18–24f (0.6–0.8s)। উৎস: https://skillmd.com/skills/jokerhtml/motion-graphics ; https://skillzs.dev/skills/phantomtonyt/motion-design-skills/kinetic-typography

## ৫. ১২ নীতি — ক্যানভাস সংখ্যায়

উৎস: https://www.pluralsight.com/resources/blog/software-development/understanding-12-principles-animation ; https://omebly.com/blog/12-principles-of-animation/
- **Squash & stretch (আয়তন রক্ষা):** `sx = 1/sqrt(sy)`। পপে sy=1.08 হলে sx=0.962। টেক্সটে সর্বোচ্চ ±৩%, আইকনে ±৮%, ব্যাজে ±১২%। স্কেল সবসময় **baseline/anchor থেকে**, কেন্দ্র থেকে টেক্সট স্কেল করলে baseline পিক্সেল-গ্রিডে লাফায় (judder)।
- **Anticipation:** মূল গতির আগে বিপরীতে ৫–১০%, 80–160ms। শুধু হিরো মুহূর্তে; সবকিছুতে দিলে ঢিলা লাগে।
- **Follow-through / overlapping:** অংশগুলো 2–4 ফ্রেম (65–130ms) পিছিয়ে; প্রান্তের অংশ সবচেয়ে দেরিতে আসে, সবচেয়ে বেশি overshoot করে। কার্ড→আইকন→লেবেল এই শৃঙ্খলেই।
- **Arcs:** সোজা রেখায় নয় — পথে লম্ব দিকে `arc = sin(p·π) * dist * 0.06~0.12` বাঁক। স্লাইড-ইনে y-তে 6–14px বাঁক দিলেই জীবন্ত।
- **Secondary action:** প্রধান গতি থামার পর গৌণ গতি (ছায়া বড় হওয়া, গ্লো, কণা) 150–300ms ধরে মিলিয়ে যায়। ছায়া: উঠলে offsetY 4→20px, blur 14→46, alpha .16→.10 (বর্তমান softCard ক্যাশে দুই অবস্থা রেখে crossfade)।
- **Staging:** এক দৃশ্যে এক ধারণা; হিরো ফ্রেমের প্রস্থের ৫০–৮০% জুড়ে (kinetic) বা স্পষ্ট কেন্দ্রে।
- **Timing=ওজন:** ভারী/বড় = বেশি ফ্রেম + কম overshoot; হালকা/ছোট = কম ফ্রেম + বেশি overshoot।

## ৬. ক্যামেরা নিয়ম

- **Exponential জুম (সবচেয়ে জরুরি সংশোধন):** লিনিয়ার স্কেলে শেষদিকে গতি কমে যাওয়ার ভ্রম হয়। সঠিক: `s(t)=s0*(s1/s0)^u(t)` যেখানে u ইজড অগ্রগতি। উৎস: https://tinyvid.tv/guides/deadpan-camera-push-ins-ken-burns-math
- **গতির বাজেট:** শান্ত push ০.৮–১.৫%/s (দৃশ্যে মোট ৪–৮%); সাধারণ explainer ৮–১২% পুরো দৃশ্যে; জোরের push-in 1.00→1.18, 1.8–3.2s-এ, easeOutQuint; punch-in কীওয়ার্ডে 1.00→1.09–1.25, 180–300ms, তারপর ধীরে 1.03-এ ফেরা (বর্তমান bold-এর `1+.09*exp(-5t)` ধাঁচ ঠিক, শুধু decay 5→3.5 করলে নরম)।
- **Pan:** আগে 110–120% স্কেল করে জায়গা রাখো, সরা ফ্রেম-প্রস্থের ৫–১০% (720px-এ 36–72px) পুরো দৃশ্যে; দিক অর্থবহ (পরের বাক্যের দিকে)। ৬s-এর কম দৃশ্যে pan **অথবা** zoom — দুটো একসঙ্গে নয়। উৎস: https://meowplaybook.com/blog/animate-still-images-youtube ; https://hiroska.com/blog/ken-burns-without-the-slideshow-look
- **ক্যামেরা ইজিং:** ধীর push/pan-এ ধ্রুব বেগ (linear u) বা খুব নরম smoothstep প্রান্তে; হঠাৎ শুরু/থামা নয় — প্রথম/শেষ ১৫% সময়ে বেগ ramp: `u = smoothstep-clamped` ব্যবহার।
- **Focal anchor:** জুম কেন্দ্রে নয়, বিষয়ে: `translate(fx,fy); scale(s); translate(-fx,-fy)` যেখানে (fx,fy) হিরো উপাদানের অবস্থান। না হলে বিষয় কোণার দিকে সরে যায়।
- **Parallax স্তর:** পেছন 0.3×, মাঝ 1×, সামনে 1.2–1.5× ক্যামেরা সরা; সামনের স্তর alpha কম। গভীরতা আসে স্তরের *পার্থক্যে*, একক গতিতে নয়।
- **বিকল্প ছন্দ:** পরপর দুই দৃশ্যে একই ক্যামেরা গতি নয় — push, pull, pan, স্থির ঘূর্ণায়মান। তিনবার একই = টেমপ্লেট-ভাব।
- **Shake (শুধু slam-এ):** 4–8px, 90–140ms, exponential decay `A*e^(-t/0.04)*sin(2π*28*t)` ধাঁচে, seeded (নির্ধারিত)।

বর্তমান CAM টেবিলের সংশোধন প্রস্তাব: clean zoom 0→0.03 (সম্পূর্ণ স্থির মরা লাগে), cine zoom .085 ঠিক আছে কিন্তু exponential-এ, bold whip 150px→110px + blur 0→6 (whip-এ blur ছাড়া কাটা-কাটা লাগে), paper pan 30px ঠিক।

## ৭. সিন ট্রানজিশন

| ধরন | সময় | কখন |
|---|---|---|
| Hard cut | 0 | ডিফল্ট, মোটের ৫০–৭০%; শব্দের সীমানায় কাটলে মসৃণ |
| Fade+blur (বর্তমান) | 300–500ms | শান্ত/সিনেমাটিক স্টাইল |
| Slide-push (parallaxসহ) | 350–550ms | স্থান বদল, তালিকার পরের ধাপ |
| Scale-through | 400–600ms | গভীরে যাওয়া/বড় ধারণা |
| Mask/রঙ-ব্লক wipe | 350–500ms | অধ্যায় বদল, স্টাইল স্বাক্ষর |
| Match/morph (উপাদান বহন) | 450–650ms | ধারণার সংযোগ — সবচেয়ে প্রিমিয়াম |
| Whip | 220–350ms | উচ্চ-শক্তি স্টাইল শুধু |

নিয়ম:
- **দিকের ধারাবাহিকতা:** বের হওয়া দৃশ্য বামে গেলে ঢোকা দৃশ্যও বাম থেকে/বামমুখী; গতি মেলাও (বের হওয়ার শেষ বেগ ≈ ঢোকার শুরুর বেগ)।
- **Overlap:** ট্রানজিশন দুই দৃশ্যের সময় খায় — মোট দৈর্ঘ্য = দৃশ্যসমষ্টি − ট্রানজিশনসমষ্টি; হিসাব আগে থেকে।
- **Scale-through সংখ্যা:** বের হওয়া 1.00→1.15 + alpha→0; ঢোকা 1.15→1.00 + alpha 0→1; একই দিকে সামান্য সরা। উৎস: https://domer.io/blog/video-transitions-premiere-pro-vs-ai-fusion
- **Match element:** আইকন/রঙ/আকৃতি একটা জিনিস দুই দৃশ্যে একই অবস্থান-আকারে রাখো, বাকি বদলাও — চোখ সেটা ধরে পার হয়।
- প্রতি ভিডিওতে **২–৩ ধরনের বেশি ট্রানজিশন নয়**, স্টাইলে বাঁধা। Flash/সাদা ঝলক ≤3 ফ্রেম (100ms)।
- অডিও ছবির 2–4 ফ্রেম আগে এলে কাট মসৃণ লাগে — শব্দ-সিঙ্কে এর উল্টোটা (§৮)। উৎস: https://domer.io/blog/professional-video-transitions-ai-workflow-guide ; https://github.com/marsmike/feinschmiede/blob/HEAD/feinschnitt/skills/remotion/references/motion-design-rules.md

## ৮. শব্দ-সিঙ্ক অ্যানিমেশন

- **ল্যান্ড করাও, শুরু নয়:** উপাদানের ৯০% অগ্রগতি কীওয়ার্ড শুরুর মুহূর্তে (+0–40ms) পৌঁছাক। অর্থাৎ `start = wordStart - t90(preset)`; snappy প্রিসেটে ~140ms আগে, card-এ ~220ms আগে শুরু। বর্তমান কোড শব্দের মুহূর্তে শুরু করে — সবকিছু ~150–250ms দেরিতে লাগে, এটাই সবচেয়ে বড় সিঙ্ক সংশোধন।
- ক্যাপশনের সক্রিয় শব্দ হুবহু শব্দ-সময়ে (বর্তমান ঠিক আছে); দৃশ্যের উপাদান তার আগেই ল্যান্ড করে অপেক্ষা করবে।
- **পড়ার সময়:** লেবেল ≥0.8s, বাক্য ~0.33s/শব্দ ল্যান্ড করার পর; kinetic টাইপে 1–4 শব্দ/বিট, নতুন বিট প্রতি 0.25–0.7s, হিরো শব্দ চাপের (stressed) শব্দে। উৎস: https://www.devsign8.com/kinetic-typography-guide/ ; https://skillzs.dev/skills/phantomtonyt/motion-design-skills/kinetic-typography
- কাউন্টার: গোনা শেষ হবে সংখ্যাটি বলা শেষ হওয়ার মুহূর্তে (`countEnd = wordEnd`), শুরু তার 0.6–1.2s আগে; থামার মুহূর্তে রিং/পালস (বর্তমান ringBurst ঠিক জায়গায় আছে)।
- Payoff-এর আগে 0.3–0.75s stillness; payoff-এর পর hold ≥0.4s — ছন্দের শ্বাস।
- বাক্যের সীমানায় দৃশ্য বদল; বাক্যের মাঝখানে কাট নয়।

## ৯. ক্যানভাসে কার্যকর বাস্তবায়ন

1. **নির্ধারিত `render(t)`** — আগের নোটের নীতি অপরিবর্তিত। সব গতি t-এর বিশুদ্ধ ফাংশন; seeded PRNG (mulberry32 ধাঁচ) কণা/shake-এ।
2. **Bezier solver** (নিজের লেখা, ~20 লাইন): x(t) থেকে t বের করতে Newton 4 ধাপ + bisection fallback; অথবা শুরুতে প্রতিটি টোকেনের **256-বিন্দু LUT** বানিয়ে linear interpolate — ফ্রেমে খরচ শূন্য, এক্সপোর্টে হুবহু একই।
3. **`interp(t, t0, t1, from, to, ease)`** একটাই আদিম ফাংশন, দুই প্রান্তে clamp বাধ্যতামূলক (extend মানেই বিস্ফোরণ)। বহু-কীফ্রেম: খণ্ড অনুযায়ী আলাদা ইজিং।
4. **Motion blur ভান (smear/echo):** আসল blur নয় — বেগ অনুপাতে 2–4টি ghost কপি পেছনে, alpha 0.18/0.10/0.05, সরা `v*0.012s` ধাঁচে; settle-এ ghost মিলিয়ে যায়। ব্লার শীর্ষ = বেগ শীর্ষ, থামলেই ধারালো। `ctx.filter=blur()` পুরো স্ক্রিনে প্রতি ফ্রেমে ব্যয়বহুল — শুধু ট্রানজিশনের 0.3–0.5s, তাও অর্ধেক রেজোলিউশনের অফস্ক্রিনে। উৎস: https://raw.githubusercontent.com/calesthio/OpenMontage/HEAD/.agents/skills/hyperframes-animation/rules/motion-blur-streak.md
5. **Transform ক্রম:** camera (focal anchor) → উপাদান (translate→rotate→scale, anchor বিন্দুতে)। টেক্সট স্কেল baseline থেকে: `translate(x,baselineY); scale(sx,sy); fillText(...,0,0)`।
6. **Sub-pixel:** চলার সময় ভগ্নাংশ অবস্থান ঠিক আছে; settle-এ পূর্ণসংখ্যায় স্ন্যাপ (টেক্সট ধারালো থাকে)।
7. **ক্যাশ:** shadowCard/softCard-এর অফস্ক্রিন ক্যাশ বর্তমানে আছে — একই কৌশল গ্রেডিয়েন্ট ব্লব, গ্লাস কার্ড, ব্যাজে। `shadowBlur` সরাসরি প্রতি ফ্রেমে নয় (badge/apptile-এ এখনো আছে — ক্যাশে নাও)।
8. **Alpha ও সরা আলাদা ইজিং:** alpha linear/দ্রুত (প্রথম 40% সময়ে পূর্ণ), সরা ease-out — একই ইজিং দুটোতে দিলে ভুতুড়ে লাগে।

## ১০. খোলা সোর্স — লাইসেন্স হালনাগাদ (আগের নোটের পরিপূরক)

- **anime.js v4: MIT যাচাই** — লাইব্রেরি নিতেই হলে নিরাপদ; তবে নিজের ইঞ্জিন থাকলে অপ্রয়োজনীয় (আগের সিদ্ধান্ত বহাল)। এর stagger ধারণা (center/grid/from + ইজড বণ্টন) নিজের কোডে লেখা যায়। উৎস: https://github.com/jamditis/tools/blob/HEAD/anime-js-documentation.md
- **Remotion:** source-available, দল বড় হলে পেইড — কোড নয়, শুধু `interpolate`+`spring` মানসিক মডেল (আগের নোট অনুযায়ী)।
- **Motion Canvas (MIT), Theatre.js core (Apache-2.0)/studio (AGPL), mo.js (MIT), Lucide (ISC), Tabler (MIT):** আগের নোটের রায় বহাল — ব্যাকরণ শেখা, কোড বসানো নয়।
- ইজিং/স্প্রিং **গাণিতিক সূত্র** নিজে লিখলে লাইসেন্স প্রশ্ন ওঠে না; কোনো লাইব্রেরির সোর্স থেকে লাইন তোলা যাবে না।

## ১১. অগ্রাধিকার — কোন বদলে সবচেয়ে লাভ

**P0 (আগে এগুলো):**
1. শব্দ-ল্যান্ড সিঙ্ক: `start = wordStart - t90` (§৮) — পুরো ভিডিওর ছন্দ বদলে যাবে।
2. স্প্রিং প্রিসেট বদল (§৩ টেবিল) + `easeBack(s)` প্যারামিটার (কার্ডে s=1.2)।
3. Exponential ক্যামেরা জুম + focal anchor + pan smoothstep প্রান্ত (§৬)।
4. Exit enter-এর ৫০–৭০% সময়ে, ease-in (§১/§৭)।

**P1:** stagger সূত্র ও মোট-সীমা (§৪); anticipation শুধু হিরোতে; arcs বাঁক; alpha/সরা আলাদা ইজিং; badge ছায়া ক্যাশ।
**P2:** echo smear দ্রুত প্রবেশে; match-element ট্রানজিশন; squash আয়তন-রক্ষা আইকনে; payoff-পূর্ব stillness।

QA মাপকাঠি: প্রতি দৃশ্যে (ক) overshoot বাজেটের মধ্যে কিনা ফ্রেম ধরে মাপো, (খ) ল্যান্ড-মুহূর্ত শব্দের ±40ms-এ কিনা, (গ) settle-এর পর ১px জিটার নেই, (ঘ) এক মুহূর্তে একটাই প্রধান গতি, (ঙ) hold ≥ পড়ার সময়।
