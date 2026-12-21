;;; -*- lexical-binding: t; -*-
;; .emacs.d/lisp/hy-useful-custom.el

(defun hy/emacs-copyright ()
  "Return Emacs copyright with current year."
  (format "Copyright © 1996-%s,  Free Software Foundation, Inc."
          (format-time-string "%Y")))


;;; ###autoload
;; (defun hy-today-stamp ()
;;   "Prompt for a date format and insert it at point."
;;   (interactive)
;;   (let* ((formats `(("ISO (YYYY-MM-DD)"       . "%Y-%m-%d")
;;                     ("Dot (YYYY.MM.DD)"       . "%Y.%m.%d")
;;                     ("DateTime (ISO + Time)"  . "%Y-%m-%d %R")
;;                     ("Weekday (ISO + Day)"    . ,(lambda () 
;;                                                    (format-time-string "%Y-%m-%d %A")))))
;;          (choice (completing-read "Select date format: " (mapcar #'car formats) nil t))
;;          (action (cdr (assoc choice formats))))
;;     (when action
;;       (if (functionp action)
;;           (insert (funcall action))
;;         (insert (format-time-string action))))))


;;; ###autoload
(defun hy/select-current-line ()
 "Select the entire current line as an active region."
  (interactive)
  (beginning-of-line)
  (set-mark (point))
  (end-of-line))


;;; ###autoload
(defun hy/new-or-join-line (arg)
  "Create a new line below, or join the next line with a prefix ARG.
현재 줄 아래에 새 줄 생성 -> 이동(C-u: 다음 줄을 현재 줄 끝으로 끌어올려 합침)."
  (interactive "P")
  (if arg
      ;; C-u S-<return> 입력 시: 아래 줄을 현재 줄로 합침
      (join-line 1)
    ;; 그냥 S-<return> 입력 시: 아래에 새 줄 열고 이동
    (end-of-line)
    (newline-and-indent)))


;;; ###autoload
(defun hy/query-replace-regexp-dwim (from-regexp to-string &optional delimited)
  "블록(Region)이 활성화되어 있으면 해당 범위 내에서만,
그렇지 않으면 버퍼 전체를 대상으로 정규식 치환을 수행."
  (interactive
   (let ((common (query-replace-read-args "Query replace regexp" t t)))
     (list (nth 0 common) (nth 1 common) (nth 2 common))))
  
  (let ((start (if (use-region-p) (region-beginning) (point-min)))
        (end   (if (use-region-p) (region-end) (point-max))))
    
    (query-replace-regexp from-regexp to-string delimited start end)))


;;https://github.com/protesilaos/dotfiles
;;;###autoload
(defun hy/simple-indent-dwim ()
  "Indent the current defun in `prog-mode' or paragraph in `text-mode'."
  (interactive)
  (save-excursion
    (cond
     ((derived-mode-p 'prog-mode)
      (mark-defun))
     ((derived-mode-p 'text-mode)
      (mark-paragraph)))
    (indent-for-tab-command)
    (deactivate-mark)))


(defun hy/keyboard-quit-dwim ()
  "Context-aware keyboard quit behavior.
Handles active region, minibuffer, or completion list."
  (interactive)
  (cond
   ((region-active-p)                      ; 1. 블록이 잡혀있으면 블록 해제
    (keyboard-quit))
   ((derived-mode-p 'completion-list-mode) ; 2. 완성 목록창이 떠 있으면 닫기
    (delete-completion-window))
   ((> (minibuffer-depth) 0)               ; 3. 미니버퍼가 열려있으면 (포커스 상관없이) 닫기
    (abort-recursive-edit))
   (t                                      ; 4. 그 외에는 일반적인 Quit
    (keyboard-quit))))


(defun hy/smart-beginning-of-line ()
  "Move point to first non-whitespace character or `beginning-of-line'."
  (interactive)
  (let ((oldpos (point)))
    (call-interactively 'back-to-indentation)
    (and (<= oldpos (point))
	 (/= (line-beginning-position) oldpos)
	 (call-interactively 'beginning-of-line))))


;;; ###autoload
(defun hy/paste-with-parentheses ()
 "Insert clipboard content enclosed in parentheses."
  (interactive)
  (let ((text (or (gui-get-selection 'CLIPBOARD 'STRING)
                  (current-kill 0))))
    (if (and text (not (string-empty-p text)))
        (let* ((trimmed (string-trim text))
               ;; 맨 앞의 열린 괄호((, （) 제거
               (clean-start (replace-regexp-in-string "^[(（]+" "" trimmed))
               ;; 맨 뒤의 닫힌 괄호(), ）) 제거
               (clean-text  (replace-regexp-in-string "[)）]+$" "" clean-start)))
          (insert (format "(%s)" clean-text)))
      (message "Clipboard is empty."))))


;;;###autoload
(defun hy/kill-other-buffers ()
  "현재 버퍼와 *scratch* 버퍼를 제외한 모든 버퍼 삭제."
  (interactive)
  (let ((current (current-buffer))
        (scratch (get-buffer "*scratch*"))
        (killed-count 0))
    (dolist (buf (buffer-list))
      ;; 현재 버퍼도 아니고, 스크래치 버퍼도 아니고, 버퍼 이름이 비어있지 않은 경우만 대상
      (unless (or (eq buf current)
                  (eq buf scratch)
                  (string-prefix-p " " (buffer-name buf))) ; 미니버퍼 등 내부 버퍼 제외
        (kill-buffer buf)
        (setq killed-count (1+ killed-count))))
    (message "🧹 %d개의 버퍼를 정리. (현재 버퍼와 *scratch*만 유지)" killed-count)))


;;;###autoload
(defun hy/create-new-empty-buffer ()
  "이름이 겹치지 않는 새로운 빈 버퍼 생성 ->전환"
  (interactive)
  (let ((new-buf (generate-new-buffer "*new-buffer*")))
    (switch-to-buffer new-buf)
    (funcall (default-value 'major-mode)) ; 기본 메이저 모드
    (message "새 버퍼가 생성되었습니다: %s" (buffer-name new-buf))))


;;;###autoload
;; (defun hy/buffer-to-pdf-pandoc ()
;;   "Convert the current buffer to PDF using Pandoc.
;; Code files (.el, .py, .sh, etc.) are wrapped in a Markdown code block
;; and converted via a temporary .md file, which is deleted after conversion.
;; Other formats (.org, .md, etc.) are passed directly to Pandoc.
;; Requires pandoc and xelatex to be installed."
;;   (interactive)
;;   (let* ((input (buffer-file-name))
;;          (ext (and input (file-name-extension input)))
;;          (output (and input (concat (file-name-sans-extension input) ".pdf")))
;;          (code-exts '("el" "py" "sh" "js" "ts" "rb" "c" "h" "swift"))
;;          (pandoc-cmd
;;           (lambda (src)
;;             (format (concat "pandoc %s -o %s"
;;                             " --pdf-engine=xelatex"
;;                             " --highlight-style=tango"
;;                             " -V mainfont='KoPubWorldBatang'"
;;                             " -V sansfont='KoPubWorldDotum'"
;;                             " -V monofont='D2Coding'"
;;                             " -V geometry:margin=1.5cm"
;; 			    " -V linestretch=1.4")
;;                     src output))))
;;     (cond
;;      ((null input)
;;       (message "Buffer is not associated with a file."))
;;      ((member ext code-exts)
;;       (let ((tmp-md (make-temp-file "emacs-print-" nil ".md")))
;;         (with-temp-file tmp-md
;;           (insert (format "# %s\n\n```%s\n"
;;                           (file-name-nondirectory input)
;;                           (cond ((string= ext "el") "scheme")
;;                                 (t ext))))
;;           (insert-file-contents input)
;;           (goto-char (point-max))
;;           (insert "\n```\n"))
;;         (unwind-protect
;;             (call-process-shell-command (funcall pandoc-cmd tmp-md) nil nil nil)
;;           (delete-file tmp-md))))
;;      (t
;;       (call-process-shell-command (funcall pandoc-cmd input) nil nil nil)))
;;     (when output
;;       (shell-command (format "open %s" (shell-quote-argument output)))
;;       (message "PDF saved: %s" output))))


;;;###autoload
(defun hy/unfill-paragraph ()
  "Join the current paragraph (or region) into single lines."
  (interactive)
  (let ((fill-column most-positive-fixnum))
    (if (use-region-p)
        (fill-region (region-beginning) (region-end))
      (fill-paragraph))))


;;;###autoload
(defun hy/tidy-whitespace-dwim (beg end &optional general-clean)
  "본문 또는 블록 내 공백을 컨텍스트에 맞춰 정돈.
영역(Region) 미지정 시 confirmation을 거쳐 전체 버퍼 대상으로 실행.
기본 실행: 특수기호(, . : ; ” ' ?) 뒤 공백 삽입을 원 포인트로 수행 (연속 기호 대응).
C-u 접두사 입력: 행끝 공백, 이중 공백, 과도한 빈 줄 청소."
  (interactive
   (let ((region-p (use-region-p)))
     ;; 선택 영역이 없는 경우 사용자에게 전체 버퍼 실행 여부를 확인
     (if (or region-p
             (y-or-n-p "선택 영역이 없습니다. 전체 버퍼(buffer) 대상으로 실행하시겠습니까? "))
         (let ((r-beg (if region-p (region-beginning) (point-min)))
               (r-end (if region-p (region-end) (point-max))))
           (list r-beg r-end current-prefix-arg))
       ;; 취소 시 user-error 발생시켜 실행 중단
       (user-error "작업이 취소되었습니다"))))
  (let ((count 0)
        (end-marker (copy-marker end)))
    (save-excursion
      (goto-char beg)
      (if general-clean
          ;; 1. C-u 입력 시: 일반 공백 노이즈 전체 청소
          (progn
            ;; 행끝 공백 제거
            (while (re-search-forward "[ \t]+$" end-marker t)
              (replace-match "") (setq count (1+ count)))
            ;; 본문 속 이중 공백 제거 (들여쓰기 보호)
            (goto-char beg)
            (while (re-search-forward "\\([^ \t\n]\\)[ ]\\{2,\\}" end-marker t)
              (replace-match "\\1 ") (setq count (1+ count)))
            ;; 3연속 이상 빈 줄 → 1개로 축소
            (goto-char beg)
            (while (re-search-forward "\n\\{3,\\}" end-marker t)
              (replace-match "\n\n") (setq count (1+ count))))

        ;; 2. 기본 실행 시: 특수기호 뒤 공백 정밀 타격 (연속 기호 완벽 대응)
        (while (re-search-forward "\\([,\\.:;\\”'?]+\\)\\([^[:space:]\n]\\)" end-marker t)
          (replace-match "\\1 \\2")
          (setq count (1+ count)))))

    (set-marker end-marker nil)
    (when (use-region-p)
      (setq deactivate-mark nil))
    (if general-clean
        (message "🧹 일반 공백 노이즈 %d곳 청소 완료!" count)
      (message "✨ 특수기호 뒤 공백 %d곳 정돈 완료!" count))))


;;;###autoload
(defun hy/normalize-quotes (beg end &optional reverse)
  "Toggle between straight and curly quotes in region or buffer.
With a prefix argument REVERSE, convert curly quotes back to straight.
Automatically skips Org-mode src blocks to prevent code syntax errors."
  (interactive
   (let ((r-beg (if (use-region-p) (region-beginning) (point-min)))
         (r-end (if (use-region-p) (region-end) (point-max))))
     (list r-beg r-end current-prefix-arg)))
  (let ((count 0)
        (end-marker (copy-marker end)))
    (save-excursion
      (goto-char beg)
      (if reverse
          ;; [반대 동작] 둥근 따옴표 -> 곧은 따옴표
          (while (re-search-forward "[“”‘’]" end-marker t)
            ;; Org-mode 소스 블록 내부라면 건너뜀
            (unless (and (derived-mode-p 'org-mode)
                         (eq (org-element-type (org-element-at-point)) 'src-block))
              (let ((ch (char-before)))
                (replace-match
                 (cond ((memq ch '(?“ ?”)) "\"")
                       (t "'")))
                (setq count (1+ count)))))
        ;; [기존 동작] 곧은 따옴표 -> 둥근 따옴표
        (while (re-search-forward "[\"']" end-marker t)
          ;; Org-mode 소스 블록 내부라면 건너뜀
          (unless (and (derived-mode-p 'org-mode)
                       (eq (org-element-type (org-element-at-point)) 'src-block))
            (let* ((ch    (char-before))
                   (prev  (char-before (1- (point))))
                   (openp (or (null prev)
                              (memq prev '(?\s ?\t ?\n ?\( ?\[ ?{ ?“ ?‘)))))
              (replace-match
               (cond ((and (eq ch ?\") openp) "“")
                     ((eq ch ?\")             "”")
                     ((and (eq ch ?')  openp) "‘")
                     (t                       "’")))
              (setq count (1+ count)))))))
    (set-marker end-marker nil)
    ;; 원래 지정되어 있던 영역(Region)의 활성화 상태를 강제로 유지.
    (when (use-region-p)
      (setq deactivate-mark nil))
    (message "%s 따옴표 %d개 변환 완료" (if reverse "곧은" "둥근") count)))


;;; ------------------------------------------------------------------
;;; 따옴표 변환: 곧은 <-> 둥근 (기호뿐인 줄·src 블록은 건너뜀)
;;; ------------------------------------------------------------------

(defconst hy/--symbol-only-line-re
  (let ((blank "[:space:]\u200b-\u200d\u2060\ufeff\r"))
    (concat "[" blank "]*[^[:alnum:]" blank "]\\{1,2\\}[" blank "]*$"))
  "글자·숫자 없이 기호 1~2자(앞뒤 공백·보이지 않는 문자 허용)뿐인 줄.")

(defun hy/--region-or-buffer ()
  "활성 영역이 있으면 (시작 끝), 없으면 버퍼 전체 (시작 끝)를 돌려준다."
  (if (use-region-p)
      (list (region-beginning) (region-end))
    (list (point-min) (point-max))))

(defun hy/--symbol-only-line-p ()
  "현재 줄이 기호 1~2자뿐이면 non-nil."
  (save-excursion
    (goto-char (pos-bol))
    (looking-at-p hy/--symbol-only-line-re)))

(defun hy/--quote-replacement (ch prev reverse)
  "문자 CH(앞 글자 PREV)의 따옴표 변환 결과 문자를 돌려준다. 변환 대상이 아니면 nil."
  (if reverse
      (cond ((memq ch '(?“ ?”)) ?\")
            ((memq ch '(?‘ ?’)) ?'))
    (let ((openp (or (null prev)
                     (memq prev '(?\s ?\t ?\n ?\( ?\[ ?{ ?“ ?‘)))))
      (cond ((eq ch ?\") (if openp ?“ ?”))
            ((eq ch ?')  (if openp ?‘ ?’))))))

(defun hy/--convert-quotes-in-line (from to reverse)
  "FROM~TO 구간의 따옴표를 한 글자씩 변환하고 바꾼 개수를 돌려준다.
글자 수가 변하지 않아 위치가 밀리지 않으며, 범위 검색(re-search-forward)을 쓰지 않는다."
  (let ((n 0))
    (while (< from to)
      (when-let ((new (hy/--quote-replacement (char-after from) (char-before from) reverse)))
        (goto-char from)
        (delete-char 1)
        (insert-and-inherit new)
        (setq n (1+ n)))
      (setq from (1+ from)))
    n))

;;;###autoload
(defun hy/normalize-quotes (beg end &optional reverse)
  "영역(없으면 버퍼 전체)의 곧은 따옴표를 둥근 따옴표로 바꾼다. 접두 인자 REVERSE면 반대.
- 기호 1~2자뿐인 줄(OCR/AI 출력에 섞인 `‘' 등)은 건드리지 않는다.
- Org-mode의 src 블록 안은 변환하지 않는다."
  (interactive (append (hy/--region-or-buffer) (list current-prefix-arg)))
  (let ((end-m (copy-marker end))
        (orgp (derived-mode-p 'org-mode))
        (case-fold-search t)
        (in-src nil) (quotes 0) (skipped 0))
    (save-excursion
      (goto-char beg)
      (forward-line 0)
      (while (< (point) end-m)
        (cond
         ((and orgp in-src)
          (when (looking-at-p "[ \t]*#\\+end_src\\_>")
            (setq in-src nil)))
         ((and orgp (looking-at-p "[ \t]*#\\+begin_src\\_>"))
          (setq in-src t))
         ((hy/--symbol-only-line-p)
          (setq skipped (1+ skipped)))
         (t
          (setq quotes (+ quotes (hy/--convert-quotes-in-line
                                  (max beg (point)) (min (pos-eol) end-m) reverse)))))
        (forward-line 1)))
    (set-marker end-m nil)
    (when (use-region-p)
      (setq deactivate-mark nil))
    (message "%s 따옴표 %d개 변환 (기호뿐인 줄 %d개 건너뜀)"
             (if reverse "곧은" "둥근") quotes skipped)))

;;;###autoload
(defun hy/remove-symbol-only-lines (beg end)
  "영역(없으면 버퍼 전체)에서 기호 1~2자뿐인 줄의 내용을 비운다."
  (interactive (hy/--region-or-buffer))
  (let ((n 0) (end-m (copy-marker end)))
    (save-excursion
      (goto-char beg)
      (forward-line 0)
      (while (< (point) end-m)
        (when (hy/--symbol-only-line-p)
          (delete-region (pos-bol) (pos-eol))
          (setq n (1+ n)))
        (forward-line 1)))
    (set-marker end-m nil)
    (message "기호뿐인 줄 %d개 정리" n)))


;;;###autoload
;; (defun hy/normalize-quotes (beg end &optional reverse)
;;   "Toggle between straight and curly quotes in region or buffer.
;; With a prefix argument REVERSE, convert curly quotes back to straight.
;; Automatically skips Org-mode src blocks to prevent code syntax errors.
;; Also skips lines that consist of a single lone quote character."
;;   (interactive
;;    (let ((r-beg (if (use-region-p) (region-beginning) (point-min)))
;;          (r-end (if (use-region-p) (region-end) (point-max))))
;;      (list r-beg r-end current-prefix-arg)))
;;   (let ((count 0)
;;         (end-marker (copy-marker end)))
;;     (save-excursion
;;       (goto-char beg)
;;       (if reverse
;;           ;; [반대 동작] 둥근 따옴표 -> 곧은 따옴표
;;           (while (re-search-forward "[“”‘’]" end-marker t)
;;             ;; Org-mode 소스 블록 내부라면 건너뜀
;;             (unless (and (derived-mode-p 'org-mode)
;;                          (eq (org-element-type (org-element-at-point)) 'src-block))
;;               (let ((ch (char-before)))
;;                 (replace-match
;;                  (cond ((memq ch '(?“ ?”)) "\"")
;;                        (t "'")))
;;                 (setq count (1+ count)))))
;;         ;; [기존 동작] 곧은 따옴표 -> 둥근 따옴표
;;         (while (re-search-forward "[\"']" end-marker t)
;;           (unless (or
;;                    ;; Org-mode 소스 블록 내부라면 건너뜀
;;                    (and (derived-mode-p 'org-mode)
;;                         (eq (org-element-type (org-element-at-point)) 'src-block))
;;                    ;; 줄에 따옴표만 홀로 있으면 건너뜀
;;                    (save-excursion
;;                      (goto-char (line-beginning-position))
;;                      (looking-at "[ \t]*['\"][ \t]*$")))
;;             (let* ((ch    (char-before))
;;                    (prev  (char-before (1- (point))))
;;                    (openp (or (null prev)
;;                               (memq prev '(?\s ?\t ?\n ?\( ?\[ ?{ ?“ ?‘)))))
;;               (replace-match
;;                (cond ((and (eq ch ?\") openp) "“")
;;                      ((eq ch ?\")             "”")
;;                      ((and (eq ch ?')  openp) "‘")
;;                      (t                       "’")))
;;               (setq count (1+ count)))))))
;;     (set-marker end-marker nil)
;;     ;; 원래 지정되어 있던 영역(Region)의 활성화 상태를 강제로 유지.
;;     (when (use-region-p)
;;       (setq deactivate-mark nil))
;;     (message "%s 따옴표 %d개 변환 완료" (if reverse "곧은" "둥근") count)))

  
  
(provide 'hy-useful-custom)
;;; hy-useful-custom.el ends here
