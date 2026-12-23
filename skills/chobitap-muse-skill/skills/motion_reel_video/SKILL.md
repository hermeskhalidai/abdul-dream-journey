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

## Subtitle drift — hard rule (Abdul, 2026-12-18 evening)

Abdul watched the published Facebook podcast videos: subtitles matched
speech for a while, then drifted apart — subtitle running separately,
speech separately, video meaningless and ugly. Fix applies from new
videos onward; old videos are not redone. This must never happen again.

**Cause found:** caption timing was estimated — sentence boundaries
placed proportionally to word count and snapped to the nearest silence
end (falling back to the raw estimate when >2.5 s off), word times
weighted by word length. Small errors accumulate over a 6–8 minute
episode, so captions start in sync and end far from the speech.

**Hard rules:**
- **Subtitle timing MUST come from the real audio.** Use forced
  alignment / word timestamps from transcribing the actual episode
  audio, or per-sentence timing measured directly from the audio
  (e.g. aligning script sentences to detected speech segments in
  order, one-to-one). **Never** equal-division or word-count-proportional
  estimates, never length-weighted word times as the timing source.
- Captions show the exact spoken words at that moment; a caption page
  appears when its first word is spoken and leaves when its last word
  ends, per the measured timestamps.
- **Verify sync before upload at start, middle and end** (~10%, 50%,
  90% of duration): extract the frame and the audio segment/transcript
  at each point and confirm the on-screen caption matches the words
  actually spoken there. Also spot-check any long sentence.
- **Drift gate:** if caption-vs-speech drift exceeds ~0.5 s anywhere,
  fix the alignment and re-render. Do not upload a drifting video,
  even if the schedule slips — report the delay instead.

## Daily quality upgrade loop (Abdul, 2026-12-20 evening)

Abdul watched again: audio good, video very bad — subtitles still do
not match speech, not attractive/clickable, nobody will be interested.
Standing order: research every day, learn, upgrade quality day by day,
each day's video better than the previous, never regress.

**Root cause found in ep7 (published 2026-12-20), honestly:** the
2026-12-18 rule was only half applied. Sentence/clause boundaries were
aligned to real pauses, but words INSIDE each clause were still spread
proportionally by word length (`d = clause_duration * weight/total`),
and clause ends fell back to proportional estimates when pause
assignment failed. Long clauses (10–20 s turns) therefore drift seconds
inside the sentence even when boundaries are right. Verification at
only 10/50/90% against a loose transcript window (±1 s) passed videos
Abdul could see were wrong. Residual sd 0.58 s already exceeded the
0.5 s gate and was uploaded anyway.

**Hard gate v2 (supersedes the verification part above):**
- Word timestamps MUST come from forced alignment of the known script
  text to the actual audio (CTC forced aligner / wav2vec2 / MMS /
  WhisperX-style alignment; Bengali-capable model). Proportional
  spreading of words inside a clause/sentence is BANNED, as is any
  proportional fallback. If alignment fails for a segment, re-align
  that segment in smaller chunks; never estimate.
- Verify at 10/50/90% PLUS at least 5 random timestamps and the
  longest 3 sentences: caption on frame must equal words spoken in
  that exact second (clip transcript, no ±1 s slack). Drift >0.5 s
  anywhere, or alignment residual sd >0.3 s, = rebuild, no upload.
- Log the verification numbers in published.md for that episode.

**Attractive packaging (research-backed, apply daily):**
- Hook first 3 s: open on the strongest claim/curiosity line as big
  on-screen hook text (honest clickbait — promise only what episode
  delivers), no slow greeting-only opening frame; title = problem/
  curiosity, not just episode number.
- Word-by-word kinetic captions: 2–3 words/page, active word gold,
  exact spoken timing (above), safe zone middle, readable muted.
  (Scale pop REMOVED 2026-12-21, see uniform caption rule below.)
- Visual change every 3–6 s: scene/zoom/punch-in/headline change
  matched to beat; progress bar; thumbnail = face + 3–5 word hook,
  high contrast, checked at small size.
- Retention: trim dead air in teaser, end card CTA, numbers count
  when spoken, SFX before hits.

**Daily loop:** every podcast-video run MUST (1) read
`~/workspace/podcast-video/quality-log.md`, (2) research/learn one
concrete improvement (web, reference reels, prior log), (3) apply
exactly that upgrade on top of all previous ones — never drop a
previous upgrade, (4) append log entry: date, episode, what changed,
why/source, verification result. If research finds nothing safe,
improve one measurable thing (caption accuracy, hook, thumbnail
contrast, scene variety) and log it.

## Uniform captions + speech-matched visualization (Abdul, 2026-12-21 evening)

Abdul's verdict on teaser sample v1: subtitle TIMING now matches
speech, but caption text ugly — "একটা ছোট একটা বড়" (one small, one
big). Cause: caption pages were scaled to fit width and entrance-
scaled, so font size changed page to page. And visualization:
same type of images every day, visuals do not match spoken words.

**Hard rules:**
- **One caption size for everything.** Every word, every page, same
  font, same size, same weight. Active word = colour change (gold)
  + underline ONLY. NO scale pop, NO fit-to-width shrinking, NO
  entrance scaling of captions. Choose words/page (usually 2) so
  the longest page fits the fixed pill at that one size; fixed pill
  size and fixed position for the whole video.
- **Visualization must match the spoken beat, varied types.** Break
  speech into beats from the script; each beat gets a visual OF
  THAT TOPIC and a DIFFERENT visual type from neighbouring beats —
  calendar for dates, countdown number for day counts, phone/
  browser mockup for app/website, video-player frame for a
  published video, chart/bars for money/growth, checklist for
  dream list, book+magnifier for learning/verification, host cards
  for hosts, etc. Drawn vector/diagram/icon visuals count and are
  often clearer than photos. NEVER the same stock-like scene type
  repeated beat after beat or day after day; a generic pretty
  background under unrelated speech is a failed video. Beat label
  on screen must name the spoken topic; numbers count exactly when
  spoken (Bengali digits).
- Verify per beat: extract a frame in every beat, confirm visual
  topic = words spoken then, caption gold word = spoken word, and
  caption size identical across frames (same pill, same baseline).

Proven in teaser sample v2 (ep9, 2026-12-21, not published):
`~/workspace/podcast-video/teaser-sample-khg/work/render_v2.py`,
12 beats / 12 visual types in 55 s, captions fixed 54pt 2-word
pages in fixed 640×112 pill.

## APPROVED broadcast style — permanent default (Abdul, 2026-12-21)

Abdul approved teaser sample v2 Mon 2026-12-21 evening:
"ঠিক আছে এটা মনে রাখো এখন থেকে ব্রডকাস্ট এর সকল ভিডিও এই
ভাবে বানাবে" — ALL broadcast/podcast videos this way from now.
This খ+গ mixed style is the permanent default, no need to ask
again each episode:

- Kinetic uniform captions (one size/weight, active word gold +
  underline only, forced-alignment timing, exact spoken words).
- Beat-matched varied visualization (visual of the spoken topic,
  different type from neighbouring beats, never same-type images
  day after day; numbers count in Bengali digits when spoken).
- Hook in first 3 s (strongest honest curiosity line, big text),
  curiosity title, thumbnail face + 3–5 word hook.
- SFX on hits/transitions/numbers, waveform + progress bar,
  end card with profile picture of one of Abdul's three accounts.
- **Full episode:** light but living motion throughout (kinetic
  captions, beat visuals, gentle scene/zoom changes every 3–6 s)
  so 6–8 minutes stays watchable without eye fatigue.
- **Hook + ~60 s teaser:** strongest treatment — Remocn-style
  professional components/transitions, punch-ins, SFX — because
  click and retention are decided there.
- Daily quality loop still applies on top: one logged upgrade
  per day, never regress from this approved base.

## Toolchain — 8 free tools (Abdul, 2026-12-21)

Learned from Md Jubair Rahman's reel
(facebook.com/reel/1692243575776746, "Muse দিয়ে মোশন গ্রাফিক্স
ভিডিও"): 8 free tools that make Muse a video editor. All
installed and verified on Muse's computer 2026-12-21; paths and
versions in `~/workspace/video-tools/README.md`. All free/local,
no API keys, no paid plans (HyperFrames Pro etc. NOT used).

1. **FFmpeg** (system) — cut/join/resize/format, loudnorm,
   frame extraction, final encode. Every video.
2. **HyperFrames** (0.10.58, Apache-2.0 by HeyGen, npm
   `hyperframes` in ~/workspace/video-tools) — HTML/CSS/seekable
   animation → MP4 in headless Chrome. Alternative renderer when
   a scene is easier as a web page (kinetic type, cards, charts);
   own compositions only, never preview strangers' compositions
   (past CVEs). Remotion/Python-PIL remain proven defaults.
3. **Remotion** (4.0.484, OpenMontage remotion-composer) —
   frame-by-frame motion graphics in React when a composition
   needs real component animation.
4. **Remotion Skills** — the mastery reference in this skill
   (`references/remotion-motion-graphics-mastery.md`); read before
   building, rules so fewer mistakes. Same discipline applies to
   HyperFrames/GSAP scenes.
5. **GSAP** (3.15.1, ~/workspace/video-tools) — smooth easing/
   stagger animation of text, images, icons inside HyperFrames
   HTML scenes; never linear motion (mastery rule).
6. **Piper** (1.9.2, `.venv/bin/piper`, Bengali voice
   bn_BD-google-medium in ~/workspace/video-tools/piper-voices) —
   free offline TTS for scratch/backup voiceover ONLY. Podcast
   voices stay মিউজ/নীলা; never replace them with Piper.
7. **Faster-Whisper** (1.2.1, ~/workspace/video-tools/.venv) —
   voice→subtitle word timestamps. Role in pipeline: independent
   segment/silence checking. HONEST TEST 2026-12-21: `small`
   model on ep8 Bengali audio produced garbage mixed-script text,
   low word probabilities (0.3–0.6), coarse word times, and took
   ~200 s for 20 s audio on this CPU; with VAD it returned zero
   words. So faster-whisper small is NOT usable for Bengali word
   timing or the hard gate v2 verification. Primary word timing
   AND verification stay MMS forced alignment of the known script
   (proven ep8) plus frame/transcript spot-checks as in gate v2.
   Only revisit faster-whisper with a larger model if CPU time
   allows, and re-test Bengali before trusting it. Bug: pass numpy
   float32 16kHz mono array to transcribe(), not a file path
   (PyAV 19 incompat).
8. **Auto-Editor** (31.13.0, `.venv/bin/auto-editor`) — cut
   silent/boring dead air. Use on teaser audio and any raw
   recording; full podcast episode audio stays uncut unless
   Abdul asks (published.md rule). Test 2026-12-21: 45.0s ep8
   slice → 44.53s (podcast already tight).

**Podcast video pipeline order:** episode audio → (teaser only:
auto-editor dead-air trim) → MMS forced-alignment word times →
gate v2 verification → scenes (Remotion/HyperFrames
+GSAP/PIL per mastery rules) → FFmpeg encode/loudnorm/frames →
hard gate v2 check → publish.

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

## AI content label — permanent (Abdul, 2026-12-22)
Every AI-made upload (broadcast/podcast video, teaser, reel, poster) to
Facebook profile/Page, Instagram or elsewhere MUST have Meta's
"Add AI label" / AI content disclosure selected at posting time.
Podcast voices are realistic AI audio, so label is required even though
visuals are motion graphics. Connectors (facebook-cli, instagram-cli)
have no AI-label flag (checked 2026-12-22) — if posting via connector,
state plainly label could not be set that way and arrange labelling via
app/browser route or Abdul's tap; never silently post unlabelled and
claim done. Record label status in published.md per upload.
