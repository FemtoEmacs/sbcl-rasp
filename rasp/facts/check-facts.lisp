;;;; check-facts.lisp -- tests of rasp-facts.lisp, RASP's analyses as qprolog facts.
;;;;
;;;; Run from the rasp directory, after make:   sbcl --script facts/check-facts.lisp
;;;; (make check runs it).  For each corpus -- DepBank's 560 sentences, the
;;;; sentences of tests/*.txt, and facts/difficult.txt -- RASP gives up to
;;;; five analyses a sentence (-o gt -n 5), and:
;;;;
;;;;  1. the round trip: RASP's output is rebuilt from the facts alone and
;;;;     compared, token by token, with RASP's own output read by a separate
;;;;     tokenizer (parentheses, atoms without their |bars|, numbers by
;;;;     value): nothing may be lost, added or changed;
;;;;  2. the invariants: qprolog (../qprolog) loads the facts and the clauses
;;;;     of facts/invariants.lisp, and no bad-... predicate may have a
;;;;     solution; the time each corpus takes to load is reported, and the
;;;;     time VALEX's frames (valex/valex-lrec5.lex) take as facts.
;;;;
;;;; The exit code is 0 when all pass, 1 otherwise.

(defvar cl-user::*rasp-facts-library* t)

(defpackage #:rasp-facts-check (:use #:common-lisp))
(in-package #:rasp-facts-check)

(declaim (optimize (safety 3) (debug 2) (speed 0)))

(defparameter *root*
  (truename (merge-pathnames "../" (make-pathname :name nil :type nil :defaults *load-truename*)))
  "The rasp directory.")

(declaim (ftype (function (string) pathname) path))
(defun path (relative) (merge-pathnames relative *root*))

(load (path "facts/rasp-facts.lisp"))

;;; qprolog, quietly
(let ((*standard-output* (make-broadcast-stream)) (*error-output* (make-broadcast-stream)))
  (load (path "../qprolog/load.lisp")))

(defparameter *work*
  (let ((dir (format nil "~Abin/facts-check/" (namestring *root*))))
    (ensure-directories-exist dir)
    dir)
  "Where the outputs and the facts go.")

;;; Running RASP

(declaim (ftype (function (string list pathname) string) run-rasp))
(defun run-rasp (script args input)
  "RASP's output for INPUT, with process failures reported as failures."
  (let ((process (sb-ext:run-program
                  (or (sb-ext:posix-getenv "RASP_TEST_SHELL") "/bin/sh")
                  (cons (namestring (path script)) args)
                  :input input :output :stream :error t :wait nil
                  :environment (cons "RASP_LISP=sbcl" (sb-ext:posix-environ))
                  :external-format :latin-1)))
    (unwind-protect
         (let ((text (with-output-to-string (out)
                       (with-open-stream (in (sb-ext:process-output process))
                         (let ((buffer (make-string 65536)))
                           (loop for n = (read-sequence buffer in)
                                 while (plusp n)
                                 do (write-sequence buffer out :end n)))))))
           (sb-ext:process-wait process)
           (unless (eql (sb-ext:process-exit-code process) 0)
             (error "RASP failed for ~A (status ~A)" input (sb-ext:process-exit-code process)))
           text)
      (sb-ext:process-close process))))

(declaim (ftype (function (string) pathname) sentences-file))
(defun sentences-file (name)
  "The sentences of tests/NAME (id<TAB>sentence), one a line, in a file of their own."
  (let ((out-path (merge-pathnames (concatenate 'string name ".lines") *work*)))
    (with-open-file (in (path (concatenate 'string "tests/" name)) :external-format :utf-8)
      (with-open-file (out out-path :direction :output :if-exists :supersede :external-format :utf-8)
        (loop for line = (read-line in nil nil)
              while line
              for tab = (position #\Tab line)
              when tab do (write-line (subseq line (1+ tab)) out))))
    out-path))

;;; Test 1: the round trip

(declaim (ftype (function (string) list) tokens))
(defun tokens (text)
  "The tokens of RASP's output TEXT: :open, :close, :semi, or an atom's text;
a number is read, so that -7.755 and -7.7550 are one token."
  (let ((n (length text)) (i 0) (out '()))
    (flet ((delimiter-p (c) (member c '(#\Space #\Tab #\Newline #\Return #\( #\) #\;))))
      (loop
        (loop while (and (< i n) (member (char text i) '(#\Space #\Tab #\Newline #\Return))) do (incf i))
        (when (>= i n) (return (nreverse out)))
        (let ((c (char text i)))
          (cond ((char= c #\() (push :open out) (incf i))
                ((char= c #\)) (push :close out) (incf i))
                ((char= c #\;) (push :semi out) (incf i))
                (t
                 (let ((name (make-string-output-stream)))
                   (loop while (and (< i n) (not (delimiter-p (char text i))))
                         do (let ((ch (char text i)))
                              (cond ((char= ch #\\) (write-char (char text (1+ i)) name) (incf i 2))
                                    ((char= ch #\|)
                                     (incf i)
                                     (loop until (char= (char text i) #\|)
                                           do (when (char= (char text i) #\\) (incf i))
                                              (write-char (char text i) name)
                                              (incf i))
                                     (incf i))
                                    (t (write-char ch name) (incf i)))))
                   (let* ((s (get-output-stream-string name))
                          (num (and (plusp (length s))
                                    (or (digit-char-p (char s 0)) (member (char s 0) '(#\- #\+ #\.)))
                                    (let ((*read-eval* nil) (*read-default-float-format* 'single-float))
                                      (ignore-errors (let ((x (read-from-string s))) (and (numberp x) x)))))))
                     (push (or num s) out))))))))))

(declaim (ftype (function (string) string) bars))
(defun bars (text)
  "TEXT as a |barred| atom."
  (with-output-to-string (out)
    (write-char #\| out)
    (loop for c across text do (when (member c '(#\| #\\)) (write-char #\\ out)) (write-char c out))
    (write-char #\| out)))

(declaim (ftype (function (list) string) rebuild))
(defun rebuild (facts)
  "RASP's output, rebuilt from FACTS (the forms (<- (...)) of rasp-facts.lisp) alone."
  (let ((by-sentence (make-hash-table)))
    (dolist (f facts)
      (let ((fact (second f)))
        (push fact (gethash (second fact) by-sentence))))
    (with-output-to-string (out)
      (loop for s in (sort (loop for k being the hash-keys of by-sentence collect k) #'<)
            for fs = (reverse (gethash s by-sentence))
            do (flet ((of (kind) (remove-if-not (lambda (x) (string= (symbol-name (car x)) kind)) fs)))
                 (let* ((sentence (first (of "SENTENCE")))
                        (words (sort (of "WORD") #'< :key #'third))
                        (scores (sort (of "SCORE") #'< :key #'third))
                        (nodes (of "NODE")) (leaves (of "LEAF")) (atoms (of "ATOM")) (grs (of "GR"))
                        (analyses (sort (remove-duplicates (mapcar #'third (append nodes leaves atoms))) #'<)))
                   (format out "(~{~A~^ ~}) ~D ; (~{~A~^ ~})~%"
                           (mapcar (lambda (w) (bars (fourth w))) words) (fourth sentence)
                           (mapcar #'fourth scores))
                   (dolist (a analyses)
                     (labels ((node-p (x) (string= (symbol-name (car x)) "NODE"))
                              ;; (node S A N "rule" P K FROM TO), (leaf S A N P K I "lemma" "TAG"),
                              ;; (atom S A N P K "text"): the parent and the place
                              (parent-of (x) (if (node-p x) (sixth x) (fifth x)))
                              (place-of (x) (if (node-p x) (seventh x) (sixth x)))
                              (daughters (p)
                                (sort (remove-if-not (lambda (x) (and (= (third x) a) (= (parent-of x) p)))
                                                     (append nodes leaves atoms))
                                      #'< :key #'place-of))
                              (text (x)
                                (let ((kind (symbol-name (car x))))
                                  (cond ((string= kind "NODE")
                                         (format nil "(~A~{ ~A~})" (bars (fifth x))
                                                 (mapcar #'text (daughters (fourth x)))))
                                        ((string= kind "LEAF")
                                         (bars (format nil "~A:~D_~A" (eighth x) (seventh x) (ninth x))))
                                        (t (bars (seventh x)))))))
                       (format out "tree-rasp: ~D~%~A~%" a (text (first (daughters 0))))
                       (format out "gr-list: ~D~%" a)
                       (dolist (g (sort (remove-if-not (lambda (x) (= (third x) a)) grs) #'< :key #'fourth))
                         (format out "(~A~{ ~A~})~%" (bars (fifth g))
                                 (mapcar (lambda (arg)
                                           (if (string= (symbol-name (car arg)) "W")
                                               (bars (format nil "~A:~D_~A" (third arg) (second arg) (fourth arg)))
                                               (bars (second arg))))
                                         (sixth g))))))
                   (terpri out)))))))

;;; The tree as rebuilt above takes the rule from the right slot
(declaim (ftype (function (list) t) check-node-shape))
(defun check-node-shape (fact)
  (assert (stringp (fifth fact)) () "node without a rule: ~S" fact))

(declaim (ftype (function (string string fixnum) (values boolean list fixnum)) round-trip))
(defun round-trip (name output base)
  "Test 1 on OUTPUT, RASP's output for corpus NAME: true when the rebuilt
output has exactly RASP's tokens; also the facts and the number of
sentences.  The sentences are numbered from BASE + 1, so that the corpora
can share one qprolog database."
  (let* ((sentences (rasp-facts:read-rasp-output output))
         (facts-text (with-output-to-string (out)
                       (loop for s in sentences for k from (1+ base) do (rasp-facts:write-facts k s out))))
         (facts (let ((*package* (find-package '#:rasp-facts)) (*read-eval* nil))
                  (with-input-from-string (in facts-text)
                    (loop for f = (read in nil :eof) until (eq f :eof) collect f))))
         (rebuilt (rebuild facts))
         (want (tokens output))
         (got (tokens rebuilt))
         (diff (mismatch want got :test #'equalp)))
    (when (null sentences) (error "RASP returned no sentences for corpus ~A" name))
    (dolist (f facts) (when (string= (symbol-name (car (second f))) "NODE") (check-node-shape (second f))))
    (with-open-file (out (merge-pathnames (concatenate 'string name ".facts") *work*)
                         :direction :output :if-exists :supersede :external-format :latin-1)
      (write-string facts-text out))
    (format t "~&~A: ~D sentences, ~D facts, round trip ~:[DIFFERS at token ~D: ~S against ~S~;identical~]~%"
            name (length sentences) (length facts) (null diff) diff
            (and diff (subseq want diff (min (length want) (+ diff 8))))
            (and diff (subseq got (min diff (length got)) (min (length got) (+ diff 8)))))
    (values (null diff) facts (length sentences))))

;;; Test 2: the invariants, in qprolog

(defparameter *bad*
  '((bad-word-place ?s ?i) (bad-word-missing ?s ?i) (bad-two-roots ?s ?a ?n1 ?n2) (bad-no-root ?s ?a ?n)
    (bad-parent ?s ?a ?n ?p) (bad-place-twice ?s ?a ?p ?k) (bad-place-hole ?s ?a ?p ?k)
    (bad-no-daughter ?s ?a ?p) (bad-span-outside ?s ?a ?p ?n) (bad-span-start ?s ?a ?p) (bad-span-end ?s ?a ?p)
    (bad-leaf-twice ?s ?a ?i) (bad-leaf-missing ?s ?a ?i) (bad-relation-word ?s ?a ?k ?i)))

(declaim (ftype (function (string) t) load-facts))
(defun load-facts (name)
  "Load corpus NAME's facts into qprolog, and report the time."
  (let ((facts (merge-pathnames (concatenate 'string name ".facts") *work*))
        (start (get-internal-real-time)))
    (let ((*standard-output* (make-broadcast-stream))) (qp::load-qp (namestring facts)))
    (format t "~&~A: facts loaded by qprolog in ~D ms~%"
            name (round (* 1000 (- (get-internal-real-time) start)) internal-time-units-per-second))))

(declaim (ftype (function (list) boolean) invariants))
(defun invariants (corpora)
  "Test 2, on the facts of all CORPORA ((name . base) ...), loaded: true
when no bad-... has a solution.  qprolog's reset-database would remove its
library too, so the corpora share the database, each with its numbers."
  (let ((faults '()))
    (let ((*standard-output* (make-broadcast-stream))) (qp::load-qp (namestring (path "facts/invariants.lisp"))))
    (let ((start (get-internal-real-time)))
      (qp::solve-one '(build-index))
      (format t "~&Index for the invariants built in ~D ms~%"
              (round (* 1000 (- (get-internal-real-time) start)) internal-time-units-per-second)))
    (dolist (goal *bad*)
      (multiple-value-bind (found solutions) (qp::solve-all goal)
        (when found
          (let ((first (first solutions)))
            (push (list (car first) (length solutions)
                        (car (find-if (lambda (c) (> (second first) (cdr c))) (reverse corpora)))
                        first)
                  faults)))))
    (format t "~&Invariants, all corpora: ~:[~D FAIL:~%~{  ~S~%~}~;all ~D hold~%~]"
            (null faults) (if faults (length faults) (length *bad*)) (reverse faults))
    (null faults)))

(declaim (ftype (function () t) valex-load-time))
(defun valex-load-time ()
  "Load VALEX's frames as qprolog facts, (frame \"verb\" \"FRAME\" relfreq count), and report the time
(after the invariants: the frames join the same database)."
  (let ((out-path (merge-pathnames "valex.facts" *work*)) (n 0))
    (with-open-file (in (path "valex/valex-lrec5.lex") :external-format :latin-1)
      (with-open-file (out out-path :direction :output :if-exists :supersede :external-format :latin-1)
        (loop for line = (read-line in nil nil)
              while line
              do (let ((target (search ":TARGET |" line)))
                   (when target
                     (let* ((v0 (+ target 9)) (v1 (position #\| line :start v0))
                            (sc (search "(VSUBCAT " line)) (f0 (+ sc 9)) (f1 (position #\) line :start f0))
                            (rf (search ":RELFREQ " line)) (fc (search ":FREQCNT " line)))
                       (format out "(<- (frame ~S ~S ~A ~A))~%"
                               (subseq line v0 v1) (subseq line f0 f1)
                               (string-trim " " (subseq line (+ rf 9) fc))
                               (string-trim " )" (subseq line (+ fc 9))))
                       (incf n)))))))
    (let ((start (get-internal-real-time)))
      (let ((*standard-output* (make-broadcast-stream))) (qp::load-qp (namestring out-path)))
      (format t "~&VALEX: ~D frames loaded by qprolog in ~D ms~%"
              n (round (* 1000 (- (get-internal-real-time) start)) internal-time-units-per-second)))))

;;; Main

(let ((ok t) (corpora '()) (base 0))
  (flet ((corpus (name output)
           (incf base 100000)
           (push (cons name base) corpora)
           (unless (round-trip name output base) (setf ok nil))
           (load-facts name)))
    (corpus "depbank" (run-rasp "scripts/rasp_parse.sh" '("-t0" "-o" "gt" "-n" "5")
                                (path "prob/greval/DepBank/parc560/test.not-ne.stag.data")))
    (dolist (name '("codex-correct.txt" "constructed-correct.txt" "known-bad.txt"
                    "gap-correct.txt" "gap-bad.txt"))
      (corpus name (run-rasp "scripts/rasp.sh" '("-p" "-o gt -n 5") (sentences-file name))))
    (corpus "difficult" (run-rasp "scripts/rasp.sh" '("-p" "-o gt -n 5") (path "facts/difficult.txt"))))
  (unless (invariants (reverse corpora)) (setf ok nil))
  (valex-load-time)
  (finish-output)
  (sb-ext:exit :code (if ok 0 1)))
