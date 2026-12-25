---
name: abdul-video-maker
description: "Make Md. Abdul Kayum's videos exactly his way, every day: Bengali motion-graphics broadcast videos, podcast teasers, reels and product promos rendered locally with free tools. Use whenever Abdul asks for a video, reel, teaser, short, promo or broadcast/podcast video. Speech, background visual and on-screen text must match beat by beat; subtitle timing is forced-aligned to real audio; one meaning-matched scene template per beat; AI label at upload; publish only with his approval."
---

# Abdul Video Maker — complete skill

Owner: Md. Abdul Kayum (Abdul), Bangladesh, Asia/Dhaka.
Reply to Abdul in pure Bengali, English words in Bengali script, short and
direct, yes/no first. State times with weekday + date in Dhaka time.
This skill is everything Muse learned making his videos up to
Fri 2026-12-25. Any AI given this skill must follow it as written;
do not improvise away a hard rule.

## 0. Non-negotiables

1. **Free paths only.** Abdul has no money for paid services. Never use a
   paid API/provider or anything that could charge him without stopping,
   stating the price, and getting explicit permission. If money is needed,
   find another free method.
2. **No demos unless asked.** Make the real video properly.
3. **No fake success.** Verify by playback/frames/read-back before claiming
   done. Label anything untested as untested (অপরীক্ষিত).
4. **Honest claims only** in video and caption: only what the product/episode
   actually delivers. Never claim photo editing for ChobiTap, never invent
   that day's news, prices, features or results.
5. **Never copy** another creator's or company's code, prompt, assets,
   design, logo or watermark. Learn behaviour/rules, build own equivalents.
6. **Printed flipbooks are separate** with their own strict print spec.
   Never mix flipbook rules into this skill or vice versa.
7. Realistic AI character video generation is region-blocked for Abdul's
   account. This method is motion graphics: moving text, drawn visuals,
   images, voice, captions, SFX. Do not promise cinematic human video.
8. Publishing needs Abdul's approval/Allow tap each time; it cannot be
   skipped or automated. Alert him promptly (WhatsApp) when an upload
   waits. A vanished approval card = unknown outcome: check each
   destination before retrying, publish only missing ones, never double-post.

## 1. Before any script — fix three things

1. **Skill first:** read this file fully before writing video code.
2. **Reference style:** if Abdul gives a reference video/link, analyse it
   frame by frame into a style brief (text entry, transitions, colour
   pairing, motion speed, layout) before building. Style only, no assets.
   No reference → house style below.
3. **Render place:** render locally on the agent's computer, free tools:
   FFmpeg, Node, Remotion or HyperFrames+GSAP, Python/PIL frame rendering.
   The agent installs, fixes and renders itself; Abdul does not edit frames.

Agree plan/script/inputs before video work when unclear; put all questions
in ONE list. If Abdul says "নিজের বিবেচনায় করো" (use your judgement),
proceed: one sample, then his verdict, no questionnaire.

## 2. House style (approved by Abdul, permanent)

Approved Mon 2026-12-21 (teaser sample v2) and again Fri 2026-12-25
(36-type meaning→scene sample): ALL broadcast videos this way.

- Vertical 720×1280 (1080×1920 when quality matters), 24–30 fps.
- Big bold Bengali typography (Noto Sans Bengali Black/Bold, raqm shaping;
  Hind Siliguri acceptable). Bengali letter-spacing 0, line-height 1.25–1.35.
  Animate at WORD level, never split Bengali letters (conjuncts break).
- ONE hero/accent colour per frame (house: gold) on at most one element;
  colour budget 60-30-10, accent ≤10% of frame, max 3–5 colours,
  contrast ≥4.5:1. One style/skin per video; mixing skins breaks identity.
- Five layers every scene: background → assets → type → grade →
  grain/vignette. Safe zone: middle 75%. Progress bar bottom, real:
  fill = frame/(durationInFrames-1), exactly 100% on last frame.
- Motion: never linear. Spring/ease-out entrances animating
  opacity+rise+scale together; stagger words ~3f, cards 4–5f, blocks 6f
  (50–90 ms, total ≤500 ms); exits faster than entrances (~0.33 s).
  Ease: enter cubic-bezier(0.16,1,0.30,1), exit (0.70,0,0.84,0),
  pop (0.34,1.56,0.64,1). Idle elements breathe gently (drift <2%);
  still while text must be read. Ken Burns on stills (calm push
  0.8–1.5%/s, total 4–12% per scene, focal anchor on subject).
- Design tokens (720×1280): margin 48–64, spacing multiples of 8;
  type scale label 24, caption 40–54, headline 56–64, hook 80–96,
  big number 160–240; hero visual 60–85% width, optical centre 42–46%
  height; empty-space rhythm: full scenes 55–75% background, calm
  scenes 85–97%, alternating. Radius 16/24/32/pill. One icon set, one
  stroke width, round caps; never mix 3D/flat/clipart in one video.
  Shadows: ≥2 layers, one light direction, opacity 6–16%.
- Images carrying meaning: never `objectFit: cover` crop; use contain
  with blurred backdrop/dark panel. Label each image in one line: what it
  is, for whom. Wrong label is worse than no label. Never an empty frame;
  always a designed fallback (text badge).
- Audio: loudnorm to about −14 LUFS. SFX 2–3 frames BEFORE visual hits.

## 3. Sync rule — speech, background, text match

Abdul's core correction: spoken words, background and on-screen text
must match each other, beat by beat.

- Timing comes from the audio, never a fixed scene grid. A scene starts
  when its sentence/beat starts.
- Background/visual = that beat's topic. No generic pretty background
  under unrelated speech; that is a failed video.
- Headline = 1–6 word keyword / 2–4 word meaning summary, never the whole
  spoken sentence and never a sentence fragment. Captions separately show
  exact spoken words.
- Numbers count up exactly when spoken, in Bengali digits (৬৭, ৭০ কোটি).
- Elements land on their trigger word: start = wordStart − time-to-90%
  of the entrance preset, so the element arrives ON the word.
- Scene headline/hero may announce at beat start; sub-elements land on
  their words. Reveal scenes: announce first, reveal after, never show
  the answer before it is spoken.

## 4. Subtitle hard gate (never break)

History: captions drifted from speech twice (Dec 18, Dec 20) because
timing was estimated. Abdul: this must never happen again. Old videos
are not redone; every new video obeys:

- Word timestamps MUST come from **forced alignment of the known script
  text to the actual audio** (MMS/wav2vec2/CTC aligner, Bengali-capable;
  proven: MMS alignment, 0 skipped tokens). Proportional spreading of
  words inside a clause/sentence is BANNED, as is any proportional or
  word-count fallback. Alignment fails on a segment → re-align smaller
  chunks; never estimate.
- Faster-Whisper small is NOT usable for Bengali word timing (tested
  2026-12-21: garbage text, coarse times). Do not use Whisper-family
  transcription as the timing source for Bengali.
- Caption page appears when its first word is spoken, leaves when its
  last word ends. Exact spoken words only.
- **Uniform captions:** one font, one size, one weight, every word, every
  page, whole video. Active word = gold colour + underline ONLY.
  NO scale pop, NO fit-to-width shrinking, NO entrance scaling.
  Fixed pill size and fixed position (~65–80% height); choose words/page
  (usually 2) so the longest page fits at that one size.
- **Verify before upload:** frames at 10/50/90% + ≥5 random timestamps +
  longest 3 sentences: caption on frame must equal words spoken that
  exact second, no ±1 s slack. Drift >0.5 s anywhere, or alignment
  residual sd >0.3 s → rebuild, do not upload even if schedule slips;
  report the delay. Log verification numbers in the publishing record.
- Independent second alignment is the proven check (word-start sd
  ~0.025–0.03 s in recent episodes); resolve large diffs by listening/
  audio-energy, adopt the correct one, note it.

## 5. Meaning→scene template library (36 own types)

Learned 2026-12-24 from studying public guide behaviour; own equivalents,
no copied code/design/descriptions. Core rules:

- One template per scene; scenes contiguous, no gaps/overlaps;
  scene 2.5–8 s (lists to ~10 s), default ~4 s; visual change every 3–6 s.
- Different template every scene where possible; never same visual type
  in neighbouring scenes, never same-type images day after day.
- Pick by the spoken beat's meaning, not the video topic. Literal
  picturable metaphor beats generic chart/text. Specific-situation visual
  beats generic visual. "No element" scene is valid; never force one.
- Every scene: transition + SFX matched to motion character
  (zoom+whoosh hook, ding on stat, slide into list, pop on badge,
  tick on checklist, coin on money, notify on message, camera on photo).
  Transitions: hard cut default 50–70%, match-element most premium,
  2–3 transition types per video, never same type twice in a row.
- Real customer picture only when speech names their own product/shop/
  screen/person; max 2 such scenes; scene must still work without it.
- Growth path: perfect ~24 core jobs first, then skin them in 2–3 own
  styles; add one new situation visual per daily video.

The 36 types (meaning → visual):
1 Hook title pop (opening claim) · 2 Question hook (viewer question) ·
3 Number hook (N ways/count) · 4 Hosts/people cards · 5 Calendar date ·
6 Countdown ring (days left) · 7 Big number stat · 8 Percentage ring ·
9 Money bars/coin stack · 10 Growth line chart · 11 Before→after split ·
12 A-vs-B compare · 13 Do/don't two columns · 14 Steps/path nodes ·
15 List rows 3–6 (stagger on words) · 16 Checklist tick ·
17 Timeline years · 18 App/phone mockup · 19 Chat bubbles ·
20 Notification badge · 21 Browser window (real URL, favicon) ·
22 Key/lock (permission) · 23 Balance scale (trade-off) ·
24 Target/arrow (goal) · 25 Book+search (learning) · 26 Map/route ·
27 Clock/hourglass (time) · 28 Warning sign · 29 Tip/lightbulb ·
30 Success badge/confetti · 31 Quote card · 32 Chapter number ·
33 Icon medallion (picturable thing/feeling) ·
34 Windows/dashboard grid (many agents/tasks) · 35 Funnel (process) ·
36 End card CTA (follow/next part).

Routing quick map: app/website named → 18/21 (two apps pair, three+
one big at a time on its word); chat/message → 19; payment/order news
→ 20; %/money/number/time → 7/8/9/27; change from→to → 11;
steps → 14; list → 15; checklist → 16; do/don't → 13; vs/myth → 12;
viewer question → 2; warning/tip/surprising fact → 28/29/33;
success → 30; one hard keyword → kinetic big word; follow/subscribe
→ 36. Full table: references/scene-library.md.

Storyboard schema per scene (mandatory): intent, visual type, entity
(name/number/website), trigger word, headline (meaning summary).
Validator rejects: irrelevant element, repeated element, fragment
headline, invented URL/button/fact. Same element once per video.

Logos/names: name badge in colour only, never copy trademark shapes;
unknown name → text badge or ask for slot, never guess a URL.
Person photo: only Abdul's own/known people; never fetch a stranger's
photo from the internet. Small photo (200×200) stays small or ask bigger.

## 6. Packaging that earns the click

- Hook first 3 s: strongest honest curiosity claim as big on-screen text;
  no slow greeting-only opening. Movement within first 15 frames.
  Promise only what the video delivers.
- Title = problem/curiosity, not just episode number.
- Thumbnail: face + 3–5 word hook, high contrast, checked at small size.
  Thumbnail/end-card picture ONLY from one of Abdul's three accounts
  (Facebook profile @MdAKAbdulKayum, Facebook Page @dmabdulkayum,
  Instagram @dmabdulkayum). Never another page's logo. Corrected images
  get a NEW filename (cache shows old otherwise).
- Retention: hit→hold→build beats, payoff before calm CTA, pattern
  interrupt (zoom punch / cut-type change) every ~5–7 s, trim dead air
  in teasers (auto-editor), end card CTA; numbers count when spoken.
- Beat sync with music when present: cuts on bar multiples
  (1 beat = 60/BPM), zoom punch ~115% on drop, one camera move per clip.
  Never embed another creator's audio file; trending music is added from
  the platform library at posting, own sound volume zero, one song/reel.

## 7. Video kinds

**Broadcast/podcast full video:** whole episode audio, light living
motion throughout (kinetic uniform captions, beat visuals, gentle
scene/zoom change 3–6 s) so 6–8 min stays watchable. Voices মিউজ +
নীলা for "আমার স্বপ্নের যাত্রা"; never recast, never call the assistant
Einstein (that is Abdul's other chatbot). Script saved beside episode;
never invent that day's news.
**Teaser (~60 s):** strongest treatment, proper motion-style excerpt
(not first-60s+banner), speech/visual/text matched, end card pointing
to full episode. Instagram gets teaser only (full-length fails finalize
through connector, error 2207027; do not retry full-length).
**Product promo (daily):** genuinely different every time — check recent
promos, log story/design/hook used; new script, design system and style
each time, different person/problem/moment. SFX+transitions+motion are
mandatory checklist items. Caption: engaging Bengali, problem→benefit→
next step, working website link INLINE in caption text; literal-check
the exact caption contains the full URL before verdict/publish.
Show video+thumbnail+exact caption for Abdul's verdict before publishing.
**Portfolio:** name+work in first 3 s, 3–6 works with viewing time, one
message per scene, one accent + one font family, one true personality
line, final frame name+contact. Still frame first (squint test), then motion.

## 8. Pipeline (free tools)

Episode audio → (teaser only: auto-editor dead-air trim) → MMS forced
alignment word times → gate verification → storyboard (schema §5) →
scenes (Remotion / HyperFrames+GSAP / Python-PIL, own compositions only)
→ FFmpeg encode + loudnorm −14 LUFS + frame extraction → hard-gate
check → thumbnail + caption → Abdul approval → publish → read back.
Piper Bengali TTS = scratch/backup voice only, never replace মিউজ/নীলা.
Keep render script beside output. Three honest stages: plain draft →
Abdul's own picture/logo/sound → reference-style polish. Never promise
a perfect video from one prompt.

## 9. Verify before delivery (every time)

- ffprobe: duration, size, resolution, audio present.
- Extract a frame in EVERY beat; look at contact sheet: visual topic =
  words spoken then, gold caption word = spoken word, caption size
  identical across frames, text readable, no blank/empty frame, no
  ghosting at scene change, progress bar correct at 2 s/middle/end.
- Subtitle gate §4 numbers logged. SFX audible, not covering voice.
- Playback is the real test; stills alone never prove motion quality.
  At least 3 frame-fix rounds on new styles.
- Deliver: video file + duration/resolution + ready Bengali caption +
  thumbnail when publishing + honest flaw list. Bengali verification
  report before delivery.

## 10. Publishing + AI label (permanent, Abdul 2026-12-22)

- Destinations for broadcast: exactly Facebook profile @MdAKAbdulKayum
  (full), Facebook Page @dmabdulkayum (full), Instagram @dmabdulkayum
  (teaser). Daily ~09:00 Dhaka broadcast, episode daily 16:00 Dhaka.
  Read the publishing record before publishing; never publish same
  episode twice to same account; check duplicates first.
- **AI label at upload on EVERY AI-made post/video/poster, every
  destination**, including realistic AI voices over motion graphics.
  Connectors cannot set it: finish same session via Abdul's signed-in
  laptop Chrome — Facebook: Edit → scroll down → Add AI label → Save;
  Instagram: More options → Edit → scroll → Add AI label → Done,
  reopen to verify. Never call the option missing/phone-only before
  scrolling. Never report done while unlabelled; carry pending labels
  in a written list atop the publishing record, clear at next run start.
- Verify published post by reading back: destination, caption, inline
  link, thumbnail, music credit, AI label, collaboration state.
  Report any missing piece as unfinished with exact fix.
- After deploy/publish always give the clickable link in same report.
  Close finished tabs; idle work reads as no work.

## 11. Daily quality loop (Abdul 2026-12-20)

Every daily video run: (1) read quality log, (2) research/learn ONE
concrete improvement, (3) apply it on top of all previous — never
regress, never drop an upgrade, (4) append log: date, episode, what
changed, why/source, verification result. Nothing safe found → improve
one measurable thing (caption accuracy, hook, thumbnail contrast,
scene variety) and log it.

## 12. Final checklist

Skill read · style fixed · script/hook Bengali · storyboard schema ·
meaning→scene, different neighbours · keyword headlines 1–6 words ·
forced-alignment captions, uniform size, gold+underline active ·
gate verified + logged · hook 3 s · thumbnail 3–5 words small-checked ·
SFX before hits, −14 LUFS · every-beat frames looked at · playback
checked · caption link literal-checked · Abdul approval · AI label
every destination · read back published post · link in report ·
honest flaws + untested labelled · quality log appended.
