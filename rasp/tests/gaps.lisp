;;;; gaps.lisp -- how RASP handles gaps: a measurement, not a pass/fail test.
;;;;
;;;; Run from the rasp directory, after make:   sbcl --script tests/gaps.lisp
;;;; (or: make check-gaps).
;;;;
;;;; A gap is the place a fronted phrase came from: "What did you read _?",
;;;; "the chair that I sat on _".  tests/gap-correct.txt holds correct
;;;; sentences with gaps, tests/gap-bad.txt wrong ones: mostly the same
;;;; sentences with the gap filled ("What did you read it?"), plus islands,
;;;; "that" before a subject gap, and verbs left without their object.  An id
;;;; is CONSTRUCTION-NN; a wrong sentence has the id of the correct one it was
;;;; made from.  RASP should accept the first and reject the second.
;;;;
;;;; The results go to standard output and to tests/gap-results.sexp, as
;;;; s-expressions: per construction, (construction correct-accepted
;;;; correct-total bad-rejected bad-total), then every sentence RASP got
;;;; wrong.  The exit code is always 0.

(defpackage #:rasp-gaps (:use #:common-lisp))
(in-package #:rasp-gaps)

(declaim (optimize (safety 3) (debug 2) (speed 0)))

(defparameter *root*
  (truename (merge-pathnames "../" (make-pathname :name nil :type nil
                                                  :defaults *load-truename*)))
  "The rasp directory.")

(defparameter *jobs* 8 "How many RASP processes run at once.")

(declaim (ftype (function (string) pathname) path))
(defun path (relative)
  (merge-pathnames relative *root*))

(declaim (ftype (function (string) list) read-cases))
(defun read-cases (name)
  "The (id . sentence) pairs of tests/NAME, one \"id<TAB>sentence\" a line."
  (with-open-file (in (path (concatenate 'string "tests/" name)) :external-format :utf-8)
    (loop for line = (read-line in nil nil)
          while line
          for tab = (position #\Tab line)
          when tab collect (cons (subseq line 0 tab) (subseq line (1+ tab))))))

(declaim (ftype (function (string) string) construction))
(defun construction (id)
  "The construction of ID: the id without its last -NN."
  (let ((dash (position #\- id :from-end t)))
    (if dash (subseq id 0 dash) id)))

;;; Running RASP, as tests/check.lisp does: a sentence has a full parse
;;; when RASP sees exactly one sentence and gives it N > 0 parses.

(declaim (ftype (function (string) (or null integer)) parse-count))
(defun parse-count (line)
  (let ((semi (search " ; " line)))
    (when (and semi (plusp (length line)) (char= (char line 0) #\())
      (let ((space (position #\Space line :end semi :from-end t)))
        (when space
          (parse-integer line :start (1+ space) :end semi :junk-allowed t))))))

(declaim (ftype (function (string) t) start-rasp))
(defun start-rasp (sentence)
  (let ((process (sb-ext:run-program "/bin/sh"
                                     (list (namestring (path "scripts/rasp.sh"))
                                           "-p" "-n 1 -t 20")
                                     :input :stream :output :stream :error nil
                                     :wait nil
                                     :environment (cons "RASP_LISP=sbcl" (sb-ext:posix-environ))
                                     :external-format :utf-8)))
    (let ((in (sb-ext:process-input process)))
      (write-line sentence in)
      (close in))
    process))

(declaim (ftype (function (t) boolean) finish-rasp))
(defun finish-rasp (process)
  (let ((counts (with-open-stream (out (sb-ext:process-output process))
                  (loop for line = (read-line out nil nil)
                        while line
                        for n = (parse-count line)
                        when n collect n))))
    (sb-ext:process-wait process)
    (sb-ext:process-close process)
    (and (= (length counts) 1) (plusp (first counts)))))

(declaim (ftype (function (list) list) parse-all))
(defun parse-all (cases)
  "For each (id . sentence) of CASES, (id sentence parsed-p)."
  (let ((results '()))
    (loop while cases
          do (let* ((batch (loop repeat *jobs* while cases collect (pop cases)))
                    (processes (mapcar (lambda (c) (start-rasp (cdr c))) batch)))
               (loop for c in batch
                     for p in processes
                     do (push (list (car c) (cdr c) (finish-rasp p)) results))))
    (nreverse results)))

;;; The report

(declaim (ftype (function (list list) list) table))
(defun table (correct bad)
  "Per construction, in the order of first appearance:
(construction accepted correct-total rejected bad-total)."
  (let ((names '()))
    (dolist (r (append correct bad))
      (pushnew (construction (first r)) names :test #'string=))
    (mapcar (lambda (name)
              (flet ((of (results) (remove-if-not (lambda (r) (string= (construction (first r)) name)) results)))
                (let ((c (of correct)) (b (of bad)))
                  (list name
                        (count-if #'third c) (length c)
                        (count-if-not #'third b) (length b)))))
            (nreverse names))))

(let* ((correct (parse-all (read-cases "gap-correct.txt")))
       (bad (parse-all (read-cases "gap-bad.txt")))
       (rows (table correct bad))
       (report
         `((gaps (date ,(multiple-value-bind (s mi h d mo y) (decode-universal-time (get-universal-time) 0)
                          (declare (ignore s mi h))
                          (format nil "~D-~2,'0D-~2,'0D" y mo d)))
                 (correct-accepted ,(count-if #'third correct) ,(length correct))
                 (bad-rejected ,(count-if-not #'third bad) ,(length bad)))
           (by-construction
            ;; (construction correct-accepted correct-total bad-rejected bad-total)
            ,@rows)
           (correct-rejected ,@(loop for r in correct unless (third r) collect (list (first r) (second r))))
           (bad-accepted ,@(loop for r in bad when (third r) collect (list (first r) (second r)))))))
  (with-open-file (out (path "tests/gap-results.sexp") :direction :output
                       :if-exists :supersede :external-format :utf-8)
    (format out ";;; tests/gap-results.sexp -- written by tests/gaps.lisp (make check-gaps)~%")
    (let ((*print-case* :downcase) (*print-right-margin* 100))
      (dolist (part report) (pprint part out) (terpri out))))
  (let ((*print-case* :downcase))
    (format t "Correct sentences accepted: ~D of ~D~%" (count-if #'third correct) (length correct))
    (format t "Wrong sentences rejected:   ~D of ~D~%" (count-if-not #'third bad) (length bad))
    (format t "~%(construction correct-accepted correct-total bad-rejected bad-total)~%")
    (dolist (row rows) (format t "~S~%" row))
    (format t "~%The sentences: tests/gap-results.sexp~%"))
  (finish-output)
  (sb-ext:exit :code 0))
