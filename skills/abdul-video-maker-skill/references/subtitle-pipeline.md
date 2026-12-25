# Subtitle pipeline — forced alignment hard gate

1. Save the exact spoken script beside the audio before rendering.
2. Forced-align script text to actual audio (MMS/wav2vec2/CTC,
   Bengali-capable). Proven: MMS, 0 skipped tokens on recent episodes.
3. NEVER estimate: no equal division, no word-count proportion, no
   length-weighted word times, no proportional fallback inside clauses.
   Segment fails → re-align smaller chunks.
4. Faster-Whisper small tested unusable for Bengali word timing
   (2026-12-21). Transcription is not the timing source.
5. Caption pages: usually 2 words, exact spoken words, page in on first
   word, out on last word end. One font/size/weight whole video;
   active word gold + underline only; fixed pill, fixed position.
6. Verify: independent second alignment (word-start sd target ≤0.03 s,
   gate sd >0.3 s = rebuild); frames at 10/50/90% + 5 random + longest
   3 sentences, caption = words spoken that exact second, no slack;
   drift >0.5 s anywhere = rebuild, no upload, report delay.
7. Log alignment score, skipped tokens, sd, checks in publishing record.
