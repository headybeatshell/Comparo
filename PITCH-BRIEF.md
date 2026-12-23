# Studio Buddy 2.0 — brief for a pitch deck

Use this brief to build an English pitch deck that explains how Studio Buddy 2.0 works.
Screenshots of the app will be provided separately: place each one where a slide says **[Screenshot: …]**.
Keep the deck's look close to the app: black background, cream text, mint (#a9ecd5) accents, coral (#e0604f) for recording and pause, green (#00A86B) for play. Thin sans-serif headlines, small spaced-out monospace labels.

Publisher: **bananapp** — https://bananapp.fr/studio-buddy/

---

## The product in one line

**Studio Buddy is a pocket studio assistant for musicians and producers: compare mixes A/B, track every version of a song with timed notes, capture ideas in one tap, tune up, and turn your jams into songs — on iPhone and iPad, offline, with no account — and free.**

## The problem

- Musicians bounce dozens of versions of a song and lose track of which one is which, and of the feedback on each.
- Comparing two mixes fairly (same start, same loudness, on everyday speakers) usually means a laptop and a DAW.
- Ideas come at random moments; by the time a voice memo app is open, the idea is gone — and memos pile up unsorted, at a low level.
- Long jams recorded to a click contain great passages that are tedious to cut and reassemble.

## The solution: three tools in one app

| Tool | What it does |
|---|---|
| **Comparo** | Sample-accurate A/B comparison of two mixes, with loudness metering, playback simulations and streaming normalization. |
| **Notes** (with **Rec** and a **tuner**) | One project per song: versions (V1, V2, V3…), timed notes on the waveform, exportable as DAW markers. Rec, a one-tap idea recorder. A clean chromatic tuner. |
| **Chop** | Cut a jam into bar-aligned blocks, trim them with your finger, rearrange them and export a new WAV. |

**Navigation:** the tool's name sits at the top; the neighbouring tools peek at the edges (Notes on the left, Comparo in the middle — where the app opens — Chop on the right). Swipe the title or tap a neighbour to switch. A "?" button opens a full-screen help with every tool and gesture.

**[Screenshot: the top of the screen, "COMPARO" with "Notes" and "Chop" peeking at the edges]**

---

## Comparo — hear the real difference between two mixes

**[Screenshot: Comparo with two tracks loaded, B selected, green Play button]**

- Load two files (A and B). They start together, **sample-accurate**; switch between them during playback with no gap (a 5 ms crossfade avoids clicks). Big A / B buttons, a large round Play button (green to play, coral to pause), a position bar and a loop icon next to Play.
- Each card shows the file's **perceived loudness (LUFS, ITU-R BS.1770)** and **true peak**; a peak above −1 dBTP turns yellow (risk of clipping after encoding).
- **"Listen on"** simulates a phone speaker, cheap earbuds, a car or a Bluetooth speaker (filters plus a small room), to check how a mix translates.
- **"Normalization"** plays both tracks at the volume Spotify (−14 LUFS), Apple Music (−16 LUFS) or YouTube (−14 LUFS) would apply, and says which one ends up louder — you hear whether an over-compressed master loses against a reference.
- **Faithful by default:** with "Studio (original)" and no normalization, audio is neither resampled nor processed. If the iPhone's output runs at another sample rate, a small yellow "!" says so.
- **Swipe a track to the left** to remove it. Plays with the screen locked, with lock-screen controls.

## Notes — every version of a song, and what to fix in it

**[Screenshot: project list with hearts, the mint "+" and the "3 of 3 projects" Pro card]**
**[Screenshot: project page — "Stage:" pill, versions with green quick-play buttons]**
**[Screenshot: a version full screen with waveform, mint note markers, trash and share icons]**
**[Screenshot: landscape waveform with a note being typed]**

- **One project per song**, with its stage (Idea, Writing, Arrangement, Mix, Master, Done) in a "Stage:" pill. Projects untouched for 14 days are flagged "paused". Heart your favorites and filter by favorites.
- **Versions:** add bounces with "+"; they are numbered V1, V2, V3… and stored in the app. A **green quick-play button** on each row plays a version without opening it (with a progress ring).
- **A version opens full screen:** waveform, playback, a description of what changed. **Swipe from the left edge** to go back.
- **Timed notes:** while listening, just start typing — the note is pinned to the moment you started. Each note is a mint marker on the waveform; tap it to jump back.
- **Turn the iPhone** (or tap the rotate button) and the waveform fills the screen, to annotate comfortably. The rest of the app stays in portrait.
- **"Load as A / Load as B"** sends a version to Comparo to compare V2 and V3 in one tap.
- **Share a version:** share icon at the bottom right, trash at the bottom left (two taps). **"Audio + notes"** sends the WAV with every timed note embedded as a **marker** (readable by Reaper and Logic Pro), plus a text file of the notes — ideal to send feedback to an engineer or bandmate, or to find your notes in your DAW.
- **Swipe a version to the left** to delete it.
- Free: up to **3 projects**; **unlimited with Pro**.

## Rec — capture an idea before it disappears

**[Screenshot: Rec with the big coral "Record" button and the list of ideas with quick-play buttons]**
**[Screenshot: an idea opened full screen, with "Add details +", trash and share icons]**
**[Screenshot: the Rec widget on the Lock Screen]**

- One big coral button: **tap and play**. Recorded as **unprocessed WAV** (no iOS voice processing), with a level meter and a clipping warning. At the end, the level is **raised automatically** (pure gain to −1 dBFS, no compression) so ideas are as loud as a voice memo — can be turned off.
- Optional **headphone click**, **one-bar count-in** and **tap tempo** (the ⋯ button).
- Each idea: quick-play button, favorite heart, and full-screen details: name, and on demand ("Add details +") a tag (melody, riff, chords…), tempo, key and a description. Share or delete from the icons at the bottom.
- **An idea becomes a project in one tap** (its recording becomes V1), or is **added to an existing project** as its next version.
- **Lock Screen and Home Screen widget**: one tap opens Rec and starts recording. Also works with Siri ("Record an idea in Studio Buddy"), Shortcuts and the Action button.

## Tuner — tune up in a second

**[Screenshot: the tuner with a big note letter and the needle]**

- A third pill in Notes. The note appears in large type (in solfège on a French iPhone, letters in English), with its frequency and a needle from −50 to +50 cents; it turns **mint when in tune** (within 5 cents).
- Adjustable reference pitch (A4 from 415 to 466 Hz). The microphone is used only while the tuner is on screen.

## Chop — turn a jam into a song

**[Screenshot: Chop "Cut" view with colored blocks on the waveform]**
**[Screenshot: Trim sheet with the two handles on the zoomed waveform]**
**[Screenshot: Chop "Arrange" view with the 16-bar grid and the playhead]**

- **Import a jam** played to a click: from Files, from a Notes version or from a Rec idea. The original file is never modified.
- Set the **tempo** (with Tap) and the **first beat** ("Here" places it at the playhead) so the bar grid lands on the 1.
- **Cut:** while listening, tap "Mark start" then "Mark end": the passage becomes a block (A, B, C…), snapped to the bars. Turn the iPhone for a full-screen waveform. Tap a block's letter to loop it.
- **Trim:** touch and hold a block → drag two handles on a zoomable, detailed waveform, freely (not snapped), to the hundredth of a second, while it loops. Swipe a block to the left to delete it.
- **Arrange**: add blocks in any order on a 16-bar-per-line grid; move, double, remove or rename them (touch and hold). The playhead runs across the blocks; playback chains the passages with no gap.
- **Export** as 24-bit WAV: as a new version in Notes, into Comparo, or shared anywhere.

---

## Business model: free first, Pro later

- **Launch (version 2.0): everything is free** — every feature, no ads, no in-app purchase. Goal: build an audience, collect ratings and measure real interest (App Store Connect analytics: downloads, conversion, retention — no tracking inside the app).
- **Later (about 6 months, if interest is confirmed): Studio Buddy Pro** as a **one-time in-app purchase (€4.99)**, no subscription, no ads. It is already built into the app, dormant.
- **Early users keep everything:** whoever installed the app during the free period keeps all features for free, forever — only new users would see the Pro offer. "Download it now, it stays free for you."
- Planned split once Pro is switched on:

| Free | Pro |
|---|---|
| Comparo: sample-accurate A/B, LUFS and true peak, loop | "Listen on" simulations and streaming normalization |
| Notes: up to 3 projects, versions, timed notes, landscape, Audio + notes export | Unlimited projects |
| Rec: record, replay, level boost, idea → project | Click, count-in and tempo; Rec widget and Siri shortcut |
| Tuner | — |
| Chop: import, cut, trim, loop blocks | Arrange and export |

- Pro features would stay visible with a mint "PRO" badge, upgrade cards at the right moments, and "Restore purchases". Payment fully handled by Apple: still **no data collected**.

---

## Why it's different

- **Built for musicians' real workflow:** idea → project → versions → feedback → comparison → arrangement, in one place.
- **Native iOS app** (SwiftUI, AVAudioEngine, Accelerate, StoreKit): fast, works offline, plays in the background and with the silent switch on.
- **Private by design:** no account, no ads, no analytics, no server. Everything stays on the device; projects are visible in the Files app. App Store label: "Data Not Collected".
- **Audio-faithful:** lossless WAV recording and export, sample-accurate A/B, no hidden processing.
- **Fast to use:** gestures everywhere — swipe to delete, swipe the title to switch tools, swipe from the edge to go back, quick-play buttons, rotate for a full-screen waveform.
- **Bilingual:** French and English (follows the iPhone's language).

## Who it's for

- Home-studio musicians, beatmakers and producers.
- Mix and mastering engineers checking revisions and references.
- Songwriters capturing ideas on the go.
- Bands jamming to a click and building songs from their best moments.

## Key facts

- iPhone and iPad, iOS 17+. Free, no ads, no in-app purchase (a one-time Pro upgrade may come later; early users keep everything).
- Files: WAV, AIFF, FLAC, MP3, AAC; "Open in Studio Buddy" from Files, AirDrop or Mail.
- Version 2.0: Comparo, Notes with Rec and the tuner, Chop, Rec widget, French and English — all free. (Ghost, the masking detector of version 1.0, was retired to keep the app focused.)
- Support and privacy: https://bananapp.fr/studio-buddy/

---

## Suggested deck outline (12–14 slides)

1. **Title** — Studio Buddy, the one-line pitch, app icon.
2. **The problem** — scattered versions, unfair comparisons, lost ideas, unused jams.
3. **The solution** — three tools, one app; swipe the title to switch. [Screenshot: header]
4. **Comparo** — A/B, loudness, "Listen on", normalization. [Screenshot]
5. **Notes** — projects, versions, quick play. [Screenshots: list + project]
6. **Timed notes** — notes on the waveform, landscape, "Audio + notes" export to the DAW. [Screenshots: version + landscape]
7. **Rec** — one-tap recording, level boost, idea → project. [Screenshot]
8. **Rec widget** — record from the Lock Screen. [Screenshot]
9. **Tuner** — clean and instant. [Screenshot]
10. **Chop** — cut, trim, arrange, export. [Screenshots: Cut + Trim + Arrange]
11. **Free first** — everything free at launch, Pro later for new users only, early users keep everything.
12. **Why it's different** — native, offline, private, audio-faithful, gesture-driven.
13. **Who it's for** — target users.
14. **Closing** — tagline, App Store, bananapp.fr.
