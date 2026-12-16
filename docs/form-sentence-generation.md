# Generated sentences for verb forms

A design record for an LLM pass that writes example sentences for verb forms in forms training. It covers French, Spanish, Portuguese and Italian. Written for developers working on the dictionary pipeline and on forms training.

## Problem

Forms training ends with a missing-word stage. Each verb form gets two rounds, and each round blanks the form inside a different sentence. The dictionary build picks those two sentences once and stores them in the `form_sentences` table. See [grammar-forms.md](grammar-forms.md) for the stage and [sentence-selection.md](sentence-selection.md) for how sentences enter the dictionary.

Every sentence comes from Tatoeba, and Tatoeba does not cover the forms well. Common verbs lack sentences for whole tenses. In French, 27% of the future forms and 23% of the imperfect forms of the 100 most common verbs have no sentence. Rare persons are worse. Vosotros, vous, the preterite and the future are rarely used in Tatoeba.

A form with no sentence falls back to a bare prompt: the headword and the subject pronoun. That still trains the form, but without context.

Spanish has a second problem. A user reported that its sentences are often two or three words long, open with the verb and hold no pronoun. Once the form is blanked, nothing in the sentence says which person it is. Three rules combine to produce this:

1. Spanish, Portuguese and Italian are null-subject languages, so the build marks them as allowed to omit the subject. A sentence with no pronoun then matches every person of the tense.
2. The picker prefers short sentences with a low grammar level, so the shortest pronoun-less sentences win.
3. A sentence round shows no person cue next to the sentence. Only the bare fallback shows the subject.

French has no such rule. A French sentence that opens its clause with the verb and no pronoun is read as a command and not taken. A word before the verb without a pronoun, usually a noun subject, allows only the third person.

## Idea

An LLM writes the sentences that Tatoeba lacks. Each sentence is written for one exact form: a verb, a tense, a person and a number. Each one says its subject, so the learner can tell the person from the sentence alone.

The pass lives in the ikonika-llm repository, next to the other LLM passes. It runs per language. It writes a JSON Lines file that git tracks, keyed by headword, tense, person and number. The dictionary build reads that file.

The build treats a generated sentence like an LLM meaning example:

- It goes into the `sentences` table with no Tatoeba source id, after every Tatoeba id.
- It goes into the sentence tree, so it gets a difficulty level and paths like any other sentence.
- The form picker puts a sentence written for a form first in that form's ranking, so the form always uses it.
- The `form_sentences` table stores the mapping, as it does now.

The app needs no change, since it already reads `form_sentences`. Generated sentences also show up in phrase search and in sentence training, the same as meaning examples do today.

At the same time, Spanish, Portuguese and Italian lose the rule that a sentence with no pronoun matches every person. They follow the French rule instead. The Spanish command check goes with it, since it only exists to patch that rule.

### Pros

- Every form of the chosen verbs gets two sentences.
- Every generated sentence names its subject, so the person can be read from the sentence.
- Removing the rule fixes the Spanish complaint for the Tatoeba sentences that remain.
- The file is tracked in git, so a rebuild needs no LLM calls.

### Cons

- Removing the rule empties the forms that only had pronoun-less sentences, so they need generated ones. In Spanish, the forms of the top 1,000 verbs with two Tatoeba sentences drop from 7,156 to 4,162.
- The dictionaries grow by 5 to 8 MB each for the top 1,000 verbs.

## Stats

### Current dictionaries

Measured from the built dictionaries in `data/built`.

| Language | Tatoeba sentences | All sentences, with meaning examples | Dictionary size |
| --- | --- | --- | --- |
| French | 345,598 | 423,775 | 163 MB |
| Spanish | 241,881 | 313,841 | 136 MB |
| Portuguese | 178,263 | 224,210 | 92 MB |
| Italian | 625,097 | 684,186 | 166 MB |

### Generating for every form

Two sentences for every form a forms training asks. Verbs are taken in teaching rank order. French has four tenses, the other languages five.

| Language | Top 300 verbs | Top 1,000 verbs | Top 2,000 verbs | All verbs |
| --- | --- | --- | --- | --- |
| French | 14,292 | 47,568 | 94,992 | 248,412 |
| Spanish | 18,000 | 59,940 | 119,868 | 276,684 |
| Portuguese | 17,952 | 59,844 | 119,748 | 220,524 |
| Italian | 17,952 | 56,760 | 111,756 | 273,252 |

One request covers about five verb tenses. The top 1,000 verbs need about 800 to 1,000 requests per language.

### Generating only the missing sentences

The pass writes only what Tatoeba does not fill, after the rule is removed. A form with one Tatoeba sentence gets one generated sentence.

| Language | Top 1,000: every form | Top 1,000: missing only | Saved | Top 2,000: missing only |
| --- | --- | --- | --- | --- |
| French | 47,568 | 31,585 | 34% | 74,517 |
| Spanish | 59,940 | 49,860 | 17% | 106,763 |
| Portuguese | 59,844 | 51,111 | 15% | 108,451 |
| Italian | 56,760 | 44,250 | 22% | 95,827 |

Filling only the missing sentences saves a fifth of the work, not half, because most forms have no sentence at all. For the top 1,000 Spanish verbs, 24,052 of 29,970 forms have none once the rule is removed.

Removing the rule costs the three null-subject languages part of their coverage:

| Language | Top 1,000 forms with two sentences, rule kept | Rule removed |
| --- | --- | --- |
| Spanish | 7,156 | 4,162 |
| Portuguese | 4,551 | 3,559 |
| Italian | 8,249 | 5,305 |

These counts come from a simulation that runs the build's form rules over every sentence of the built dictionaries. It skips the tagger check, which stops a word like "para" being read as a form of "parar". The real counts of covered forms are therefore a few percent lower, and the generation counts a few percent higher.

### Size

Each generated sentence costs about:

- 57 bytes for its `sentences` row, since generated sentences and their translations are short;
- 41 to 66 bytes in the sentence tree, measured per language from the current trees;
- 35 bytes for its `form_sentences` row.

That is 133 bytes per sentence in Italian and 158 in French.

| Language | Top 1,000: every form | Top 1,000: missing only | Top 2,000: missing only |
| --- | --- | --- | --- |
| French | +7.5 MB | +5.0 MB | +11.8 MB |
| Spanish | +9.4 MB | +7.8 MB | +16.7 MB |
| Portuguese | +8.9 MB | +7.6 MB | +16.1 MB |
| Italian | +7.6 MB | +5.9 MB | +12.7 MB |

The sizes are for the uncompressed database. They are upper bounds, because a generated row replaces a `form_sentences` row in some forms instead of adding one.

## Plan

### ikonika-llm

1. Add `generate_form_sentences.py`. It takes the language, the backend (Claude or ChatGPT), the model and the reasoning level, like the other passes. It reads the verb forms from `<lang>/<lang>-dictionary.db`, which is already in the repository. `--verbs` sets the cutoff, 1,000 by default. `--gaps` limits it to the forms a file lists, with the number of sentences each still needs.
2. Generalise the shared pass runner. It used to key an item by headword, part of speech and gender, and size a batch by translation count. The new pass keys an item by verb form and sizes a batch by sentence count: 30 forms and 60 sentences per request, five verb tenses.
3. Write the prompt. Each sentence holds the exact form, names its subject right before it with a pronoun, or a noun for the third person, uses common words, runs 4 to 10 words and comes with an English translation.
4. Validate each answer with the build's own form rules. Hard checks: the form appears exactly once, a pronoun of another person is not its subject, the first and second person have their pronoun, the third person has a subject word in its clause, a simple tense does not follow an auxiliary, the sentence has 3 to 14 words and at most 80 characters, no sentence repeats, and a translation is present. A sentence under 4 words is flagged and sent once more.
5. Write `<lang>/<lang>-dictionary.db.form-sentences.jsonl` and add a `*.form-sentences.jsonl` pattern to `.gitattributes`, so it goes through LFS like the other artifacts.

### FrenchTrainer

1. Remove the rule that lets a pronoun-less sentence match every person in Spanish, Portuguese and Italian, together with the command check that only patches it.
2. Have the build write the list of forms still missing sentences, for the pass to read. The pass cannot work it out alone, because the sentence tree is built in this repository.
3. Append the generated sentences in the sentence tree step, the way meaning examples are appended. Drop a generated sentence whose text matches a Tatoeba sentence.
4. Rank a sentence written for a form first in that form's ranking.
5. Document the step in [dictionary-pipeline.md](dictionary-pipeline.md) and update [sentence-selection.md](sentence-selection.md).

### Open decisions

- The verb cutoff: the top 1,000 or the top 2,000 verbs.
- Every form or the missing sentences only. The numbers above favour the missing sentences, unless generated sentences turn out better than the remaining Tatoeba ones.

## Progress

| Step | State |
| --- | --- |
| Root cause of the Spanish sentences | Done |
| Storage design: `sentences`, the tree and `form_sentences` | Agreed |
| Sentence, size and coverage counts | Done |
| Coverage with the rule removed | Measured by simulation |
| Verb cutoff | Open |
| ikonika-llm pass, prompt and artifact | Done. One trial request each in Spanish and French through ChatGPT: 30 of 30 forms accepted. |
| Rule removal in FrenchTrainer | Not started |
| Build integration and ranking | Portuguese done: `build_sentence_tree.py --generated` appends the artifact and the picker ranks a sentence written for a form first. 29,497 of 29,922 sentences pass the tree, and 28,378 are locked to their form. French, Spanish and Italian builds pass their artifacts too; their dictionaries are not rebuilt yet. |
| Pipeline docs | Not started |
