;;;; build-sbcl.lisp -- build the RASP parser image (gde) with SBCL.
;;;; Usage, from rasp3os/:  sbcl --non-interactive --load gde/build-sbcl.lisp
;;;; Writes bin/<arch>/gde-sbcl, an executable that takes the same -e arguments
;;;; as the Clozure CL image.

(declaim (special *gde-init-forms*))

(let* ((gde-dir (make-pathname :name nil :type nil :defaults *load-truename*))
       (root (merge-pathnames "../" gde-dir))
       (arch #+win32 "x86_64_windows" #-win32 (format nil "~(~A~)_~(~A~)"
                     (string-trim '(#\Newline)
                                  (with-output-to-string (s)
                                    (sb-ext:run-program "/usr/bin/uname" '("-m") :output s)))
                     (string-trim '(#\Newline)
                                  (with-output-to-string (s)
                                    (sb-ext:run-program "/usr/bin/uname" '("-s") :output s)))))
       (out (merge-pathnames (format nil #+win32 "bin/~A/gde-sbcl.exe" #-win32 "bin/~A/gde-sbcl" arch) root)))
  (ensure-directories-exist out)
  (let ((*default-pathname-defaults* gde-dir))
    (load (merge-pathnames "cgde/load.lsp" gde-dir))
    (load (merge-pathnames "cpar/load.lsp" gde-dir))
    (load (merge-pathnames "../prob/code/load.lsp" gde-dir)))
  ;; A saved image must find data next to the unpacked executable, not
  ;; inside the checkout where this image was built.
  (eval '(defun rasp-relocate ()
           (let* ((runtime (truename sb-ext:*runtime-pathname*))
                  (directory (make-pathname :name nil :type nil :defaults runtime))
                  (rasp (truename (merge-pathnames "../../" directory))))
             (setf +prob-data-pathname+ (merge-pathnames "prob/data/" rasp)
                   +prob-code-pathname+ (merge-pathnames "prob/code/" rasp)
                   +prob-greval-pathname+ (merge-pathnames "prob/greval/" rasp)))))
  (push '(rasp-relocate) *gde-init-forms*)
  (format t "~&Saving ~A~%" (namestring out))
  (funcall (intern "SAVE-GDE-IMAGE" "CL-USER") (namestring out)
           :executable t :save-runtime-options t))
