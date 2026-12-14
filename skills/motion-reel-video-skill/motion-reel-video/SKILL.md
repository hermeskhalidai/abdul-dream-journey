---
name: motion_reel_video
description: "Abdul's permanent default way to make videos: code-rendered motion-graphics reels, podcast teasers and podcast videos with no manual frame editing. Use EVERY time Abdul asks to make a video, reel, teaser, short, promo or podcast video, unless he explicitly asks for a different form (e.g. the printed flipbook spec, which keeps its own rules). Method learned 2026-12-15 from Sohanur Rahman's reel (facebook.com/reel/998124339571772): before the script, fix (1) the skill/instruction notebook, (2) a reference style brief, (3) the local render place; then script + voice, render locally for free, extract frames, look, fix, re-render."
---

# Motion Reel Video — Abdul's default video method

Installed permanently at Abdul's instruction on 2026-12-15:
"স্কিলটা স্থায়ীভাবে বসায়ে রাখো, যখনই ভিডিও বানাইতে বলবে এভাবে বানাবে।"
Teasers and podcast reels are made this way too.

## The 3 rules (before any script)

1. **Skill first** — this file is the instruction notebook. Read it before
   writing any video code. Motion-design rules below are non-negotiable.
2. **Reference style** — when Abdul gives a reference video/link, analyse it
   frame by frame into a style brief before building: how text enters,
   transitions, colour pairing, motion speed, layout. Learn the style only;
   never copy another creator's logo, watermark or assets. When no reference
   is given, use the house style below.
3. **Render place** — render locally on Muse's computer, free path only
   (Node 24, FFmpeg, Remotion already installed via OpenMontage, Python/PIL
   frame rendering also proven). No paid provider, no $20 plan needed:
   Muse already sits in the folder, installs, fixes and renders itself.

## Mastered skill: remotion-motion-graphics (2026-12-15)

Abdul ordered the upstream skill mastered (Tech With Rahat reel
facebook.com/reel/1157198553562467; source haidrrrry/claude-remotion-skill,
MIT). Full working notes: `references/remotion-motion-graphics-mastery.md`
— read it before building. The 10 rules in short: never linear motion
(spring entrances, clamped); entrances animate opacity+rise+scale;
stagger everything (words 3f, cards 4–5f, blocks 6f); exits faster than
entrances; five layers every scene (mesh → assets → type → grade →
grain+vignette); Ken Burns on every still; idle elements breathe;
timing from fps; one theme object; render→extract→LOOK→fix→re-render.
Design: one hero colour per frame (Abdul: gold), hook movement in first
15 frames, hit→hold→build beats, payoff before calm CTA, safe zone
middle 75%, SFX 2–3 frames before hits, −14 LUFS delivery, pre-delivery
checklist in the reference file — run it every time.

## House style (proven 2026-12-15)

- Vertical 720×1280 (1080×1920 when quality matters), 24–30 fps.
- Big bold Bengali typography (Noto Sans Bengali Black/Bold, raqm shaping),
  2–3 lines per scene, ONE hero colour (gold) on at most one element
  per frame.
- Scene images (generated or Abdul's own) with slow Ken Burns zoom/pan and a
  dark overlay so text stays readable; or a moving colour-mesh background
  with vignette. Five layers: background → assets → type → grade → vignette.
- Entrances: spring/ease-out-back, never linear; animate opacity +
  translateY + scale together; stagger lines by ~0.15–0.2 s; nothing enters
  simultaneously. Exits faster than entrances (~0.33 s fade).
- Progress bar at the bottom. Podcast teasers: real episode audio excerpt
  with fade in/out, animated waveform bars, end card with the profile
  picture of one of Abdul's three accounts only (@MdAKAbdulKayum Facebook
  profile, @dmabdulkayum Facebook Page, @dmabdulkayum Instagram) — never
  another page's picture/logo (Abdul corrected this 2026-12-15).
- Teaser length ~30 s for Instagram/Reels unless Abdul says otherwise;
  full podcast video carries the whole episode audio.

## Sync rule — speech, background and text must match (Abdul, 2026-12-15)

Abdul's correction after the first teasers: the video was fine, but the
spoken words, the background and the on-screen text did not match each
other. From now on, without being told each time:

- **Timing comes from the audio, never from a fixed scene grid.** Split
  the episode script into sentences/beats and get their real timestamps
  (silence detection on the audio, or word timestamps when available).
  A scene starts when its sentence starts.
- **Background matches what is being said.** Each beat gets a scene
  image of that beat's topic (dream list → list/gift box, flipbook →
  flipbook, money goal → sunrise/city, night reminder → night/phone).
  No generic pretty background under unrelated speech.
- **Text matches what is being said.** Headline = the beat's key words;
  burned-in captions show the actual spoken words, 2–4 words per page,
  active word in gold, around 65% height. Numbers count up exactly when
  the number is spoken.
- **Quality is Muse's job, unprompted.** Abdul will not say "make it
  beautiful" each time; the skills are installed, so apply the full
  mastery checklist every render and fix mismatches before publishing.
- **No demos unless asked.** Abdul said no more demo/showcase videos;
  just make the real video properly and publish on schedule.

## Workflow

1. Confirm topic/episode, duration, platform in one short list if unclear;
   otherwise proceed with judgment (Abdul prefers not to be interrupted).
2. Script/hook lines in Bengali first; scene plan with timings.
3. Build with a render script kept beside the output
   (proven example: `~/workspace/reel-skill-test/make_sample.py` and
   `make_teaser.py`).
4. Render, then **verify**: ffprobe duration/size/resolution/audio; extract
   frames at scene middles, make a contact sheet, LOOK at it; fix unreadable
   text, wrong picture, blank scenes; re-render. Never claim verified from
   stills alone for motion quality — check the rendered file itself.
5. Deliver the video file in chat with duration/resolution, a Bengali
   caption ready to post, and a thumbnail when publishing. Publishing needs
   Abdul's approval each time; he wants approval alerts on WhatsApp.
6. Three honest stages, as the reel teaches: plain draft → Abdul's own
   picture/logo/sound → reference-style polish. Do not promise a perfect
   video from one prompt.

## Limits to state plainly

- This makes motion-graphics video (moving text, images, voice, captions).
  Realistic AI character video generation is region-blocked for this
  account; this method does not change that.
- Free path only: never run a paid API/provider that could charge Abdul
  without stopping and warning him first.
- The printed flipbook work keeps its own separate spec; do not mix rules.
