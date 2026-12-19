# Studio Buddy — brief for a pitch deck

Use this brief to build an English pitch deck that explains how Studio Buddy works.
Screenshots of the app will be provided separately: place each one where a slide says **[Screenshot: …]**.
Keep the deck's look close to the app: black background, cream text, mint (#a9ecd5) accents, coral (#e0604f) for recording, green (#00A86B) for play. Thin sans-serif headlines, small spaced-out monospace labels.

---

## The product in one line

**Studio Buddy is a pocket studio assistant for musicians and producers: compare mixes A/B, track every version of a song, capture ideas in one tap and rearrange your jams — all on your iPhone, offline, with no account.**

## The problem

- Musicians bounce dozens of versions of a song and lose track of which one is which, and of the feedback on each.
- Comparing two mixes fairly (same start, same loudness, on everyday speakers) usually means a laptop and a DAW.
- Ideas come at random moments; by the time the phone's voice memo app is open, the idea is gone — and memos pile up unsorted.
- Long jams recorded to a click contain great passages that are tedious to cut and reassemble.

## The solution: three tools in one app

| Tool | What it does |
|---|---|
| **Comparo** | Sample-accurate A/B comparison of two mixes, with loudness metering, playback simulations and streaming normalization. |
| **Notes** (with **Rec**) | One project per song: versions (V1, V2, V3…), time-stamped notes on the waveform, and Rec, a one-tap idea recorder. |
| **Chop** | Cut a jam into bar-aligned blocks, fine-tune them with your finger, rearrange them and export a new WAV. |

Switch tools with the pills under the logo. A "?" button explains everything.

---

## Comparo — hear the real difference between two mixes

**[Screenshot: Comparo with two tracks loaded, B selected]**

- Load two files (A and B). They start together, **sample-accurate**, and you switch between them during playback with no gap — a short 5 ms crossfade avoids clicks.
- Each card shows the file's **perceived loudness (LUFS, ITU-R BS.1770)** and **true peak**; a peak above −1 dBTP turns yellow (risk of clipping after encoding).
- **"Listen on"** simulates a phone speaker, cheap earbuds, a car or a Bluetooth speaker (filters plus a small room), to check how a mix translates.
- **"Normalization"** plays both tracks at the volume Spotify (−14 LUFS), Apple Music (−16 LUFS) or YouTube (−14 LUFS) would apply, and says which one ends up louder — so you hear whether an over-compressed master loses against a reference.
- **Faithful by default:** with no option on, audio is neither resampled nor processed. If the iPhone's output runs at another sample rate, a small yellow "!" says so.
- Keeps playing with the screen locked, with lock-screen controls.

## Notes — every version of a song, and what to fix in it

**[Screenshot: project list with hearts and the mint "+" button]**
**[Screenshot: project page — stage menu, versions list]**
**[Screenshot: a version full screen with waveform and notes]**
**[Screenshot: landscape waveform with a note being typed]**

- **One project per song**, with its stage: Idea, Writing, Arrangement, Mix, Master, Done. Projects untouched for 14 days are flagged "paused". Favorite projects with a heart and filter by favorites.
- **Versions:** add bounces with "+"; they are numbered V1, V2, V3… and stored in the app.
- **A version opens full screen:** waveform, playback, a description of what changed.
- **Time-stamped notes:** while listening, just start typing — the note is pinned to the moment you started. Each note appears as a mint marker on the waveform; tap it to jump back.
- **Turn the iPhone** (or tap the rotate button) and the waveform fills the screen, to annotate comfortably. The rest of the app stays in portrait.
- **"Load as A / Load as B"** sends a version to Comparo to compare V2 and V3 in one tap.

## Rec — capture an idea before it disappears

**[Screenshot: Rec with the big coral "Record" button]**
**[Screenshot: an idea opened, with "Add details +"]**
**[Screenshot: the Rec widget on the Lock Screen]**

- One big coral button: **tap and play**. Recorded as **unprocessed WAV** (no iOS voice processing), with a level meter and a clipping warning.
- Optional **headphone click**, **one-bar count-in** and **tap tempo** (the ⋯ button).
- Each idea: name, favorite heart, and on demand ("Add details +") a tag (melody, riff, chords…), tempo, key and a description.
- **An idea becomes a project in one tap:** its recording becomes V1.
- **Lock Screen and Home Screen widget:** one tap opens Rec and starts recording. Also works with Siri ("Record an idea in Studio Buddy"), Shortcuts and the Action button.

## Chop — turn a jam into a song

**[Screenshot: Chop "Cut" view with colored blocks on the waveform]**
**[Screenshot: Trim sheet with the two handles on the zoomed waveform]**
**[Screenshot: Chop "Arrange" view with the 16-bar grid]**

- **Import a jam** played to a click: from Files, from a Notes version or from a Rec idea. The original file is never modified.
- Set the **tempo** (with Tap) and the **first beat** so the bar grid lands on the 1.
- **Cut:** while listening, tap "Mark start" then "Mark end": the passage becomes a block (A, B, C…), snapped to the bars. Turn the iPhone for a full-screen waveform.
- **Trim:** touch and hold a block → drag two handles on a zoomable, detailed waveform, freely (not snapped), to the hundredth of a second, while it loops.
- **Arrange:** add blocks in any order on a 16-bar-per-line grid; move, double or remove them. Playback chains the passages with no gap.
- **Export** as 24-bit WAV: as a new version in Notes, into Comparo, or shared anywhere.

---

## Why it's different

- **Built for musicians' real workflow:** idea → project → versions → comparison → arrangement, in one place.
- **Native iOS app** (SwiftUI, AVAudioEngine, Accelerate): fast, works offline, plays in the background and with the silent switch on.
- **Private by design:** no account, no ads, no analytics, no network calls. Everything stays on the device; projects are visible in the Files app.
- **Audio-faithful:** lossless WAV recording and export, sample-accurate A/B, no hidden processing.
- **Bilingual:** French and English.

## Who it's for

- Home-studio musicians, beatmakers and producers.
- Mix and mastering engineers checking revisions and references.
- Bands jamming to a click and building songs from their best moments.

## Key facts

- iPhone and iPad, iOS 17+.
- Files: WAV, AIFF, FLAC, MP3, AAC; "Open in Studio Buddy" from Files, AirDrop or Mail.
- Version 2.0: Comparo, Notes with Rec, Chop, Rec widget, French and English.

---

## Suggested deck outline (10–12 slides)

1. **Title** — Studio Buddy, the one-line pitch, app icon.
2. **The problem** — scattered versions, unfair comparisons, lost ideas, unused jams.
3. **The solution** — three tools, one app (Comparo, Notes + Rec, Chop).
4. **Comparo** — A/B, loudness, "Listen on", normalization. [Screenshot]
5. **Notes** — projects, versions, time-stamped notes. [Screenshots: list + version]
6. **Notes in landscape** — annotate the waveform full screen. [Screenshot]
7. **Rec** — one-tap recording, click and count-in, idea → project. [Screenshot]
8. **Rec widget** — record from the Lock Screen. [Screenshot]
9. **Chop** — cut, trim, arrange, export. [Screenshots: Cut + Trim + Arrange]
10. **Why it's different** — native, offline, private, audio-faithful.
11. **Who it's for** — target users.
12. **Closing** — tagline, App Store, contact.
