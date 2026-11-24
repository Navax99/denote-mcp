;;; denote-mcp-edit-tests.el --- Safe editing tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'denote-mcp)

(defmacro denote-mcp-edit-tests--with-note (type body &rest forms)
  "Run FORMS with a temporary note of TYPE containing BODY."
  (declare (indent 2))
  `(let* ((denote-directory (make-temp-file "denote-edit-test" t))
          (denote-mcp-confirm-write-operations nil)
          (note (denote-mcp-tools-create-note
                 :title "Protected title" :keywords "test"
                 :file-type ,type :body ,body))
          (id (alist-get 'id note))
          (file (alist-get 'file note)))
     (unwind-protect
         (progn ,@forms)
       (dolist (buffer (buffer-list))
         (when (and (buffer-file-name buffer)
                    (file-in-directory-p (buffer-file-name buffer) denote-directory))
           (with-current-buffer buffer (set-buffer-modified-p nil))
           (kill-buffer buffer)))
       (delete-directory denote-directory t))))

(defun denote-mcp-edit-tests--contents (file &optional literal)
  "Read FILE, optionally LITERAL bytes."
  (with-temp-buffer
    (if literal (insert-file-contents-literally file) (insert-file-contents file))
    (buffer-string)))

(defun denote-mcp-edit-tests--edit (id old new &rest options)
  "Edit ID from OLD to NEW with its current version and OPTIONS."
  (apply #'denote-mcp-tools-edit-note
         :id id :old-text old :new-text new
         :expected-version (alist-get 'version (denote-mcp-tools-get-note id)) options))

(ert-deftest denote-mcp-edit-tests-formats ()
  (dolist (type '("org" "markdown-yaml" "markdown-toml" "text"))
    (denote-mcp-edit-tests--with-note type "Original á文 \\ literal.\nKeep this."
      (let* ((before (denote-mcp-tools-get-note id))
             (version (alist-get 'version before))
             (prefix (car (split-string (alist-get 'body before) "Original")))
             (result (denote-mcp-edit-tests--edit id "Original á文 \\ literal." "New \\1 & 文."))
             (after (denote-mcp-tools-get-note id)))
        (should (string-match-p "\\`[0-9a-f]\\{64\\}\\'" version))
        (should-not (equal version (alist-get 'version after)))
        (should (equal (alist-get 'version result) (alist-get 'version after)))
        (should (eq t (alist-get 'applied result)))
        (should (equal (alist-get 'body after) (concat prefix "New \\1 & 文.\nKeep this.\n")))
        (should (string-match-p "^-Original" (alist-get 'diff result)))
        (denote-mcp-edit-tests--edit id "Keep this." "")
        (should-not (string-match-p "Keep this" (alist-get 'body (denote-mcp-tools-get-note id))))))))

(ert-deftest denote-mcp-edit-tests-invalid-input-does-not-write ()
  (denote-mcp-edit-tests--with-note "org" "Repeated Repeated\nUnique."
    (let ((original (denote-mcp-edit-tests--contents file)))
      (dolist (args '((:old-text "" :new-text "x")
                      (:old-text "Unique." :new-text nil)
                      (:old-text "Absent" :new-text "x")
                      (:old-text "Repeated" :new-text "x")
                      (:old-text "Protected title" :new-text "x")))
        (should-error (apply #'denote-mcp-tools-edit-note :id id
                             :expected-version (alist-get 'version (denote-mcp-tools-get-note id)) args)
                      :type 'denote-mcp-bad-input)
        (should (equal original (denote-mcp-edit-tests--contents file))))
      (should-error (denote-mcp-tools-edit-note :id id :old-text "Unique." :new-text "x"
                                              :expected-version "stale")
                    :type 'denote-mcp-error)
      (should-error (denote-mcp-tools-edit-note :id id :old-text "Unique." :new-text "x")
                    :type 'denote-mcp-bad-input)
      (should-error (denote-mcp-edit-tests--edit "20990101T000000" "x" "y")
                    :type 'denote-mcp-not-found)
      (should (equal original (denote-mcp-edit-tests--contents file))))))

(ert-deftest denote-mcp-edit-tests-preview-and-noop ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let* ((buffer (find-file-noselect file))
           (before (denote-mcp-tools-get-note id))
           (undo-list (buffer-local-value 'buffer-undo-list buffer))
           (preview (denote-mcp-edit-tests--edit id "Unique." "Changed." :dry-run t)))
      (should (eq :json-false (alist-get 'applied preview)))
      (should (string-match-p "^+Changed" (alist-get 'diff preview)))
      (should (equal before (denote-mcp-tools-get-note id)))
      (should (equal undo-list (buffer-local-value 'buffer-undo-list buffer)))
      (should-not (buffer-modified-p buffer))
      (let ((noop (denote-mcp-edit-tests--edit id "Unique." "Unique.")))
        (should (eq :json-false (alist-get 'applied noop)))
        (should (equal "" (alist-get 'diff noop)))
        (should (equal before (denote-mcp-tools-get-note id)))))))

(ert-deftest denote-mcp-edit-tests-unsaved-buffer ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let* ((buffer (find-file-noselect file))
           (disk (denote-mcp-edit-tests--contents file)))
      (with-current-buffer buffer (goto-char (point-max)) (insert "Unsaved"))
      (dolist (preview '(nil t))
        (should-error (denote-mcp-edit-tests--edit id "Unique." "Changed." :dry-run preview)
                      :type 'denote-mcp-error))
      (should (equal disk (denote-mcp-edit-tests--contents file)))
      (with-current-buffer buffer (should (string-suffix-p "Unsaved" (buffer-string)))))))

(ert-deftest denote-mcp-edit-tests-disabled-writes ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let ((denote-mcp-confirm-write-operations t)
          (process-environment (copy-sequence process-environment)))
      (setenv "DENOTE_MCP_ALLOW_WRITES" nil)
      (dolist (preview '(nil t))
        (should-error (denote-mcp-edit-tests--edit id "Unique." "x" :dry-run preview)
                      :type 'denote-mcp-write-disabled)))))

(ert-deftest denote-mcp-edit-tests-malformed-front-matter ()
  (dolist (type '("org" "markdown-yaml" "markdown-toml" "text"))
    (denote-mcp-edit-tests--with-note type "Unique."
      (with-temp-file file (insert "Unrecognizable header\nUnique.\n"))
      (should-error (denote-mcp-edit-tests--edit id "Unique." "x")
                    :type 'denote-mcp-bad-input))))

(ert-deftest denote-mcp-edit-tests-undo ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let ((buffer (find-file-noselect file))
          (before (denote-mcp-edit-tests--contents file)))
      (with-current-buffer buffer (buffer-enable-undo))
      (denote-mcp-edit-tests--edit id "Unique." "Changed.")
      (with-current-buffer buffer
        (should-not (buffer-modified-p))
        (undo-boundary)
        (undo 1)
        (should (equal before (buffer-string)))))))

(ert-deftest denote-mcp-edit-tests-crlf ()
  (denote-mcp-edit-tests--with-note "text" "Unique á."
    (let ((coding-system-for-write 'utf-8-dos))
      (with-temp-file file (insert (denote-mcp-edit-tests--contents file))))
    (let ((buffer (get-file-buffer file)))
      (when buffer (with-current-buffer buffer (revert-buffer t t))))
    (denote-mcp-edit-tests--edit id "Unique á." "Changed 文.")
    (let ((raw (denote-mcp-edit-tests--contents file t)))
      (should (string-match-p "\r\n" raw))
      (should-not (string-match-p "[^\r]\n" raw)))))

(ert-deftest denote-mcp-edit-tests-save-error-rolls-back ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let* ((buffer (find-file-noselect file))
           (before (denote-mcp-edit-tests--contents file))
           (undo-list (buffer-local-value 'buffer-undo-list buffer)))
      (cl-letf (((symbol-function 'basic-save-buffer) (lambda (&rest _) (error "Disk unavailable"))))
        (let ((err (should-error (denote-mcp-edit-tests--edit id "Unique." "Changed."))))
          (should (string-match-p "Disk unavailable" (error-message-string err)))))
      (should (equal before (denote-mcp-edit-tests--contents file)))
      (with-current-buffer buffer
        (should (equal before (buffer-string)))
        (should-not (buffer-modified-p))
        (should (equal undo-list buffer-undo-list))))))

(ert-deftest denote-mcp-edit-tests-diff-unavailable ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let ((exec-path nil)
          (before (denote-mcp-edit-tests--contents file)))
      (should-error (denote-mcp-edit-tests--edit id "Unique." "Changed.")
                    :type 'denote-mcp-error)
      (should (equal before (denote-mcp-edit-tests--contents file))))))

(ert-deftest denote-mcp-edit-tests-stale-visiting-buffer ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (find-file-noselect file)
    (let ((original (denote-mcp-edit-tests--contents file)))
      (with-temp-file file (insert original "External edit\n"))
      (should-error (denote-mcp-edit-tests--edit id "Unique." "Changed.")
                    :type 'denote-mcp-error)
      (should (equal (concat original "External edit\n") (denote-mcp-edit-tests--contents file))))))

(ert-deftest denote-mcp-edit-tests-header-body-separator-is-protected ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let ((before (denote-mcp-edit-tests--contents file)))
      (should-error (denote-mcp-edit-tests--edit id "\nUnique." "Joined.")
                    :type 'denote-mcp-bad-input)
      (should (equal before (denote-mcp-edit-tests--contents file))))))

(ert-deftest denote-mcp-edit-tests-json-false-applies ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let ((result (denote-mcp-edit-tests--edit id "Unique." "Changed." :dry-run :json-false)))
      (should (eq t (alist-get 'applied result)))
      (should (string-match-p "Changed" (denote-mcp-edit-tests--contents file))))))

(ert-deftest denote-mcp-edit-tests-concurrent-disk-change ()
  (denote-mcp-edit-tests--with-note "org" "Unique."
    (let ((original (denote-mcp-edit-tests--contents file))
          (real-diff (symbol-function 'denote-mcp-tools--edit-diff)))
      (cl-letf (((symbol-function 'denote-mcp-tools--edit-diff)
                 (lambda (before after)
                   (prog1 (funcall real-diff before after)
                     (with-temp-file file (insert original "Concurrent change\n"))))))
        (should-error (denote-mcp-edit-tests--edit id "Unique." "Changed.")
                      :type 'denote-mcp-conflict))
      (should (equal (concat original "Concurrent change\n")
                     (denote-mcp-edit-tests--contents file))))))

(ert-deftest denote-mcp-edit-tests-ignores-header-match ()
  (denote-mcp-edit-tests--with-note "org" "Protected title"
    (denote-mcp-edit-tests--edit id "Protected title" "Edited body")
    (let ((note (denote-mcp-tools-get-note id)))
      (should (equal "Protected title" (alist-get 'title note)))
      (should (string-suffix-p "Edited body\n" (alist-get 'body note))))))

(provide 'denote-mcp-edit-tests)
