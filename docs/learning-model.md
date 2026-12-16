# Learning model

## Vocabulary

List of terminology/definitions

| Term | Meaning |
| --- | --- |
| **Card** | One thing being learned: word, translation, definition. |
| **My Vocabulary** | Every card of the language pair, whether or not it sits in a custom deck. |
| **Deck** | A read-only list of words shipped in the dictionary. Learning a deck runs a Discover round over its words. |
| **Custom deck** | The learner's own deck. A card sits in at most one, and stays in My Vocabulary when the deck is deleted. |
| **Stability** | How many days a card can go unreviewed before its recall falls to 90%. Lives on the card and decides when it is next due. |
| **Stage** | Stability shown as one of four steps of progress. Display only. |
| **Progress** | Stability on a log scale, from 1 day to the stability the learning intensity calls learned. The progress ring draws it as a continuous arc. |
| **Session** | A sequence of exercises over a fixed set of cards. All or nothing. |
| **Intensive learning** | The session type that takes cards from the pool and puts them on the schedule. |
| **Repetition** | The session type that works through cards already on the schedule. |
| **Completed** | Learned: its stability reached what the learning intensity asks for. Out of rotation until sent back to the pool by hand. |

Note what is **not** here. There is no lesson-level schedule, no per-exercise progress, and no word
state machine. See the superseded section at the end.

## The card

Three fields, all supplied when the card is created:

- **Word**, in the target language, with its article for nouns.
- **Translation**, in the **native** language.
(NOT IMPLEMENTED)
- **Definition**, in the **target** language. Optional, and never asked for on its own.

The definition exists because an advanced word often has no clean counterpart in another language.
Explaining it in the language being learned works better than forcing a one-to-one pair. It is always
paired with the translation rather than replacing it, since demanding a written definition for every
card would be unusable.

> spoon — ложка — utensil with a shallow bowl and a handle

Wherever the translation is shown, the definition is shown with it.

Each field records whether it came from a dictionary or was typed by the user.

**Only the word is spoken automatically.** The definition is a full sentence in the target language, and dubbing it
on every card would be too much talking.

## The card's life

A new card starts in the Learning Pool, the part of My Vocabulary not yet on the schedule.
Finishing an intensive learning session counts as the first "I know it" for the words that session
taught. They come back two days later.

The schedule is FSRS. Each card carries two numbers. Stability is how many days the card can go
unreviewed before its recall falls to 90%. Difficulty is how hard the
card has proved, and it decides how fast stability grows.

Every review answer is "I know it" or "I forgot". "I know it" grows stability, and more so when
the word was hard to recall: a late answer grows it more than one on time. "I forgot" cuts stability
down, so the word comes back within days, and it raises difficulty. The next date is the day recall
would fall to the recall target, 93% by default.

A card is learned, Completed, once its stability reaches what the learning intensity asks for, 180 on
Normal. With every answer "I know it" a word comes back on days 2, 8, 23, 58 and 137 and is learned
then. One "I forgot" at the third review makes that eight reviews instead of five and moves the day to
195. Both hold until the weights are fitted to the user.

A missed day costs nothing. The card stays due until it is reviewed, and the answer accounts for
how late it is.

The progress ring shows the card's stability on a log scale, so each "I know it" fills about the same
share of it. On Normal a word fills 22% after training, then 41, 60, 77 and 92%, and the ring closes
once the word is learned. An "I forgot" empties part of the ring, and how much shows how far the word
fell back. The ring used to have four sections. A word reached the last one two reviews before it was
learned, so the ring looked finished for about four months.

The user can send any card, completed or not, straight back to the pool by hand from My
Vocabulary. That clears its stability and difficulty, and the next training teaches it from
scratch.

## Sessions

A session has a **template**: a sequence of exercises and a rule for moving between them. And it
has **runtime state**: which stage it's on, and whether it's finished.

### Intensive learning

Runs on a fixed number of words, set by the training word count (default 15). The session is
filled from the Learning Pool, then from the dictionary. The pool is taken in turns from nouns, verbs,
adjectives, adverbs and every other part of speech, oldest first within each, and a word whose
spelling is already in the session, accents and case ignored, or that shares any translation with a
word in the session is left for a later one. Two words that both mean "house" are as easy to mix up
as two readings of one spelling. Only that last step asks the
user anything - triage runs when the pool cannot fill a session, and never when it can.

A custom deck with Daily learning off keeps its new cards out of this session. Its scheduled reviews stay. Learn on
a custom deck runs the same session over that deck's new cards alone, whether Daily learning is on or off, and it
keeps its own place next to the daily session.

Words are picked when a session starts and promoted when it finishes.

Five stages, always in the same order. Two settings control most of the numbers below:
`CardsPerExercise` (default 10) and `RepeatsToMaster` (default 3). Quitting partway through
restarts the stage you were on; earlier stages don't redo.

**Stage 1, flashcards.** A single pass through the session's words in their order, both languages shown
together. A Continue button appears once every card has been shown once. Keep going past that
instead, and the draws switch to weighted random, indefinitely, until you press Continue.

**Stage 2, flip.** Graded recall. The learner sees one side, reveals the other, and answers "I knew
it" or "I forgot". The words come in batches of `CardsPerExercise`. A "knew it" adds one to the
card's count, a "forgot" takes one away, floored at zero. The next batch starts with the cards that
have the lowest count, so a forgotten card comes back in the next batch rather than at the end of a
full round. The stage ends when every card was known twice. The number is a setting, "Times known
per word", from 1 to 5.

The shown side follows each card's own count. A card known zero times shows the French word, a card
known once shows the translation, and a card known more often picks a side at random. A forgotten card
drops its count and so starts again from the word.

**Stage 3, choose a translation.** Three exercises of `CardsPerExercise` cards each. Each screen
has one correct card and five wrong options, drawn from the whole session the same way exercise 3
already works outside intensive learning.

**Stage 4, mastery.** Draws from a pool of three exercise types: audio transcription, typing the
French word from its translation, and filling a gap in a sentence. Each batch of `CardsPerExercise`
cards picks one of the three at random, weighted 40, 20 and 40, runs it, then picks again for the
next batch, never the one that just ran. Training opens with one audio batch and picks at random
from then on. Review opens with one of each.

Without sound, transcription drops out of the pool: either speech is off, or pronunciation does not
play automatically. The header's mute button turns the second off. The check runs before every
batch, so muting partway through the stage takes effect at the next batch. With transcription out,
two types remain and they alternate. When transcription was the only type turned on, typing the
word takes its place.

The gap exercise shows a French sentence with the card's word blanked out, and the sentence's
translation above it. While the question is up, the sentence is spoken with a short pause where the
word was, because hearing the word would give it away. Once the answer is in, only the missing word
is spoken, since the whole sentence would still be playing when the learner moves on to the next
one. Replay and slow speech say the same thing as the screen it is on. The sentence must contain the card's exact spelling, and for a noun the
gap leaves the article out. The sentence comes from Tatoeba first, made only of words the learner
already knows, then from the card's meaning example. A card with neither types its French word
from the translation instead.

Typing the translation from the French word is gone from this stage. The review card already asks
the French-to-native direction, and asking it again in writing tested the keyboard more than the
memory.

Every card carries one running count for the whole stage. A correct answer adds one, a wrong answer
subtracts one, floored at zero. Selection favours cards that aren't done yet; a card that's already
reached the count only comes up again to fill out a batch once every not-yet-done card has already
appeared in it.

The stage runs in up to three phases that share that count. The first phase is the exercise pool
above, and it ends once every card has reached `RepeatsToMaster`. The second and third phases are
the sentences. A word that has a sentence counts up to `RepeatsToMaster` plus 2, so 5 at the default
of 3, and a word without one counts up to `RepeatsToMaster`. The count on screen is the word's count,
whichever phase is running.

The sentences are the session's words in whole sentences, one per word. The sentence is the card's
meaning example, when the card has a meaning and the meaning has an example. Otherwise it is a
sentence made only of words the learner already knows, which contains that session word. Among
those, the stage prefers sentences that hold more of the session's words, and each word weighs up to
half the session's word count of its best candidates, at least one. A phrase card with neither is
searched for in the sentence text. A sentence never appears twice in one session. A word that finds
no sentence takes no part in the sentence phases, and a session where no word finds one has the
first phase only. [sentence-selection.md](sentence-selection.md#session-sentence-stage) has the full
pick.

In the second phase the learner hears each sentence and builds it from shuffled French word tiles.
In the third phase the learner hears it again and picks the words of its translation from native
tiles that include three distractors; the order of the picked words does not matter. On desktop and
mobile, typing a word and pressing Space places the matching tile; accents can be left out, and an
unambiguous start of a word is enough. Backspace on an empty slot takes the last tile back. Placing
the last tile does not check the sentence; the Submit button, or Enter on desktop, does. Enter with a
word typed places it and then submits when the sentence is full. A remembered option, Hard mode,
replaces the tiles with a text field. Every sentence has to be
answered correctly once in each phase, and each of those answers adds one to its word's count; a
missed sentence comes back later in the phase. A phase starts once every sentence of the one before
it is done.

Without sound, both phases work from the written sentence instead, and their order flips. In the
second phase the learner reads the French sentence and builds its translation from native tiles with
three distractors. In the third phase the learner reads the translation and builds the French sentence
from French tiles that include three distractors taken from the other sentences, in order. Hard mode
applies to the French sentence, so it moves to the third phase. Each phase checks the sound when its
batch starts, and a phase restored from a checkpoint keeps the direction it was saved with.

Complete stage skips the running phase, and restart stage restarts it.

**Stage 5, speed match.** One exercise, a full pass over the whole session's words, target
language always on the left, native always on the right. The exercise splits into screens of five
pairs. The score does not matter. Without sound, the left column shows the words even when the voice
prompt is on. The same goes for the voice prompt in multiple choice.

Multiple choice and speed match can each be turned off in settings, separately for Training and
Review. A session started afterwards has no such stage. A session in progress keeps its stages
until it is restored from its checkpoint, for example after the app restarts. One restored inside a
stage that is now off continues at the stage after it. The sentences can be turned off the same
way, and then the mastery stage has its first phase only.

**Finishing.** The words this session taught go on the schedule. Not the whole pool, and not the
whole pool: a session teaches a slice of both.

### Repetition

Every card due today goes into one pool, then gets split at random into sessions of N, default 20.
Splitting by stage instead would produce a session of three cards whenever one stage happens to
hold three cards, so it's random. Each card goes to the earliest session with room that holds no
card with the same spelling, accents and case ignored, and none that shares a translation with it.
When every session with room holds one, the card goes to the first session with room anyway.

**Quick pass.** When cards with at least the learning intensity's quick review stability are due, Review asks about them first, with the review card alone. A learner who still knows one
does not need the whole session for it. A "yes" counts as "I know it" at once. A "no" puts the card
into the review that follows, where it skips the review card, goes through the practice, and counts
as "I forgot" when that review ends. The follow-up review takes the forgotten cards first and fills
up with the earlier due cards. If the app closes between the two, the forgotten cards are still due
and the quick pass asks about them again.

The quick pass ends on the Complete screen with its own count and time, like every other session.
When a review follows, the screen's button reads Continue and starts that review. Leaving through
the back arrow skips it, and the forgotten cards stay due.

A repetition session starts with a review: the French word shown, its meaning revealed, and a yes
or no answer. A "no" counts as "I forgot", but the card still goes through the rest of the
session's exercises.

After the review come the mastery stage, which asks for three correct answers per card, and speed
match. Multiple choice and sentences are off by default for Review and can be turned on in its
settings. Only the review's yes or no changes a card's schedule.

### Decks

A deck is a fixed list of words, for example the IELTS General list. It lives in the dictionary, so it never syncs and the learner cannot change it. A deck word names a reading by headword and part of speech, and it can name one meaning by its gist.

Opening a deck shows its words in My Vocabulary's layout, each with its learning status. A word takes the furthest card of its reading. When the deck names a meaning, only a card of that meaning counts, or a card with no meaning; a learner who knows one meaning of a word is still asked about the others. A word the learner marked known, with no card of its reading, shows as learned. A known mark can name one meaning, and then it covers only deck words of that meaning and deck words that name none. Triage also marks every word it turns into a card, so a mark older than a deleted card of that word does not count: deleting the card makes the word new again. Every other word is new.

Learn runs triage over the deck's new words, most common first by teaching rank, with no word limit. The deck view keeps the deck's own order. Each word becomes a card or is marked known, and triage ends when none is left. The cards go to the pool, so the next intensive learning session teaches them.

## The exercises

These are the building blocks a session template arranges. Every one plays the word's pronunciation.
Any exercise can be played separately, outside of session, over My Vocabulary.
Any exercise can be made infinite.
Every exercise has a turtle button in its top bar. It says again what the exercise last said, or the card's word when nothing was said for this card, at 0.6 times the exercise's own speed.
Some exercises have "score", that is combined from question results ('yes''no''skipped')

Where an exercise shows an example sentence with its translation, the sentence is the card's meaning
example. A card with no meaning, or whose meaning is not in the dictionary, shows its hint instead,
without a translation.

### Exercise 1 — Combined flashcard

Word, translation and definition shown together, browsed back and forth. No grading and no data. Loose
first exposure to the whole set.

### Exercise 2 — Flip

One side shown, the other revealed on demand, then "I knew it" or "I forgot". In Training the
answer feeds the stage's count, so a forgotten card comes back sooner. The answer never changes a card's
schedule.

### Exercise 3 — Multiple choice, six options

One prompt with six candidate answers. Direction is mixed per screen.

The five wrong options come from the other cards in the same set, deliberately. Telling apart cards
being learned right now is harder than telling them from unrelated vocabulary, and harder is the
point. Has scoring.

Options are deduplicated by text, because two cards sharing a translation would otherwise put the
same answer on screen twice and leave the question with no right answer. Has scoring.

### Exercise 4 — Typed word and gap fill

- **Type the word.** Translation shown, target word typed.
- **Fill the gap.** A target-language sentence with the word blanked out and its translation shown,
  the missing word typed. Speaks the sentence with a pause for the word, then the missing word
  once answered.

Each can be turned off for Training and Review separately. Has scoring.

### Exercise 5 — Transcription from audio

Pronunciation played, spelling typed. Meaning is not involved.

Worth more in French than in English, because French spelling and French sound diverge badly. It is
possible to know a word on paper and not recognise it spoken. Has scoring.

### Exercise 6 — Speed matching

Six words in one column and six translations in the other, paired against the clock. Trains automatic
lookup rather than acquisition. Has scoring.

### Exercise 7 — Correct-Incorrect

Target word is shown, translation/definition revealed after "yes" or "no" answer. Same form and card UI as exercise 2 - flip. Has scoring.

## Exercise length

A **setting, independent of how many cards the session holds.** Default 10 Cards. Cards are drawn
without repeats, and a card only appears a second time once every other card has appeared, so a small
set fills the count by starting another shuffled pass rather than by clustering.

## Scoring

Applies to the graded exercises. Flashcard records nothing.

Each card is worth up to **30 points**. A buffer of N seconds runs on presentation, and answering
inside it pays the full 30. After the buffer the value counts down one point per second, to zero.

| Outcome | Points |
| --- | --- |
| Correct inside buffer | 30 |
| Correct after buffer | 30 minus elapsed seconds |
| "Don't remember" | 0 |
| Incorrect answer | −30 |

**There is no pass mark.** A run reports its score against the maximum and nothing more.

The gap between "don't remember" and a wrong answer is deliberate. Admitting ignorance costs nothing.
Confidently producing the wrong word costs the full value, because that is an actively incorrect
memory rather than an absent one.

### Buffer lengths
* configurable in code, for each exercise type.

## Typed answer comparison

Applies to exercises 4 and 5, in order:

- **Case is ignored.**
- **Whitespace is ignored**, including internal spaces. A space is accepted where a hyphen belongs.
- **Accents are not required.** `le cafe` passes for `le café`, reported so the real spelling can be
  shown.
- **The article is mandatory.** `chien` for `le chien` is wrong.

Two consequences, both deliberate. Gender is tested, because the article is required. And accent
leniency cannot distinguish words differing only by an accent, so `ou` and `où` are interchangeable.
A test pins that behaviour down so it stays a decision.

When the learner types a translation, which is the native language, two more rules apply. A wrong
answer there is most likely a slip of the keys and not a gap in knowledge, so it is not punished.

- **The opening words are enough.** `look` passes for `to look at`. Only the opening words count, so
  `at` does not pass.
- **One letter may be wrong.** A letter inserted, dropped or replaced: `louk` and `looke` pass for
  `look`. This applies to words of four letters or more, because one letter apart is a different
  word among short ones, `cat` and `car`.

Both rules apply to each alternative of a translation on its own. Typing the target word keeps the
exact comparison, since its spelling is the thing being learned.

After a wrong answer or "Don't know", the right answer stays on screen and the learner types it
again before moving on. Only the first answer is scored; the retype is not, however many tries it
takes. A screen that moves on by itself after a right answer also moves on after a right retype.

Both rules are flags, so either can be reversed without touching the comparison code.

## Schedule settings

Review settings hold one choice, the learning intensity, synced between devices. Each level sets three
numbers:

| Level | Recall target | Learned at stability | Quick review at stability |
| --- | --- | --- | --- |
| Light | 90% | 90 | 14 |
| Normal, the default | 93% | 180 | 14 |
| Hard | 95% | 250 | 14 |

Higher brings reviews sooner and adds more of them. The quick review number is the same on every
level, because stability means the same thing on each: a word that strong is remembered equally well.
A word answered "I know it" every time gets two full reviews and one quick on Light, two full and three
quick on Normal, and three full and four quick on Hard.

**Custom** shows the three numbers as sliders: recall target 80 to 97%, learned at stability 30 to
730, quick review at stability 1 to 60. The first time Custom is picked, it starts from the level
picked before. After that it keeps its own numbers when the user switches away and back.

An older install stored only a recall target and a quick review number in days. It moves to the
nearest level, unless the user had changed the quick review number from 14, which makes it Custom
with their numbers.

A word used to be learned once its next gap reached a number of days the user chose. A higher recall
target shortens every gap, so the same number asked for more than twice the stability on Hard. A gap
just under the limit also added one long review, so a mistake could make a word learned sooner. With the
levels above, one mistake never does that for a new user, and adds three reviews when it falls on the
third. The cost is that fitted weights can still do it, because they make a word learned in two to four
reviews. A test holds the default levels to it.

Under them a timeline previews two words learned on day 0: one answered "I know it" every time, and
one that forgets at the third review, or at the last one when there are fewer. Hollow dots are quick
reviews, the red dot is the forget, and the green dot is the day the word is learned.

Changing a setting changes future answers only. Every journal event records the stability,
difficulty and due date it produced, and a rebuild after a sync keeps them, so both devices end up
with the same schedule.

The move from the Leitner ladder replayed every card's journal once, kept every due date, and gave
each old journal event the stability it produced. A card from before the journal started with its
old box gap as stability: 1, 2, 4, 14, 40 or 120 days.

### Fitted weights

The recall target was 90% at first. A learner who remembers 97% of words then gets fitted weights that
learn a word after two reviews, the last one after a wait of 26 days, and a learned word never
returns. At 93% the same learner gets days 2, 14 and 90, and on Hard days 1, 6, 30 and 144. Targets
above 95% are left out, because a new user would then get ten reviews or more.

The schedule starts on the published FSRS-5 weights except for two, which soften a forgotten answer.
Stability after forgetting (weight 11) is 3.5 instead of 1.9395, and the rise in difficulty (weight 6)
is 0.7 instead of 1.4604. Mistakes are expected of a new learner, and the published weights answered
one at the third review with five extra reviews at 95%, three of them full. The softer ones add three,
two of them full. The cost is longer waits after a mistake for a learner who forgets often. The fit moves these
two only a little, because a journal holds few forgotten answers.

Once the journal holds 1,000 training reviews, the app fits the weights to the user's own answers, and it fits them again after every 500
new ones. A training review is a "reviewed" answer on a later day than the answer before it, inside
a run that began with "learned". A "placed", "pooled" or "completed" event ends the run, so cards
from before the journal never count.

The check runs at launch, when a workspace opens, and when the app comes back to the foreground, at
most once a day. The fit reads the journal on a background thread and writes the weights to the
synced settings, so every device schedules with the same ones. Like the other schedule settings, new
weights change future answers only.

The fit follows fsrs-rs on a smaller scale. It first finds the first-review stability from the
first answer after learning. Then it runs five passes of Adam over batches of about 512 reviews,
with gradients taken by finite differences. A penalty pulls each weight towards its default, so a
small journal moves the weights only a little. The weights for Hard, Easy and a first "I forgot"
stay at their defaults, because the app never gives those answers. When the fitted weights predict
the journal worse than the defaults do, the defaults stay.

Today shows a short timeline: how many cards are due today and on each of the next several days.
No monthly calendar - a full grid was tried and dropped in favour of this.

## Target language rules

### Nouns carry their article

The card's word is `le chien`, never `chien`, from first exposure onwards. Learning the bare noun
forms the memory without gender, and gender then becomes permanently uncertain.

Gender is never a separate exercise. Requiring the article in typed answers covers it.

### Verbs: infinitive only for now

The infinitive is an ordinary card. Conjugation is a separate system and out of scope.

Reason is scale. `parler` has around 40 usable forms, so attaching them to every verb turns 500 verbs
into 20,000 items, which is a different application.

French makes this tractable later. Most verbs are regular `-er` verbs conjugating identically, there
is a smaller regular `-ir` group, and then roughly 30 irregular verbs that actually matter. So
conjugation becomes its own exercise teaching one pattern or one irregular verb, never a card per
form.

Requirement for now: a card can be tagged with a part of speech, and a verb can later point at a
conjugation table.

### Still to consider

- Adjective agreement.
- Prepositions and verb idiom, à / de / en.
- Liaison and silent letters, partly covered by exercise 5.

## Placement test

Writes `Placements.CutoffRank`, a dictionary teaching rank, once per language. Triage skips words at or below it and sentence training counts them as known. The triage word-range slider edits the same value.

The learner first picks one of four answers: new to the language, beginner, intermediate or advanced.
New records cutoff 0 without a test. The other three start the test from rank 400, 2,000 or 6,000.

### Core cards

A learner who picked new, or who picked beginner and ended below cutoff 500, gets the core cards of the language pair in the pool. They are the closed-class words, a few common adverbs and the twelve most useful verbs. French has 64 cards, Spanish 59, Portuguese 57, Italian 58 and German 59 for English speakers, and English 59 for Ukrainian speakers.

Words that only glue other words together are left out: the prepositions de, à, en and par, the relative pronouns, and every inflected form of a word that is already on the list. German and Portuguese dictionaries carry no meaning labels, so their gist column is empty.
The cards are hand-picked in `app/corecards/<target>-<native>.tsv`, one file per language pair, with the columns word, part_of_speech, translation and meaning_gist. The translation is written by hand and the card keeps it as the user's own. The meaning gist is one of the dictionary's own senses of that reading. A gist the dictionary no longer carries is logged and dropped, and the card then takes the dictionary's most popular meaning. A pair without a file adds nothing.

A headword that already has a card of the same reading is skipped, so a retake adds nothing twice.

The cards need the dictionary, which during setup downloads after this step. Setup keeps the request and adds the cards when it finishes, once the dictionary of the chosen language is the active one. Outside setup they are added at once. `-onboarding` offers the placement step even when the language already has a result.

### Algorithm

- Words come from `app/placement/<target>-<native>.tsv`, about 130 rows in bands that double in rank width from rank 100. It ships in the app because the test runs before the dictionary downloads. Built by `build_placement_words.py`, see [dictionary-pipeline.md](dictionary-pipeline.md) section 10.
- Model: P(known) = 1 / (1 + exp((ln rank - L) / 0.6)), with a 3 percent slip each way. L is a belief over 200 log-spaced steps from rank 20 to 60000, prior centred on the chosen level's starting rank with a spread of 2.0 in ln rank. Each answer is a Bayesian update.
- Next word: random among the 3 unasked words nearest the posterior mean of L.
- Stop at 30 questions; or at 12 or more once the posterior deviation is under 0.35; or after 5 questions with no known word, which gives cutoff 0.

### Output

- Cutoff = exp(mean L - 0.6 * ln(0.6 / 0.4)), about 0.78 * exp(mean L). Below rank 50 it is 0. It is capped at the highest rank in the list.
- Words known on screen = cutoff, rounded to 50 below 1,000 and to 100 above.
- Level comes from that number. There is no C1 or C2, since a yes/no list test cannot separate advanced from near-native.

| Words known | Level |
| --- | --- |
| < 1,500 | A1 |
| 1,500 - 3,999 | A2 |
| 4,000 - 8,999 | B1 |
| >= 9,000 | B2 |

### Decisions

**Show the cutoff, not a vocabulary estimate.** The first version integrated the same curve into a vocabulary size, about 5.6 times the cutoff: a learner at 600 French words saw 2,200 and B1.
- Pro: the shown number is the number the app acts on.
- Con: lower than a vocabulary estimate, so learners may feel under-counted.

**Cutoff at 60 percent known, not 85.** At 85 percent the cutoff was about 0.35 * exp(mean L), and a learner who knew over 600 French words got 309. At 60 percent the same answers give about 680.
- Pro: matches what learners report.
- Con: about 4 in 10 words below the cutoff are unknown, so triage skips some the learner needs. The slider corrects it.

**List ranks must equal dictionary ranks.** The cutoff is a rank applied to the downloaded dictionary. After the French and Spanish rebuilds the list ranks were 20 to 90 percent too high. Restamp after every rebuild that changes teaching ranks.

## Dictionaries

Two are needed, not one.

- **Target language**, for word autocomplete and for definitions in the target language. For French
  that means the French Wiktionary.
- **Native language**, for translations with enough context to choose between senses. The English
  Wiktionary.

## Open questions

1. Desktop layout. The content needs a fraction of a monitor and what the rest of the window is for is
   unresolved.

## Future

- An inactivity timer that notices no interaction for a few minutes and prompts a session, since the
  whole point is the daily habit.
