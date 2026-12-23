# Remotion Motion Graphics — mastered notes

Source skill: `remotion-motion-graphics` by haidrrrry
(github.com/haidrrrry/claude-remotion-skill), MIT licence.
Brought to Abdul's attention by two reels: Sohanur Rahman
(facebook.com/reel/998124339571772) and Tech With Rahat
(facebook.com/reel/1157198553562467, 2026-12-04). Abdul ordered it
mastered on 2026-12-15 so videos come out better than before.
These are Muse's working notes in its own words; the upstream repo
remains the canonical text.

## The 10 non-negotiable rules

1. Never linear motion. Every interpolation gets an easing curve;
   entrances prefer a spring. Clamp both ends always.
2. Entrances animate 2–3 properties together (opacity + rise + scale).
   A lone fade is forbidden.
3. Stagger everything: words 3 frames apart, cards 4–5, big blocks 6.
   Nothing enters simultaneously.
4. Exits exist and are faster than entrances (~10 frames vs ~20).
5. Five layers in every scene: background mesh → assets → graphics/type
   → colour grade → grain + vignette. Never a flat solid background.
6. Every still image gets Ken Burns (slow scale 1→1.08 plus pan),
   alternating zoom-in/zoom-out between consecutive shots.
7. Idle elements breathe: anything on screen over 2 s gets a sine
   micro-motion (scale ±1.5%, float ±3 px).
8. All timing derives from fps. No magic frame numbers.
9. One theme object per project (colours, easings, springs, fonts).
   Never inline a colour or easing in a component.
10. Render → extract frames → LOOK → fix → re-render. Never deliver
    an unverified render.

## Design rules that matter most

- Colour 60/30/10: base / secondary / ONE hero colour. The hero colour
  touches at most one element per frame; glow only on that element.
  Abdul's house palette: warm premium — deep base, gold hero
  (#FFD166 family), cream text.
- Typography: display weight 600–800 for heroes, one highlighted word
  per headline, pixel gaps (never em) between big text blocks,
  animated counters for numbers.
- 30 s reel architecture: 0–1.5 s hook (movement in first 15 frames),
  1.5–3 s context, 3–22 s body beats (hit → hold 15–20 still frames →
  build), 22–27 s payoff (biggest animation), 27–30 s calm CTA.
  New visual element at least every 90 frames; holds are a design tool —
  constant motion reads amateur, contrast reads expensive.
- 9:16 safe zone: critical text in the middle ~75% vertically.
- Sound is half the perceived quality: whoosh/click starting 2–3 frames
  BEFORE the visual lands, riser into cuts, bass hit on cuts, music bed
  low under voice, delivery loudness −14 LUFS, true peak ≤ −1 dBTP
  (two-pass ffmpeg loudnorm, verified with ebur128). No SFX assets is
  not an excuse for silence — synthesize a minimal kit locally.
- Word-synced captions for speech: 2–4 words per page, active word in
  hero colour, around 65% height.
- Emoji are not icons (they break the palette); draw glyphs instead.

## Pattern library (implementations mastered)

Premium entrance (spring fade+rise+scale), staggered children,
word-by-word reveal, drifting background mesh, soft-light colour grade,
procedural film grain with per-frame flicker offset, vignette,
Ken Burns with rounded-card masking, animated counter with tabular
numbers, spark/radial rays with staggered spring, fast exits,
idle breathing, 3-layer parallax (0.3/0.6/1.0 speeds), transitions
(whip pan, scale-through, mask wipe; 8–14 frames), motion blur for
fast movers, audio/SFX sync on the beat, TikTok-style captions.

## Pre-delivery checklist (run every time)

Zero linear easing; entrances 2–3 properties and staggered; exits
faster; Ken Burns on every still; 5-layer stack present; one hero
colour; display font on heroes; pixel gaps; at least 3 holds;
SFX on major hits; audio −14 LUFS ±2; text in safe zone; frames
extracted, inspected, fixed, re-rendered, re-inspected.
