# Changes from RASP 3.3a

sbcl-rasp starts from the open-source release RASP 3.3a (December 2020, LGPL;
its README is kept as `README.rasp-3.3a`). Every change to the original files is
in `docs/changes-from-rasp-3.3a.patch`. `make check` runs the tests described in
`README.md`.

## 2026-10-11, the port to SBCL

0. The parser ran only on Clozure Common Lisp for Intel processors. A build
   script (`gde/build-sbcl.lisp`) and small changes in `scripts/rasp_parse.sh`,
   `prob/code/tools.lsp`, `extract-grs.lsp` and `xml-output.lsp` make it build
   and run on SBCL, so it runs natively on Apple Silicon. On the 560 DepBank
   sentences the SBCL parser gives exactly the analyses of the original
   (`tests/parc560-not-ne-ccl-t0.out`, made with Clozure CL 1.12).

## 2026-10-13 (Claude), first repairs

Results on Linux (SBCL 2.2.9), same sources:

| | RASP 3.3a | sbcl-rasp |
|---|---|---|
| codex-correct (81) parsed | 68 | 81 |
| known-bad (30) rejected | 17 | 17 (the same 17) |
| DepBank 560, parser only | = oracle | = oracle (0 differing lines) |
| the original README, sentences parsed | 17/84 | 24/84 |

1. **Tokeniser: numbers were split into digits.** `tokenise/token.flex`. "1990"
   became "1 9 9 0", "76" became "7 6", "C2S-Scale" became "C 2S-Scale", DOIs
   became strings of digits. Cause: the trailing-context rule
   `{alphanum}/{leftbracket}{alphanum}` is compiled by flex 2.6 so that it
   matches a single digit. Parenthesising the definitions restores the intended
   rule ("word(" before a bracket). Contractions, possessives, `f(x)`,
   decimals and thousands are unchanged. The CCL oracle shows the same split
   ("2020" → "2 0 2 0"), so the fault was in the original build, not the port.
   Fixes s020 s030 (with 2).
2. **Several tags per word by default.** `scripts/rasp.sh`: the existing `-m`
   mode (tagger passes all plausible tags to the parser) is now the default;
   `-1` gives the old single-tag mode. Fixes verbs tagged as plural nouns
   ("notes", "lists", "points", "groups", "accounts") and "that" read as a
   conjunction: s008 s010 s016 s018 s050 s057 s088.
3. **Lexicon additions.** `tag/auxiliary_files/c2s-additions.lex`, merged with
   the untouched `seclarge.lex` into `seclarge-c2s.lex` by `make-c2s-lex.sh`
   (rerun after editing the additions). Verb readings of "benchmark" and
   "reuse" (both were unknown words, tagged as nouns); "CINEMA-OT" as a proper
   noun (was guessed as an adjective). Fixes s049 s062 s086.
4. **Sentence splitter: DOIs were cut.** `sentence/sentence.flex`. A full stop
   followed directly by a digit, with no space, started a new sentence
   ("10.1016/j.scib.2026..." was cut before "2026"). Now a full stop without a
   following space ends a sentence only before a capital. Abbreviations,
   decimals and "ended.Next" are unchanged. Fixes s024.

## 2026-10-13 (Claude), rejecting wrong sentences

| | RASP 3.3a | sbcl-rasp |
|---|---|---|
| codex-correct (81) parsed | 68 | 81 |
| constructed-correct (11) parsed | 11 | 11 |
| known-bad (27) rejected | 17 | 25 |
| DepBank 560, parser only | = oracle | = oracle (0 differing lines) |

5. **Run-time patches were never loaded under SBCL.** `scripts/rasp_parse.sh`
   loads `prob/patch*.lsp`, but builds the file pattern with
   `(make-pathname :name "patch*")`, which SBCL reads as a literal name, and
   passes a relative directory that the parser image cannot resolve. Now the
   pattern is the string `"patch*.lsp"` and the RASP directory is absolute.
   (The distribution's `patch1.lsp` is empty, so earlier outputs are unaffected.)
6. **Word constraints.** `prob/patch2-c2s.lsp` (new; loaded at run time, no
   rebuild needed). The grammar sees only tags, so it cannot tell "for for"
   from "from under". The patch looks at the words and, when a sentence breaks
   a constraint, discards the full parses, so RASP reports its partial
   analysis (0 parses):
   - the same function word twice in a row ("for for", "of of", "a a", "to to",
     "than than", "into into", "alongside alongside"); words that can end a
     phrasal verb ("on on Monday", "in in pairs") and words with correct
     doubles ("that that", "had had", "her her") are not in the list;
   - a lowercase function word that the tagger could only read as a proper
     noun ("an" in "an of antigen presentation", read as the name "An").
   Fixes b03 b08 b12 b18 b22 b25 b27 b29.
7. **Test sets corrected.** b11 "it cites.", b24 "at each.", b28 "and
   discusses." are grammatical (intransitive verbs, "each" as a pronoun); they
   were wrongly put in known-bad and now sit in `constructed-correct.txt`
   (g09-g11), with eight correct sentences that resemble the errors
   ("That that is fine.", "The light went on on Monday.", ...).

## 2026-10-14 (Claude), a self-contained build

8. **No Berkeley DB.** The tagger linked Berkeley DB only for an optional
   binary dictionary (option `-v`) that `rasp.sh` never uses. `tag/src/nodb.c`
   replaces the library; asking for `-v` now stops with a message.
9. **flex is bundled.** `third_party/flex-2.6.4.tar.gz` (the official release,
   SHA-256 e87aae032bf07c26f85ac0ed3250998c37621d95f8bd748b31f15b33c45ee995) is
   built once by `make`; the sentence splitter, tokeniser and morphological
   analyser are always generated from their `.flex`/`.lex` sources by that
   version. The original shipped `morph/morpha.yy.c` made by flex 2.5.4 with
   enlarged tables; flex 2.6.4 needs option `-Ca` for `morpha.lex` (over 32,000
   NFA states). The regenerated `morpha` gives identical output on all 66,683
   word/tag pairs of the tagger's dictionary.
10. **Tests in Lisp.** `tests/check.lisp` (run by `make check`) replaces the
    Python scripts used before; the build and the tests need only SBCL, a C
    compiler and make.

## 2026-11-29 (Claude), "what to do" and ".pdf."

Found by checking a paper with Chezweb's grammar checker: two sentences of a
quotation from John McCarthy were rejected.

| | before | after |
|---|---|---|
| codex-correct (81) parsed | 81 | 81 |
| constructed-correct parsed | 11/11 | 17/17 |
| known-bad rejected | 25/27 | 28/30 (3 new, the same 2 open) |
| DepBank 560, parser only | = oracle | 555 = oracle; 5 changed, all for the better |

11. **Main verb "do" without its object.** `scripts/rasp_parse.sh`. The
    grammar has no gaps: "what you made" parses because "make" can also be
    intransitive (`V1/v`). Main verb "do" (tags VD0, VDD, VDN, ...) has only
    `V1/do_gap-r` for that, and `rasp_parse.sh` disabled it with the elliptical
    rules, so "what to do", "What did you do?", "I know what you did.", "This
    is what they do." and "Tell me what to do." were all rejected, among them
    McCarthy's "It would decide what to do by deducing a conclusion that it
    should perform a certain act." and "Performing the act would create a new
    situation, and it would again decide what to do." The rule is now
    enabled. On DepBank it changes 5 of the 560 sentences, listed in
    `tests/parc560-changed.txt`: 3 that RASP 3.3a rejected now parse (304
    "This is something P&G would do with or without Kao", 448 "utilities,
    which often do well", 542 "research that would be done in Canada"), and 2
    still rejected get better fragments ("do" with its auxiliary "will").
    The other 555 analyses are unchanged. Sentences that RASP 3.3a already
    accepted wrongly ("He did do do it.") are still accepted; "They do the.",
    "We decided what to do the." and "It would do the of act." are still
    rejected (b31-b33).
12. **Sentence splitter: "file.pdf." did not end a sentence.**
    `sentence/sentence.flex`. A run of lowercase consonants followed by a
    full stop is an abbreviation ("pp."), so in "...circumscription.pdf. We
    accessed it" the final "pdf." was read as one, and the sentence went on;
    "notes.txt. Read it." too. After a full stop inside a word (no blank, no
    capital) the splitter now stays inside the word, where abbreviations do
    not apply. The output is unchanged on `sentence/sentence.test`, the test
    sets, `README.rasp-3.3a` and this file. `tok()` is now `void`: it never returned
    a value, and clang warned about it (`-Wreturn-type`).
13. **Test 3 allows recorded changes.** `tests/check.lisp` compares DepBank
    sentence by sentence: those listed in `tests/parc560-changed.txt` must
    give the analyses in `tests/parc560-c2s.out`, all others those of RASP
    3.3a. A grammar change that alters other sentences still fails.

## 2026-11-29 (Claude), measuring gaps

RASP's grammar has no gap feature: nothing marks the place a fronted phrase
came from ("What did you read _?"), and a verb after it is analyzed as if it
had no object. So RASP cannot tell "What did you read?" from "What did you
read it?". Before any change to that, a measurement:

14. **tests/gaps.lisp** (`make check-gaps`, a report, not part of `make
    check`). `tests/gap-correct.txt` has 126 correct sentences with gaps, in
    19 constructions: wh-questions (object, subject, a preposition left at
    the end, a preposition moved with the phrase, adverbs, the verbs "do"
    and "have"), embedded questions, "what to do", relative clauses (object,
    subject, preposition, pied-piped), gaps across clauses, clefts, free
    relatives, "easy to read", "a pen to write with", comparatives and
    topics. `tests/gap-bad.txt` has 121 wrong ones: mostly the same
    sentences with the gap filled ("What did you read it?", "The book that I
    read it was long."), with the id of the correct one, plus islands
    ("What did you meet the man who repaired?"), "that" before a subject gap
    ("Who did she say that left?") and verbs left without their object
    ("She repaired."). Verbs that can take an object and a description
    ("make it red") are avoided in the wrong sentences: "What did you make
    it?" can be correct.

    The first run (`tests/gap-baseline.sexp`): 108 of the 126 correct
    sentences accepted, 14 of the 121 wrong ones rejected. The rejections
    are accidents: they are sentences RASP cannot analyze even when correct.
    13 of the 18 correct sentences rejected end in a preposition ("Who did
    you talk to?", "The man you spoke to is my uncle."): RASP accepts that
    only after the verbs it knows as phrasal ("look at", "argue about").
    The others: main verb "have" without its object ("What do you have?":
    V1/have_gap-r is disabled, as V1/do_gap-r was), "They asked who to
    invite.", "Show me what to look at.", a relative clause without "that"
    ("The paper the reviewers rejected was mine.") and "It was in Paris
    that they met."

## 2026-11-29 (Claude), the frames verbs take: VALEX

RASP's grammar names the frames a verb can take (VSUBCAT: NONE, NP, NP_PP,
...) and has a rule for each, but its tags say nothing about which verb takes
which, so any verb takes any frame ("She repaired.", "You did read it
something."). Its frame dictionary, `prob/data/A1-short` (473 verbs), only
ranks analyses, and only with the option -s.

15. **valex/**: VALEX (Korhonen, Krymolowski and Briscoe, LREC 2006; GNU
    GPL, version 3 or later, `valex/COPYING`), the frames of 6,397 verbs.
    `valex/convert-valex.lisp` keeps verb, frame, classes, relative frequency
    and count from its lexicon 5 in `valex/valex-lrec5.lex` (44,484 frames,
    4.5 MB), in the format RASP's reader takes. VALEX names its frames as
    RASP does; A1-short is an extract of it.

    **prob/patch3-c2s-frames.lsp**: a constraint from it, **off by default**
    (`RASP_FRAME_MODE`): with it off, `make check` and `make check-gaps` give
    exactly the earlier results. Measured (DepBank: sentences with a full
    parse, of 445; gaps: correct accepted of 126, wrong rejected of 121):

        (mode                           depbank gap-correct gap-bad)
        (off                            445     108         14)
        (all frames >= 1%, smoothed     422     105         15)
        (all frames >= 7%, smoothed     414     102         17)
        (all frames >= 1%, attested     406     100         17)
        (no-complement                  440     102         15)
        (participle                     445     107         14)

    - *all*: RASP's best analyses of correct sentences often use odd frames
      ("know of anyone", "called the State Department for a briefing" with
      two objects); refused, nothing complete is left.
    - *no-complement* refuses only a verb without a complement that VALEX
      never saw without one. It catches "The committee examined." but
      rejects correct gaps: in "Whom did the committee examine?" the verb
      has no object after it, and RASP, having no gaps, cannot see that
      "whom" is that object. A frame constraint needs the gaps.
    - *participle*: a clause whose verb is a bare past participle ("He taken
      the book."); RASP's grammar allows it (VVN is finite there), and the
      other modes need it, since a refused past tense came back as a
      passive participle. It costs no DepBank sentence but loses "Who did
      they report that the police arrested?".
    - VALEX's counts have the same blind spot: "repair" without an object
      1,074 times in its corpus, which RASP parsed; "the car he repaired"
      is read so.

## 2026-11-29 (Claude), RASP's analyses as Prolog facts

The first step towards a gap grammar in Prolog: qprolog (`../qprolog`, Prolog
in SBCL) reasons about RASP's analyses, so they must reach it whole.

16. **facts/rasp-facts.lisp** reads RASP's output (`-o gt -n K`: words,
    parse count, scores, and for each analysis its tree and grammatical
    relations) and writes qprolog facts: `(sentence S WORDS PARSES)`, `(word
    S I "form")`, `(score S A X)`, `(node S A N "rule" PARENT K FROM TO)`,
    `(leaf S A N PARENT K I "lemma" "TAG")`, `(atom S A N PARENT K "text")`,
    `(gr S A K "relation" ARGS)`. Text stays in strings; numbers come first,
    where qprolog indexes; lemma and tag belong to each analysis's leaves,
    since with several tags a word two analyses may read it differently.
    RASP's relations already link a fronted phrase to its verb: "What did
    you read?" has (obj read what), "What did you read it?" (obj read what)
    and (dobj read it) besides.

    **facts/check-facts.lisp** (in `make check`), on DepBank's 560 sentences,
    the sentences of `tests/*.txt` and `facts/difficult.txt` (quotes, |, \,
    apostrophes, numbers, Greek, a rejected sentence), five analyses each:
    1. the round trip: RASP's output rebuilt from the facts alone, compared
       token by token with RASP's own read by a separate tokenizer: identical
       for all 945 sentences (244,474 facts);
    2. the invariants, `facts/invariants.lisp`, in qprolog: words numbered
       without holes, one root an analysis, parents that exist, daughters'
       places 1, 2, ..., spans that are their daughters', one leaf a word,
       relations that name leaves. All 14 hold; five faults put in by hand
       (a leaf moved, a node removed, a place skipped, a relation word
       changed, a word removed) were each caught. qprolog indexes the first
       argument only, so the test first asserts facts keyed by sentence,
       analysis and node.

    qprolog compiled every fact into machine code on its first call, some
    6.5 ms a fact: the 9,295 facts of the gap sentences took 60 s, a long
    sentence's analyses seconds. qprolog now searches a table of facts
    instead (`src/runtime.lisp`, fact tables): 8 ms; DepBank's 192,442 facts
    load in under a second, VALEX's 44,484 frames in 112 ms. Its 109 tests
    (now 120) pass, and its 15 benchmark programs give the same answers in
    the same times. A first-argument index bug went with it (a clause whose
    first argument is a variable was missed by an indexed call).

    `valex/valex-lrec5.lex` is now written one record a line (the pretty
    printer broke long lists); its content is the same.

## Open

- **b13** "ST-ConMa directly a Pythia model trained through the work." (no
  finite verb) is accepted: "directly a Pythia model" is read as an apposition
  to the name, and "trained" as a finite verb. Needs a grammar change
  (`prob/data/tsg15`, rule NP/n1-name_np-r) checked against DepBank.
- **b19** "without a." is accepted with "a" as the letter a (tag ZZ1), which
  is grammatical in principle. Decide whether a sentence-final letter after a
  preposition should be flagged.
- "CINEMA-OT" was added by hand. If more all-capital hyphenated names appear,
  replace the entry with a general rule for unknown words.
- Sentence-initial "Prognostic" in "Prognostic image biomarkers provide ..." is
  tagged as a proper noun (NP1); "Image" in "Image biomarkers that predict
  patient outcomes provide ..." is read as an imperative verb, so "patient
  outcomes" becomes the subject of "provide". Found 2026-10-14 (canonical-form
  example in the paper).
