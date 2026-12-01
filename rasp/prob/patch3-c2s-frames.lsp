;;; patch3-c2s-frames.lsp -- a verb takes only the frames VALEX gives it.
;;;
;;; RASP's grammar names the frames a verb can take (VSUBCAT: NONE, NP,
;;; NP_PP, ...), with a rule for each (V1/v, V1/v_np, V1/v_np_pp, ...), but
;;; its tags say nothing about which verb takes which: any verb takes any
;;; frame, so "She repaired." and "You did read it something." parse.  Its
;;; own frame dictionary (prob/data/A1-short, 473 verbs, used with the -s
;;; option) only ranks the analyses.
;;;
;;; This patch reads VALEX's lexicon 5 (valex/valex-lrec5.lex: 6,397 verbs,
;;; made by valex/convert-valex.lisp) and gives a large penalty to an
;;; analysis in which a verb VALEX knows takes a frame whose relative
;;; frequency for that verb is below +c2s-frame-threshold+ (the frame's
;;; records summed, as read-subcat-scores does).  At each point of the parse
;;; forest RASP keeps its best alternative, so one without the penalty wins
;;; when there is one; when every complete analysis has it, the sentence is
;;; rejected, and RASP reports its partial analysis (0 parses), as
;;; patch2-c2s.lsp does.  A verb VALEX does not know is left alone.
;;;
;;; The rule names and their frames are vsubcat.lsp's (+rule-name-vsubcats+).
;;; A past participle (VVN) may be passive ("was repaired": V1/v is then the
;;; frame NP) or active ("has repaired the car"): either frame will do.

(in-package #+(or cltl2 x3j13 ansi-cl) common-lisp-user #-(or cltl2 x3j13 ansi-cl) 'user)

;;; Both can be set for one run, to measure them: RASP_FRAME_THRESHOLD=0.05,
;;; RASP_FRAME_ATTESTED=1 (tests/gaps.lisp, tests/check.lisp).
(defparameter +c2s-frame-threshold+
  (let ((env #+sbcl (sb-ext:posix-getenv "RASP_FRAME_THRESHOLD") #-sbcl nil))
    (or (and env (let ((*read-eval* nil)) (ignore-errors (read-from-string env)))) 0.01))
  "A frame below this relative frequency, for a verb VALEX knows, is refused.")
(defparameter +c2s-frame-attested-only+
  (let ((env #+sbcl (sb-ext:posix-getenv "RASP_FRAME_ATTESTED") #-sbcl nil))
    (and env (string= env "1")))
  "When true, only the frames VALEX saw in its corpus (FREQCNT > 0) count;
the ones its smoothing added are left out.")
(defparameter +c2s-frame-mode+
  (let ((env #+sbcl (sb-ext:posix-getenv "RASP_FRAME_MODE") #-sbcl nil))
    (cond ((null env) :off)
          ((string= env "all") :all)
          ((string= env "no-complement") :no-complement)
          ((string= env "participle") :participle)
          (t :off)))
  "What is refused (RASP_FRAME_MODE):
  off (the default)  nothing: RASP as without this patch;
  participle         only a clause whose verb is a bare past participle;
  no-complement      that, and a verb without a complement (the rule V1/v,
                     frame NONE) when VALEX never saw it without one;
  all                that, and any frame below the threshold.
None is on by default: measured on DepBank and tests/gaps.lisp (CHANGES.md,
item 15), all and no-complement reject more correct sentences than wrong
ones.  A verb without its object is right when a fronted phrase is its
object (\"Whom did the committee examine?\"), and RASP has no gaps.")
(defparameter +c2s-frame-penalty+ 1.0e6
  "Subtracted from the score (a log10 probability) of an analysis that uses
a refused frame.")

(defvar *c2s-frames* (make-hash-table :test #'equal)
  "verb (a string) -> ((frame relative-frequency . attested-relative-frequency) ...):
the frame a symbol; the first sum over all its records, the second over
the ones VALEX saw in its corpus (FREQCNT > 0).")

(defun c2s-read-frames (file)
  (with-open-file (in file :direction :input :external-format :latin-1)
    (let ((*package* (find-package "COMMON-LISP-USER")) (*read-eval* nil))
      (loop for form = (read in nil :eof)
            until (eq form :eof)
            when (consp form)
              do (dolist (p form)
                   (when (epattern-p p)
                     (let* ((verb (string (epattern-target p)))
                            (frame (cadr (epattern-subcat p)))
                            (f (epattern-relfreq p))
                            (seen (if (and (integerp (epattern-freqcnt p)) (> (epattern-freqcnt p) 0)) f 0))
                            (frames (gethash verb *c2s-frames*))
                            (already (assoc frame frames)))
                       (if already
                           (progn (incf (cadr already) f) (incf (cddr already) seen))
                           (setf (gethash verb *c2s-frames*)
                                 (cons (list* frame f seen) frames))))))))))

(unless (member +c2s-frame-mode+ '(:off :participle))
  (c2s-read-frames
   (merge-pathnames "../valex/valex-lrec5.lex"
                    (make-pathname :name nil :type nil :defaults *load-truename*))))

(defun c2s-frame-allowed-p (frames frame)
  (let ((f (assoc frame frames)))
    (and f (>= (if +c2s-frame-attested-only+ (cddr f) (cadr f)) +c2s-frame-threshold+))))

(defun c2s-frame-refused-p (tree rname)
  "Does TREE, built by the rule RNAME, have a verb VALEX knows in a frame it refuses?"
  (when (and (consp (cdr tree))
             (atom (cadr (car (last (cdr tree)))))           ; a word: the verb
             (lr1-parse-unpack-v0-cat-p (node-category (car (car (last (cdr tree)))))))
    (let* ((word (string (cadr (car (last (cdr tree))))))
           (stem (lr1-parse-unpack-stem word))
           (frames (gethash stem *c2s-frames*))
           (entry (and frames (assoc rname +rule-name-vsubcats+ :test #'equal))))
      (when (and entry
                 (or (eq +c2s-frame-mode+ :all)
                     (and (equal rname "V1/v")
                          ;; no complement, never seen so: refused
                          (let ((f (assoc 'none frames))) (or (null f) (<= (cddr f) 0))))))
        (let* ((tag (subseq word (1+ (position #\_ word :from-end t))))
               (active (cadr entry))
               (passive (cddr entry)))
          (not (or (and (eq +c2s-frame-mode+ :all) (c2s-frame-allowed-p frames active))
                   (and passive (string= tag "VVN") (c2s-frame-allowed-p frames passive)))))))))

;;; A past participle as the verb of a clause, with no "be" or "have" above
;;; it: "The committee examined." read as "examine+ed:VVN".  RASP's grammar
;;; allows it (VVN is finite there), so a frame the past tense lacks came
;;; back as a passive.  An S/np_vp whose verb phrase (its last daughter,
;;; first in RASP's list) is a V1/v... rule over a VVN word is refused; the
;;; past tense (VVD) of the same word is checked as any verb.

(defun c2s-lexical-head (subtree)
  "The word of SUBTREE's first daughter when it is a word, as a string."
  (and (consp subtree) (consp (cdr subtree))
       (let ((d (car (last (cdr subtree)))))
         (and (consp d) (consp (cdr d)) (atom (cadr d)) (cadr d) (string (cadr d))))))

(defun c2s-participle-clause-p (tree rname)
  (and (equal rname "S/np_vp")
       (consp (cdr tree))
       (let* ((vp (cadr tree))
              (vp-node (and (consp vp) (car vp)))
              (vp-rule (and (consp vp-node) (consp (cdr vp-node)) (consp (cddr vp-node))
                            (nth 3 vp-node)))
              (head (c2s-lexical-head vp)))
         (and (stringp vp-rule) (> (length vp-rule) 3) (string= "V1/v" vp-rule :end2 4)
              (or (= (length vp-rule) 4) (char= (char vp-rule 4) #\_))
              head
              (let ((us (position #\_ head :from-end t)))
                (and us (string= (subseq head (1+ us)) "VVN")))))))

(unless (eq +c2s-frame-mode+ :off)
(let ((original-score (symbol-function 'lr1-parse-unpack-score))
      (original-parse-2 (symbol-function 'lr1-parse-2)))
  (declare (type function original-score original-parse-2))
  (setf (symbol-function 'lr1-parse-unpack-score)
        (lambda (tree rname)
          (let ((score (funcall original-score tree rname)))
            (if (and rname (or (and (not (eq +c2s-frame-mode+ :participle)) (c2s-frame-refused-p tree rname))
                               (c2s-participle-clause-p tree rname)))
                (- score +c2s-frame-penalty+)
                score))))
  (setf (symbol-function 'lr1-parse-2)
        (lambda ()
          (multiple-value-bind (trees weights) (funcall original-parse-2)
            (if (and *accepted-vertex-analyses* weights
                     (every (lambda (w) (< w (- (/ +c2s-frame-penalty+ 2)))) weights))
                ;; every complete analysis uses a refused frame: rejected
                (progn (setq *accepted-vertex-analyses* nil)
                       (funcall original-parse-2))
                (values trees weights)))))))

;;; End of file
