;;;; invariants.lisp -- what must hold of the facts rasp-facts.lisp writes.
;;;;
;;;; qprolog clauses.  Each predicate bad-... describes a fault; on correct
;;;; facts none has a solution.  facts/check-facts.lisp loads the facts of
;;;; each test corpus with these, asks (build-index) once, then each bad-...
;;;; (make check).
;;;;
;;;; qprolog indexes only a predicate's first argument, here the sentence:
;;;; comparing the nodes of a sentence's five analyses with one another goes
;;;; through all of them, quadratic (DepBank took over ten minutes).  So
;;;; (build-index) asserts facts keyed by one integer that names the
;;;; sentence, the analysis and the parent or the word, and the checks
;;;; follow those keys.

(declare-dynamic '(/ atom 6))     ; a corpus may have no atoms: then the calls fail
(declare-dynamic '(/ kid 5))      ; (kid PARENT-KEY K NODE FROM TO): a daughter
(declare-dynamic '(/ nodekey 1))  ; (nodekey NODE-KEY): a node exists
(declare-dynamic '(/ rt 2))       ; (rt ANALYSIS-KEY NODE): a root
(declare-dynamic '(/ lf 4))       ; (lf WORD-KEY NODE LEMMA TAG): a leaf

;;; Keys: an analysis S A is S * 10 + A (RASP gives at most five); a node
;;; or a word N in it, (S * 10 + A) * 100000 + N.
(<- (akey ?s ?a ?k) (is ?k (+ (* ?s 10) ?a)))
(<- (nkey ?s ?a ?n ?k) (is ?k (+ (* (+ (* ?s 10) ?a) 100000) ?n)))

;;; The daughters of a node: (daughter S A PARENT K NODE FROM TO); an atom,
;;; without a word, covers -1 to -1.
(<- (daughter ?s ?a ?p ?k ?n ?f ?t) (node ?s ?a ?n _ ?p ?k ?f ?t))
(<- (daughter ?s ?a ?p ?k ?n ?i ?t) (leaf ?s ?a ?n ?p ?k ?i _ _) (is ?t (+ ?i 1)))
(<- (daughter ?s ?a ?p ?k ?n -1 -1) (atom ?s ?a ?n ?p ?k _))

(<- (build-index)
    (forall (daughter ?s ?a ?p ?k ?n ?f ?t) (:and (nkey ?s ?a ?p ?key) (assertz (kid ?key ?k ?n ?f ?t))))
    (forall (node ?s ?a ?n _ _ _ _ _) (:and (nkey ?s ?a ?n ?key) (assertz (nodekey ?key))))
    (forall (node ?s ?a ?n _ 0 _ _ _) (:and (akey ?s ?a ?key) (assertz (rt ?key ?n))))
    (forall (leaf ?s ?a ?n _ _ ?i ?l ?g) (:and (nkey ?s ?a ?i ?key) (assertz (lf ?key ?n ?l ?g)))))

(<- (analysis ?s ?a) (node ?s ?a _ _ 0 _ _ _))

;;; A word's place is 0 to WORDS - 1, and every place has a word.
(<- (bad-word-place ?s ?i) (word ?s ?i _) (sentence ?s ?n _) (:or (< ?i 0) (>= ?i ?n)))
(<- (bad-word-missing ?s ?i) (sentence ?s ?n _) (is ?m (- ?n 1)) (between 0 ?m ?i) (\\+ (word ?s ?i _)))

;;; Each analysis has exactly one root (parent 0), and every node is in an
;;; analysis that has one.
(<- (bad-two-roots ?s ?a ?n1 ?n2) (rt ?key ?n1) (rt ?key ?n2) (< ?n1 ?n2)
    (is ?a (mod ?key 10)) (is ?s (// ?key 10)))
(<- (bad-no-root ?s ?a ?n) (node ?s ?a ?n _ _ _ _ _) (akey ?s ?a ?key) (\\+ (rt ?key _)))

;;; Every parent but the root's is a node of the same analysis.
(<- (bad-parent ?s ?a ?n ?p) (daughter ?s ?a ?p _ ?n _ _) (/= ?p 0) (nkey ?s ?a ?p ?key) (\\+ (nodekey ?key)))

;;; The places of a node's daughters are 1, 2, ... without holes or repeats.
(<- (bad-place-twice ?s ?a ?p ?k) (node ?s ?a ?p _ _ _ _ _) (nkey ?s ?a ?p ?key)
    (kid ?key ?k ?n1 _ _) (kid ?key ?k ?n2 _ _) (< ?n1 ?n2))
(<- (bad-place-hole ?s ?a ?p ?k) (node ?s ?a ?p _ _ _ _ _) (nkey ?s ?a ?p ?key)
    (kid ?key ?k _ _ _) (> ?k 1) (is ?j (- ?k 1)) (\\+ (kid ?key ?j _ _ _)))
(<- (bad-no-daughter ?s ?a ?p) (node ?s ?a ?p _ _ _ _ _) (nkey ?s ?a ?p ?key) (\\+ (kid ?key 1 _ _ _)))

;;; A node covers exactly its daughters' words: none outside, and its ends
;;; are a daughter's ends (atoms, without words, are left out).
(<- (bad-span-outside ?s ?a ?p ?n) (node ?s ?a ?p _ _ _ ?f ?t) (nkey ?s ?a ?p ?key)
    (kid ?key _ ?n ?df ?dt) (>= ?df 0) (:or (< ?df ?f) (> ?dt ?t)))
(<- (bad-span-start ?s ?a ?p) (node ?s ?a ?p _ _ _ ?f ?t) (> ?t ?f) (nkey ?s ?a ?p ?key)
    (\\+ (kid ?key _ _ ?f _)))
(<- (bad-span-end ?s ?a ?p) (node ?s ?a ?p _ _ _ ?f ?t) (> ?t ?f) (nkey ?s ?a ?p ?key)
    (\\+ (kid ?key _ _ _ ?t)))

;;; In each analysis, each word is under exactly one leaf.
(<- (bad-leaf-twice ?s ?a ?i) (leaf ?s ?a ?n1 _ _ ?i _ _) (nkey ?s ?a ?i ?key)
    (lf ?key ?n2 _ _) (< ?n1 ?n2))
(<- (bad-leaf-missing ?s ?a ?i) (analysis ?s ?a) (word ?s ?i _) (nkey ?s ?a ?i ?key) (\\+ (lf ?key _ _ _)))

;;; A word in a relation is a leaf of the same analysis, with the same lemma and tag.
(<- (bad-relation-word ?s ?a ?k ?i) (gr ?s ?a ?k _ ?args) (member (w ?i ?l ?g) ?args)
    (nkey ?s ?a ?i ?key) (\\+ (lf ?key _ ?l ?g)))
