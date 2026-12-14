# Motion Reel Video Skill

Abdul's permanent default method for making videos with an AI agent:
code-rendered motion-graphics reels, podcast teasers and podcast videos,
with no manual frame editing and no paid video-generation service.

Method learned 2026-12-15 from Sohanur Rahman's reel
(https://facebook.com/reel/998124339571772): before the script, fix
(1) the skill/instruction notebook, (2) a reference style brief,
(3) the local render place. Then script + voice, render locally for free,
extract frames, look, fix, re-render.

## Use it anywhere

- **Muse / Claude / any agent that reads skills:** give the agent
  `motion-reel-video/SKILL.md` (or upload `motion-reel-video.zip`, whose
  root contains `SKILL.md` — that top-level placement avoids the
  "validation failed" error when uploading a skill zip).
- **By hand:** the proven example render scripts are in
  `motion-reel-video/scripts/` (`make_sample.py`, `make_teaser.py`).
  They need Python 3 with Pillow (raqm for Bengali shaping), FFmpeg,
  and the Noto Sans Bengali fonts. Adjust the asset paths at the top
  of `make_teaser.py` to your own audio/images/profile picture.

## House style

Vertical 720×1280, big bold Bengali typography, scene images with slow
Ken Burns zoom and dark overlay, spring/eased staggered text entrances
(never linear), fast exits, progress bar, real voice audio with waveform
bars for podcast teasers, end card with the owner's profile picture.

Bengali version: [README.bn.md](README.bn.md)

## Update 2026-12-15 (v3) — sync rule

Earlier versions were incomplete: speech, background and on-screen text
could drift apart. Now mandatory: scene timing comes from the real
audio/script sentence timestamps; each background shows that beat's
topic; headline and burned-in captions are the actual spoken words
(active word gold); numbers count up when spoken. Full mastered rules
(10 motion rules, design checklist, SFX, -14 LUFS) are in
`motion-reel-video/references/remotion-motion-graphics-mastery.md`.
Quality is the agent's job unprompted; no demo videos unless asked.
