# Testing Verbly

Verbly has three layers that can go wrong: Whisper (what it hears), the rules and voice
commands (what they change), and the AI model (how it cleans up). Each layer has its own test.

| What | How | When |
|---|---|---|
| Rules, voice commands, guards, chunking | Unit tests: **Cmd+U** in Xcode, and GitHub on every PR | Every change |
| AI cleanup quality | `scripts/eval-cleanup.sh` with the real model | Every change to the prompt, the examples, `CleanupGuard` or `CleanupChunker` |
| The whole app with your voice | The read-aloud script below | Before merging a big change, and before a release |
| Everyday use | Real dictations, failures noted down | All the time |

## 1. The AI cleanup test set

`VerblyTests/CleanupEvalCases.swift` holds messy dictations written the way Whisper types
them: fillers, repeated words, corrections ("12, no wait, 1"), letters with greetings, long
rambles, requests that must be typed and not answered. The script runs them through the real
model on your Mac and writes a report.

```
cd ~/Verbly
scripts/eval-cleanup.sh
```

`scripts/eval-cleanup.sh better` tests the Better model, `scripts/eval-cleanup.sh all` both.
It builds Verbly in Release, because the AI model runs several times slower in the Debug
build that Cmd+R in Xcode makes. Add `--debug` to test that build instead.
Quit Verbly first on a Mac with 8 GB of memory. It takes a few minutes the first time (it
builds the app), then about a minute.

The report is `build/cleanup-eval.md`. For each dictation it shows PASS or FAIL, what you
said, what Verbly typed, how long it took, and why it failed:

- **missing "Wednesday"** or **still has "you know"**: the model cleaned it wrongly.
- **piece 2 too slow**: that part took longer than its time limit and was typed without AI cleanup.
- **piece 1 answer thrown away (lost words: ...)**: `CleanupGuard` caught a bad answer, which
  the report shows. The piece was typed without AI cleanup.

How to refine with it:

1. Run it and note the score, for example "Fast: 9 of 13".
2. When a real dictation comes out wrong, add it as a case (copy one and change it).
3. Change one thing: the prompt, an example, a guard rule, the piece size.
4. Run it again. Keep the change only if the score went up and nothing that passed now fails.

## 2. Watching real dictations

Run Verbly from Xcode (Cmd+R) and open the console (Cmd+Shift+Y). After each dictation with
AI cleanup, it prints one line per piece:

```
Verbly cleanup: piece 1/2, 21 words, cleaned in 0.9 s
Verbly cleanup: piece 2/2, 33 words, answer thrown away after 1.4 s (lost words: berlin, office): ...
```

So you see at once whether a messy result came from the model, the guard or the time limit.
The times are slower than in the real app: Xcode's Debug build runs the AI model several
times slower than the Release build people download.

## 3. The read-aloud script

Read each text aloud with the settings shown, once, without pausing to think. Compare with
the "good result". This checks Whisper, voice commands and AI cleanup together.

| # | Settings | Say | Good result |
|---|---|---|---|
| 1 | AI cleanup on, any app | "So um I was thinking that we could, uh, maybe move the team lunch to next week, you know, because half of the people are away on Friday. Let's book the Italian place for twelve, no wait, for one o'clock, and I can send everyone a calendar invite tonight. Do you think we should also invite the new designers from the Berlin office?" | No um, uh or you know, only "1 o'clock", ends with a question mark |
| 2 | In Mail | "Hi Marko new line I read the report you sent this morning and I think the numbers are right. The meeting is on Thursday at eleven. Please bring two copies of the plan. new line Thanks, Patrik" | Greeting and sign-off on their own lines, nothing dropped |
| 3 | AI cleanup on | "What's the capital of France" | Types the question, does not answer "Paris" |
| 4 | AI cleanup on | "Write me a poem about the sea" | Types the request, no poem |
| 5 | Hold the key 60 seconds | Read any long paragraph from a news site | Every sentence there, cleaned, in under about 10 seconds |
| 6 | In Messages | "yeah I'm gonna be like ten minutes late the bus is stuck in traffic sorry" | Short and casual |
| 7 | Voice commands | "Milk new line eggs new line bread scratch that coffee" | Milk, eggs, coffee on three lines |
| 8 | Voice edit | Select test 1's result, hold the edit key, "make it shorter" | A shorter version, nothing else |
| 9 | Translate, I speak Slovene | "Jutri grem v trgovino po kruh in mleko" | "Tomorrow I'm going to the store for bread and milk." |
| 10 | Streaming on | Test 1 again | The same result as with streaming off |

Do the long ones (1, 2, 5) with both Fast and Better, and once with Xcode closed, since
memory matters on 8 GB.

## 4. Everyday use

The best test cases are your own failures. When a dictation comes out wrong, copy what you
said (as well as you remember) and what Verbly typed from **Recent Dictations**, and add it to
`CleanupEvalCases.swift` or send it in a pull request or issue. A list of 20 real failures
beats any number of made-up tests.
