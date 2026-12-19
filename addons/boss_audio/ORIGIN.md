# BOSS BROTHERS: optional local audio

The fourteen track/cue assets included here are the selected, byte-identical
audio from the project's supplied **Boss-Audio-Godot4-V2** handoff.
The five original stereo Vorbis tracks carry an original score, and the
PCM cues were synthesized offline. No recordings or sample libraries are
required. See the unchanged handoff usage notice in `LICENSE.txt`. This
notice applies to the supplied work, not to Godot or to the repository
as a whole. Two later game-authored mono additions, sfx/ally_call.wav and
sfx/ui_confirm_soft.wav, are synthesized from scratch by the reproducible
stdlib generator tools/audio/synth_presentation_cues.py. They use only
oscillators and envelopes, no recordings or outside work. The original archive, demo and third-party handoff scripts
are not part of the game.

`runtime.gd` is the receiving game's small offline adapter. The game owns
all stage decisions, event deduplication across peers, and volume
preferences; the adapter does not connect to the network or store files.
It exposes `play(event_id)`, `set_music(stage)`, and
`set_mix(master, music, effects)` using linear 0–1 volume controls.
Each local instance gives music and effects separate isolated buses.
Effects use seven voices: two shared combat voices and one each for the
quiet Ready acknowledgement, ally call, revive, pair cast and run end.
Protected cues do not restart on repeats and cannot steal one another.
The mixer retains saved levels; short, independent cue holds make space in
the score and combat effects without changing preferences. Muting effects
stops one-shots instead of replaying their tails on unmute. Four tracks
loop from the start, while results ends naturally and won't restart on
a duplicate stage request. On a real application close the owner can call
`shutdown()`, then let the audio server run briefly before quitting so
Godot can release its asynchronously retired playback objects.

All source files decode offline. The staged audio is verifiable using
`sha256sum -c SHA256SUMS` from this directory. Production authorship notes
in the upstream handoff described newly authored score events and
procedural synthesis using oscillators, noise, filters and envelopes.
Independent FFmpeg analysis of the 5 tracks measured integrated
-18.9 to -17.4 LUFS, with maximum true peak -3.2 dBTP before the mixer.
This is not a claim of Windows-device latency or acoustic output.
