# valex: the frames each verb takes

`valex-lrec5.lex` tells RASP which subcategorization frames each of 6,397
English verbs takes (no complement, an object, an object and a prepositional
phrase, a clause, ...), with their relative frequencies. RASP's grammar has a
rule for each frame, but its part-of-speech tags say nothing about which verb
takes which, so without this file any verb takes any frame: "She repaired."
and "You did read it something." parse. `prob/patch3-c2s-frames.lsp` can read
the file and refuse an analysis in which a verb takes a frame it lacks. It is
off by default: measured, it rejects more correct sentences than wrong ones,
because a verb without its object is right when a fronted phrase is that
object ("Whom did the committee examine?"), and RASP has no gaps
(`CHANGES.md`, item 15).

The file is taken from **VALEX**, the subcategorization lexicon of Anna
Korhonen, Yuval Krymolowski and Ted Briscoe:

> Korhonen, A., Krymolowski, Y. and Briscoe, T. (2006). A Large
> Subcategorization Lexicon for Natural Language Processing Applications.
> Proceedings of LREC 2006, Genoa. https://aclanthology.org/L06-1337/

VALEX is free software under the GNU General Public License, version 3 or
later (`COPYING`, VALEX's own copy). `valex-lrec5.lex` is part of it and is
under that licence; the rest of sbcl-rasp is under the LGPL and only reads
the file.

## How the file was made

VALEX (https://ilexir.co.uk/valex/index.html, archive `valex.tar`) has five
lexicons. Lexicon 5, `lexicons/lex-lrec5`, is the one its documentation
calls the most accurate for general text: the frames confirmed by the
hand-built ANLT and COMLEX dictionaries and the frequent ones, smoothed with
the frames typical of each verb's semantic class. Each verb is a file
`VERB.lex.bz2`, a list of records with the corpus evidence.

`convert-valex.lisp` keeps each record's verb, frame, classes, relative
frequency and count, in VALEX's own format, which RASP's reader
(`prob/code/vsubcat.lsp`) also takes:

    sbcl --script valex/convert-valex.lisp FOLDER/lexicons/lex-lrec5

run from the rasp directory, with bzcat on the PATH. A record with count 0
is a frame VALEX's smoothing added, not one it saw in its corpus.
