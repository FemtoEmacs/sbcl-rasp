;;;; convert-valex.lisp -- make valex-lrec5.lex, RASP's frame dictionary, from VALEX.
;;;;
;;;; VALEX (Korhonen, Krymolowski and Briscoe, LREC 2006; GNU GPL, version 3
;;;; or later) gives, for 6,397 English verbs, the subcategorization frames
;;;; each takes (no complement, an object, an object and a prepositional
;;;; phrase, ...) with their relative frequencies.  Its frames are named as
;;;; in RASP's grammar (VSUBCAT NP, NONE, NP_PP ...).  Each verb's entry is a
;;;; file VERB.lex.bz2: a list of #S(EPATTERN ...) records, one per frame,
;;;; with the corpus evidence (tags and argument heads) besides.
;;;;
;;;; This keeps, from lexicon 5 (the most accurate for general text, built
;;;; from the frames that the ANLT and COMLEX dictionaries confirm and the
;;;; frequent ones), each record's verb, frame, classes, relative frequency
;;;; and count, in the same format, so that RASP's reader
;;;; (prob/code/vsubcat.lsp, read-subcat-scores) takes the result.  Run once,
;;;; by a maintainer, from the rasp directory, where FOLDER holds VALEX's
;;;; lexicons/lex-lrec5 (https://ilexir.co.uk/valex/index.html):
;;;;
;;;;   sbcl --script valex/convert-valex.lisp FOLDER/lexicons/lex-lrec5
;;;;
;;;; bzcat must be on the PATH.  The output, valex/valex-lrec5.lex, is part of
;;;; VALEX, under its licence (valex/COPYING).

(defpackage #:valex-convert (:use #:common-lisp))
(in-package #:valex-convert)

(declaim (optimize (safety 3) (debug 2) (speed 0)))

;;; VALEX's records, as vsubcat.lsp defines them; the reader makes one of
;;; these for each #S(EPATTERN ...)
(defstruct epattern target subcat classes reliability freqscore relfreq freqcnt
  dict tltl sltl olt1l olt2l olt3l lrl)

;;; Some records, frames that smoothing added (count 0), have slots without
;;; values (":TLTL :SLTL :OLT1L :OLT2L NIL"), which the Lisp reader refuses.
;;; So each record is read slot by slot: only the five kept here, each read
;;; from the text right after its keyword.

(declaim (ftype (function (pathname) string) entry-text))
(defun entry-text (file)
  "The lines of one VALEX file (bzip2, in Latin-1) that hold the slots kept, from bzcat."
  (let ((process (sb-ext:run-program "bzcat" (list (namestring file))
                                     :search t :output :stream :error nil :wait nil
                                     :external-format :latin-1)))
    (unwind-protect
         (with-open-stream (in (sb-ext:process-output process))
           ;; only the lines with the slots kept: the evidence (tags and
           ;; argument heads, most of a file) is left out, line by line
           (with-output-to-string (out)
             (loop for line = (read-line in nil nil)
                   while line
                   when (some (lambda (key) (search key line))
                              '("#S(EPATTERN" ":TARGET" ":SUBCAT" ":CLASSES" ":RELFREQ" ":FREQCNT"))
                     do (write-line line out))))
      (sb-ext:process-wait process)
      (sb-ext:process-close process))))

(declaim (ftype (function (string string fixnum fixnum) t) slot-value-in))
(defun slot-value-in (text key start end)
  "The datum after KEY in TEXT between START and END, or NIL."
  (let ((at (search key text :start2 start :end2 end)))
    (when at
      (let ((*package* (find-package '#:valex-convert)) (*read-eval* nil))
        (values (read-from-string text t nil :start (+ at (length key))))))))

(declaim (ftype (function (pathname) list) read-entry))
(defun read-entry (file)
  "The records of one VALEX file, each with its five slots."
  (let* ((text (entry-text file)) (marker "#S(EPATTERN")
         (starts (loop for i = (search marker text) then (search marker text :start2 (1+ i))
                       while i collect i)))
    (loop for (start next) on starts
          for end = (or next (length text))
          for subcat = (slot-value-in text ":SUBCAT" start end)
          when subcat
            collect (make-epattern :target (slot-value-in text ":TARGET" start end)
                                   :subcat subcat
                                   :classes (slot-value-in text ":CLASSES" start end)
                                   :relfreq (slot-value-in text ":RELFREQ" start end)
                                   :freqcnt (slot-value-in text ":FREQCNT" start end)))))

(declaim (ftype (function (t stream) t) write-record))
(defun write-record (p out)
  ;; one record a line: without the pretty printer, which breaks long lists
  (let ((*print-case* :upcase) (*print-pretty* nil) (*package* (find-package '#:valex-convert)))
    (format out "#S(EPATTERN :TARGET ~S :SUBCAT ~S :CLASSES ~S :RELFREQ ~F :FREQCNT ~D)"
            (epattern-target p) (epattern-subcat p) (epattern-classes p)
            (epattern-relfreq p) (epattern-freqcnt p))))

(let* ((args sb-ext:*posix-argv*)
       (folder (or (second args)
                   (progn (format *error-output* "Usage: sbcl --script valex/convert-valex.lisp FOLDER/lexicons/lex-lrec5~%")
                          (sb-ext:exit :code 1))))
       (files (sort (directory (merge-pathnames "*.lex.bz2" (concatenate 'string (string-right-trim "/" folder) "/")))
                    #'string< :key #'namestring))
       (out-path (merge-pathnames "valex-lrec5.lex"
                                  (make-pathname :name nil :type nil :defaults *load-truename*)))
       (verbs 0) (records 0))
  (declare (type fixnum verbs records))
  (when (null files)
    (format *error-output* "No VERB.lex.bz2 files in ~A~%" folder)
    (sb-ext:exit :code 1))
  (with-open-file (out out-path :direction :output :if-exists :supersede :external-format :latin-1)
    (format out ";;; valex-lrec5.lex -- the frames of VALEX's lexicon 5, made by convert-valex.lisp:~%")
    (format out ";;; for each verb, its frames with their relative frequencies.  Part of VALEX~%")
    (format out ";;; (Korhonen, Krymolowski and Briscoe 2006), under the GNU GPL (valex/COPYING).~%")
    (dolist (file files)
      (let ((entry (read-entry file)))
        (when entry
          (incf verbs)
          (write-char #\( out)
          (loop for (p . more) on entry
                do (write-record p out)
                   (incf records)
                   (when more (format out "~% ")))
          (format out ")~%")))))
  (format t "~D verbs, ~D frames: ~A~%" verbs records (namestring out-path))
  (sb-ext:exit :code 0))
