# 朗读 (read aloud) in the book reader

Approved by the owner on 2026-12-16.

**Goal:** listen to a book while its text scrolls along, or with the phone locked.

**Not included:** 诵经 (a system voice would read it like prose), recorded or cloud voices, a mini player outside the reader.

## Approaches

1. **The voice sets the pace (chosen).** Speak a sentence at a time, highlight it, scroll to keep it in view.
2. Keep the fixed-speed scroll and speak alongside it: the two drift apart.
3. A cloud voice: sounds better, but needs a network and a paid service, and sends the text elsewhere.

## Behaviour

- A 朗读 button in the auto-scroll panel. Tapping it hides the controls and reads from the first full sentence on screen. Tapping it again returns to silent auto-scroll.
- Showing the controls pauses; hiding them resumes at the start of the same sentence, or from the top of the screen if the reader scrolled or jumped meanwhile.
- The panel's slider sets the speaking speed (`reader.speechRate`), separate from the scroll speed.
- Continues into the next chapter; stops with 已读完 at the end of the book. The spoken sentence is the saved position.
- Keeps reading when the screen is locked or another app is in front (`UIBackgroundModes: audio`), with play/pause on the lock screen. It pauses other audio. Calls and unplugged headphones pause it.
- Leaving the reader (back, or another tab) pauses it and releases the audio session.
- A short pause after a sentence, longer between verse lines, longest between paragraphs (`SpeechText.pause`), scaled with the speed. The gap between two half-verses is spoken as a comma.
- Built-in Mandarin voice, the best quality installed. Text is converted to simplified for speaking, and words it misreads are replaced by homophones (`SpeechText.homophones`).

## Parts

- `DzzCore/SpeechText`: sentence ranges, homophones.
- `Reader/ReadAloud`: what to say next; play/pause follows `autoScrolling` and `showChrome`.
- `Reader/SpeechOutput`: AVSpeechSynthesizer, audio session, lock-screen controls.
- `ChapterTextView`: highlight behind the sentence, and scrolling to it.
