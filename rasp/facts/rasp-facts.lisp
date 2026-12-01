;;;; rasp-facts.lisp -- RASP's analyses as facts for qprolog.
;;;;
;;;; RASP (scripts/rasp.sh -p "-o gt -n K") writes, for each sentence, a
;;;; line with its words, the number of complete analyses (0: rejected) and
;;;; their scores, then, for each analysis, its tree ("tree-rasp: N") and
;;;; its grammatical relations ("gr-list: N").  This turns that output into
;;;; facts that qprolog (../qprolog) loads, so that Prolog rules can reason
;;;; about the analyses (the gap grammar):
;;;;
;;;;   (<- (sentence S WORDS PARSES))        S: the sentence, from 1
;;;;   (<- (word S I "form"))                I: the word's place, from 0
;;;;   (<- (score S A -7.755))               A: the analysis, from 1
;;;;   (<- (node S A N "rule" P K FROM TO))  a node of the tree: N its number,
;;;;                                         P its parent (0 at the root), K
;;;;                                         its place among P's daughters,
;;;;                                         FROM-TO the words it covers
;;;;   (<- (leaf S A N P K I "lemma" "TAG")) a word in the tree: RASP's
;;;;                                         lemma:I_TAG ("tool+s:1_NN2")
;;;;   (<- (atom S A N P K "text"))          a leaf that is not lemma:I_TAG
;;;;   (<- (gr S A K "relation" ARGS))       a relation, K its place in the
;;;;                                         list; ARGS a list of (w I "lemma"
;;;;                                         "TAG") and (lit "text")
;;;;
;;;; Text is kept in strings (forms, lemmas, tags, rule and relation names),
;;;; so nothing is lost or changed; numbers come first, where qprolog indexes.
;;;; Tags and lemmas belong to the leaves, not to the words: with several
;;;; tags a word (rasp.sh's default), two analyses may read it differently.
;;;;
;;;;   sbcl --script facts/rasp-facts.lisp < rasp-output > facts.lisp
;;;;
;;;; facts/check-facts.lisp tests it (make check).

(defpackage #:rasp-facts
  (:use #:common-lisp)
  (:export #:read-rasp-output #:write-facts #:leaf-parts))
(in-package #:rasp-facts)

(declaim (optimize (safety 3) (debug 2) (speed 0)))

;;; Reading RASP's output

(defpackage #:rasp-facts-atoms (:use))   ; where RASP's atoms are read

(defun rasp-readtable ()
  (let ((rt (copy-readtable nil)))
    (setf (readtable-case rt) :preserve)
    rt))

(declaim (ftype (function (t) string) atom-text))
(defun atom-text (x)
  "The text of an atom of RASP's output: a symbol's name, a number as written."
  (etypecase x
    (symbol (symbol-name x))
    (number (let ((*read-default-float-format* 'single-float)) (princ-to-string x)))
    (string x)))

(declaim (ftype (function (string) list) read-rasp-output))
(defun read-rasp-output (text)
  "The sentences of TEXT, RASP's output: each a list
(words parses scores analyses), WORDS a list of strings, SCORES a list of
numbers, ANALYSES a list of (tree grs) in order, TREE a Lisp tree of atoms."
  (let ((*readtable* (rasp-readtable))
        (*package* (find-package '#:rasp-facts-atoms))
        (*read-eval* nil)
        (*read-default-float-format* 'single-float)
        (sentences '()) (current nil) (mode nil) (n (length text)) (i 0))
    (labels ((skip-blanks ()
               (loop while (and (< i n) (member (char text i) '(#\Space #\Tab #\Newline #\Return)))
                     do (incf i)))
             (line-end (from) (or (position #\Newline text :start from) n))
             (read-at ()
               (multiple-value-bind (datum end) (read-from-string text t nil :start i)
                 (setf i end)
                 datum))
             (finish ()
               (when current
                 (setf (fourth current) (nreverse (mapcar (lambda (a) (list (first a) (reverse (second a))))
                                                          (fourth current))))
                 (push current sentences)
                 (setf current nil))))
      (loop
        (skip-blanks)
        (when (>= i n) (return))
        (let ((le (line-end i)))
          (cond
            ;; tree-rasp: K, then the tree
            ((and (<= (+ i 10) n) (string= "tree-rasp:" text :start2 i :end2 (+ i 10)))
             (setf i (+ i 10))
             (read-at)
             (skip-blanks)
             (push (list (read-at) '()) (fourth current))
             (setf mode :tree))
            ;; gr-list: K, then the relations, one a line
            ((and (<= (+ i 8) n) (string= "gr-list:" text :start2 i :end2 (+ i 8)))
             (setf i (+ i 8))
             (read-at)
             (setf mode :grs))
            ;; (words) N ; (scores): a new sentence
            ((and (char= (char text i) #\()
                  (let ((semi (search " ; " text :start2 i :end2 le)))
                    (and semi
                         (let ((close (position #\) text :end semi :from-end t)))
                           (and close
                                (every (lambda (c) (or (digit-char-p c) (char= c #\Space)))
                                       (subseq text (1+ close) semi)))))))
             (finish)
             (let* ((semi (search " ; " text :start2 i :end2 le))
                    (close (position #\) text :end semi :from-end t))
                    (words (read-from-string text t nil :start i :end (1+ close)))
                    (parses (parse-integer text :start (1+ close) :end semi))
                    (scores (read-from-string text t nil :start (+ semi 3) :end le)))
               (setf current (list (mapcar #'atom-text words) parses scores '())
                     i le mode nil)))
            ;; a relation
            ((and (eq mode :grs) (char= (char text i) #\())
             (let ((gr (read-at)))
               (push gr (second (first (fourth current))))))
            (t (error "rasp-facts: unexpected text at ~D: ~S" i (subseq text i (min n (+ i 60))))))))
      (finish))
    (nreverse sentences)))

;;; Leaves: lemma:I_TAG

(declaim (ftype (function (string) (or null list)) leaf-parts))
(defun leaf-parts (name)
  "(i lemma tag) of RASP's leaf NAME, lemma:I_TAG, or NIL."
  (let* ((us (position #\_ name :from-end t))
         (colon (and us (position #\: name :end us :from-end t))))
    (when (and colon (> us (1+ colon))
               (every #'digit-char-p (subseq name (1+ colon) us)))
      (list (parse-integer name :start (1+ colon) :end us)
            (subseq name 0 colon)
            (subseq name (1+ us))))))

;;; Writing the facts

(declaim (ftype (function (t stream) t) write-fact))
(defun write-fact (fact out)
  (let ((*print-case* :downcase) (*print-pretty* nil) (*print-readably* nil)
        (*package* (find-package '#:rasp-facts)))
    (format out "(<- ~S)~%" fact)))

(declaim (ftype (function (t) list) leaf-range))
(defun leaf-range (tree)
  "(from . to) of the word places under TREE, or NIL."
  (if (consp tree)
      (let ((from nil) (to nil))
        (dolist (d (cdr tree))
          (let ((r (leaf-range d)))
            (when r
              (setf from (if from (min from (car r)) (car r))
                    to (if to (max to (cdr r)) (cdr r))))))
        (and from (cons from to)))
      (let ((p (leaf-parts (atom-text tree))))
        (and p (cons (first p) (1+ (first p)))))))

(declaim (ftype (function (fixnum list stream) t) write-facts))
(defun write-facts (s sentence out)
  "The facts of SENTENCE, number S, on OUT."
  (destructuring-bind (words parses scores analyses) sentence
    (write-fact `(sentence ,s ,(length words) ,parses) out)
    (loop for w in words for i from 0 do (write-fact `(word ,s ,i ,w) out))
    (loop for score in scores for a from 1 do (write-fact `(score ,s ,a ,score) out))
    (loop for (tree grs) in analyses
          for a from 1
          do (let ((counter 0))
               (labels ((walk (x parent k)
                          (let ((id (incf counter)))
                            (if (consp x)
                                (let ((r (or (leaf-range x) (cons 0 0))))
                                  (write-fact `(node ,s ,a ,id ,(atom-text (car x)) ,parent ,k ,(car r) ,(cdr r)) out)
                                  (loop for d in (cdr x) for j from 1 do (walk d id j)))
                                (let* ((text (atom-text x)) (p (leaf-parts text)))
                                  (if p
                                      (write-fact `(leaf ,s ,a ,id ,parent ,k ,(first p) ,(second p) ,(third p)) out)
                                      (write-fact `(atom ,s ,a ,id ,parent ,k ,text) out)))))))
                 (walk tree 0 1)))
             (loop for gr in grs
                   for k from 1
                   do (write-fact
                       `(gr ,s ,a ,k ,(atom-text (car gr))
                            ,(mapcar (lambda (x)
                                       (let* ((text (atom-text x)) (p (leaf-parts text)))
                                         (if p (list 'w (first p) (second p) (third p)) (list 'lit text))))
                                     (cdr gr)))
                       out)))))

;;; Run as a script: RASP's output on standard input, the facts on standard
;;; output.  A program that loads this file as a library sets
;;; cl-user::*rasp-facts-library* first (facts/check-facts.lisp).

(defvar cl-user::*rasp-facts-library* nil)

(unless cl-user::*rasp-facts-library*
  (let* ((in (sb-sys:make-fd-stream 0 :input t :external-format :latin-1 :buffering :full))
         (out (sb-sys:make-fd-stream 1 :output t :external-format :latin-1 :buffering :full))
         (text (with-output-to-string (s)
                 (loop for line = (read-line in nil nil) while line do (write-line line s)))))
    (format out ";;; RASP's analyses as qprolog facts (rasp/facts/rasp-facts.lisp)~%")
    (loop for sentence in (read-rasp-output text)
          for s from 1
          do (write-facts s sentence out))
    (finish-output out)
    (sb-ext:exit :code 0)))
