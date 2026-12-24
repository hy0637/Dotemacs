;;; hy-completion.el --- configuration -*- lexical-binding: t; -*-

;;; CODE;


;; ======================================
;;; vertico
;; ======================================
(use-package vertico
  :init (vertico-mode)
  :custom
  (vertico-resize nil)
  (vertico-cycle t)
  (vertico-count 15))


;; (use-package vertico-directory
;;   :ensure nil
;;   :after vertico
;;   :bind (:map vertico-map
;;          ("RET"   . vertico-directory-enter)
;;          ("DEL"   . vertico-directory-delete-char)
;;          ("M-DEL" . vertico-directory-delete-word)
;;          ("C-w"   . vertico-directory-delete-word))
;;   :hook (rfn-eshadow-update-overlay . vertico-directory-tidy))


;; ======================================
;;; marginalia
;; ======================================
(use-package marginalia
  :init (marginalia-mode)
  :custom
  (marginalia-align 'right)
  (marginalia-align-offset 0))


;; ======================================
;;; orderless
;; ======================================
(use-package orderless
  :defer t
  :custom
  (completion-styles '(orderless basic))
  (completion-category-overrides '((file (styles basic partial-completion)))))


;; ======================================
;;; consult
;; ======================================
(use-package consult
  :bind (("C-x b" . consult-buffer)
         ("C-x C-r" . consult-recent-file)
         ("C-x B" . consult-bookmark)
         ("M-y"   . consult-yank-pop)
	 ("M-s f" . hy/fd-filename-search)
         ("M-s g" . consult-ripgrep)
         ("M-s l" . consult-line)
         ("M-s m" . consult-imenu)
         ("M-s o" . consult-outline)
         ("M-g M-g" . consult-goto-line))
  :config
  (setq consult-preview-key '(:debounce 0.5 any)))


;; =======================================
;;; wgrep
;; =======================================
(use-package wgrep
  :defer t
  :config
  (setq wgrep-auto-save-buffer t)
  (setq wgrep-change-readonly-file t))


;; =======================================
;;; embark
;; =======================================
(use-package embark
  :bind (("C-." . embark-act)               ; 가장 기본적인 '행동'
         ;; ("C-h B" . embark-bindings)        ; 현재 모드에서 가능한 모든 키 바인딩 확인
	 :map help-map
         ("b" . embark-bindings)            ; C-h b: 버퍼 전체 단축키를 Vertico로 검색
         ("B" . embark-bindings-at-point)   ; C-h B: 현재 커서 위치의 단축키만 추출
         ("M" . embark-bindings-in-keymap)) ; C-h M: 특정 키맵 내부 단축키만 조준 검색
  :init
  (setq prefix-help-command #'embark-prefix-help-command))         ;; 미니버퍼 내에서 도움말 가능하도록


(use-package embark-consult
  :after (embark consult)
  :hook
  (embark-collect-mode . consult-preview-at-point-mode))


;; =======================================
;;; Spellcheck
;; =======================================

;; M-x hy/spellcheck-region        : Gemini 검사
;; C-u M-x hy/spellcheck-region    : hanspell 검사
;; 리포트 버퍼에서 SPC 로 적용/취소, q 로 닫기

(require 'subr-x)
(declare-function gptel-request "ext:gptel")

;;;; 리포트 모드

(defvar hy/spell-report-mode-map
  (let ((m (make-sparse-keymap)))
    (set-keymap-parent m special-mode-map)
    (define-key m (kbd "SPC") #'push-button)
    (define-key m (kbd "q") #'quit-window)
    m)
  "맞춤법 리포트 버퍼 전용 키맵.")

(define-derived-mode hy/spell-report-mode special-mode "SpellReport"
  "한국어 맞춤법 검사 리포트 버퍼용 모드.")

;;;; 공통 부분

(defun hy/spell--loose-regexp (s)
  "S의 단어 사이 공백·줄바꿈 차이를 무시하는 정규식."
  (mapconcat #'regexp-quote (split-string s) "[ \t\n\u00a0]+"))

(defun hy/spell--parse (output)
  "OUTPUT의 `원문 -> 교정문' 줄들을 (원문 . 교정문) 목록으로 바꾼다."
  (let (pairs)
    (dolist (line (split-string output "\n" t))
      (when (string-match-p "->" line)
        (let* ((parts (split-string line "->"))
               (wrong (string-trim (car parts)))
               (right (string-trim (cadr parts))))
          (unless (or (string-empty-p wrong)
                      (string-empty-p right)
                      (string= wrong right))
            (push (cons wrong right) pairs)))))
    (nreverse pairs)))

(defun hy/spell--toggle (btn)
  "BTN의 교정을 원본 버퍼에 적용하거나 취소한다."
  (let ((wrong (button-get btn 'wrong))
        (right (button-get btn 'right))
        (from (button-get btn 'from))
        (to (button-get btn 'to))
        (span (button-get btn 'span))   ; 적용된 상태면 (시작 끝 원래글자)
        (done nil))
    (with-current-buffer (button-get btn 'source)
      (save-excursion
        (if span
            ;; 취소: 바꿨던 바로 그 자리를 되돌린다
            (pcase-let ((`(,start ,end ,original) span))
              (if (not (string= (buffer-substring-no-properties start end) right))
                  (message "⚠️ '%s' 자리가 그 뒤에 수정되었습니다." right)
                (goto-char start)
                (delete-region start end)
                (insert original)
                (setq span nil done t)
                (message "↩️ 취소: '%s' -> '%s'" right wrong)))
          ;; 적용
          (goto-char from)
          (if (not (re-search-forward (hy/spell--loose-regexp wrong) to t))
              (message "⚠️ 영역에서 '%s'를 찾지 못했습니다." wrong)
            (let ((original (match-string-no-properties 0)))
              (replace-match right t t)
              (setq span (list (copy-marker (match-beginning 0))
                               (copy-marker (match-end 0))
                               original)
                    done t)
              (message "✅ 적용: '%s' -> '%s'" wrong right))))))
    (when done
      (let ((inhibit-read-only t))
        (button-put btn 'span span)
        (button-put btn 'face (if span 'shadow 'link))
        (save-excursion
          (goto-char (1+ (button-start btn))) ; "[ ]" 안쪽
          (let ((props (text-properties-at (point))))
            (delete-char 1)
            ;; 버튼 속성을 그대로 입혀야 버튼이 쪼개지지 않는다
            (insert (apply #'propertize (if span "✓" " ") props))))))))

(defun hy/spell--report (name output source from to)
  "NAME 검사 결과 OUTPUT으로 리포트 버퍼를 만든다.
SOURCE 버퍼의 FROM~TO 영역이 교정 대상이다."
  (let ((pairs (hy/spell--parse output)))
    (if (not pairs)
        (message "✨ %s 검토 완료: 교정할 내용이 없습니다." name)
      (let ((buf (get-buffer-create (format "*%s Spell Check*" name))))
        (with-current-buffer buf
          (let ((inhibit-read-only t))
            (erase-buffer)
            (insert (format "=== [ %s Spell Check Report ] ===\n" name)
                    "SPC: 적용/취소 토글 | q: 닫기\n\n")
            (dolist (pair pairs)
              (insert-text-button
               (format "[ ] %s -> %s" (car pair) (cdr pair))
               'action #'hy/spell--toggle
               'wrong (car pair)
               'right (cdr pair)
               'source source
               'from from
               'to to
               'span nil
               'face 'link
               'help-echo "SPC로 적용/취소를 토글하세요.")
              (insert "\n")))
          (hy/spell-report-mode)
          (goto-char (point-min)))
        (pop-to-buffer buf)
        (message "%s 검토 완료! SPC로 토글, q로 닫기" name)))))

;;;; 검사 엔진

;;;###autoload
(defun hy/org-korean-spellcheck-region (beg end)
  "선택한 영역 BEG~END를 hanspell로 검사한다."
  (interactive "r")
  (let* ((fallback "/opt/homebrew/bin/hanspell-cli")
         (cmd (or (executable-find "hanspell-cli")
                  (and (file-executable-p fallback) fallback)
                  (user-error "hanspell-cli를 찾을 수 없습니다. 'npm install -g hanspell' 설치 상태 확인!")))
         (output (shell-command-to-string
                  (format "printf %%s %s | %s -n"
                          (shell-quote-argument
                           (buffer-substring-no-properties beg end))
                          (shell-quote-argument cmd)))))
    (hy/spell--report "Korean" output (current-buffer)
                      (copy-marker beg) (copy-marker end t))))

(defconst hy/spell--gemini-prompt
  (concat
   "다음 한국어 텍스트의 맞춤법, 띄어쓰기, 어색한 표현을 검토해 주세요.\n"
   "반드시 아래 규칙만 지켜 출력하세요.\n"
   "1. 교정이 필요한 항목만 한 줄에 하나씩 `원문 -> 교정문` 형식으로만 출력하세요.\n"
   "2. 번호, 불릿, 머리말, 꼬리말, 설명 문장은 절대 쓰지 마세요.\n"
   "3. 교정할 내용이 없으면 `NONE`이라고만 출력하세요.\n"
   "4. `원문`은 대상 텍스트에서 글자 그대로 복사하고, "
   "고칠 부분을 포함한 1~3어절로 짧게 쓰세요.\n\n"
   "대상 텍스트:\n%s")
  "Gemini 맞춤법 검토 프롬프트.")

;;;###autoload
(defun hy/gemini-spellcheck-region (beg end)
  "선택한 영역 BEG~END를 Gemini로 검사한다."
  (interactive "r")
  (unless (require 'gptel nil t)
    (user-error "gptel을 불러올 수 없습니다. 설치 상태를 확인해 주세요."))
  (let ((source (current-buffer))
        (from (copy-marker beg))
        (to (copy-marker end t)))
    (message "🤖 Gemini로 맞춤법 검토 중...")
    (gptel-request
     (format hy/spell--gemini-prompt (buffer-substring-no-properties beg end))
     :callback
     (lambda (response info)
       (if (not (stringp response))
           (message "⚠️ Gemini 응답 오류: %s" (plist-get info :status))
         (hy/spell--report
          "Gemini"
          ;; 모델이 붙인 번호·불릿 제거
          (replace-regexp-in-string
           "^[ \t]*\\(?:[0-9]+[.)]\\|[-*•]\\)[ \t]+" "" response)
          source from to))))))


;;;###autoload
(defun hy/spellcheck-region (beg end &optional use-hanspell)
  "BEG~END를 Gemini로 검사. 접두 인자 C-u 있으면 hanspell 사용."
  (interactive "r\nP")
  (if use-hanspell
      (hy/org-korean-spellcheck-region beg end)
    (hy/gemini-spellcheck-region beg end)))


;; =======================================
;;; completion-preview
;; =======================================
(use-package completion-preview
  :ensure nil
  :init (global-completion-preview-mode)
  :hook (emacs-lisp-mode . (lambda () (completion-preview-mode -1)))
  :config
  (push 'org-self-insert-command completion-preview-commands))


;; =======================================
;;; corfu
;; =======================================
(use-package corfu
  :hook (emacs-lisp-mode . corfu-mode)
  :bind (:map corfu-map
         ("TAB" . corfu-insert)
         ("RET" . nil))
  :config
  (setq corfu-auto t)
  (setq corfu-auto-delay 0.3)
  (setq corfu-auto-prefix 2))


;; =======================================
;;; abbrev
;; =======================================
(use-package abbrev
  :ensure nil
  :hook (org-mode . abbrev-mode)
  :custom
  (save-abbrevs nil)
  :config
  (with-eval-after-load 'org
    ;; 기본 설정
    (abbrev-table-put org-mode-abbrev-table :case-fixed t)
    ;; 특수기호
    (dolist (pair
             '(("lS"  "―") ("lT"  "……")
               ("lG"  "「") ("rG"  "」")
               ("llG" "『") ("rrG" "』")))
               
      (define-abbrev org-mode-abbrev-table
        (car pair) (cadr pair)))
    ;; Org 템플릿 세트
    (dolist (pair
             '(("Dsc"     "#+DESCRIPTION: ")
               ("Title"   "#+TITLE: ")
               ("Author"  "#+AUTHOR: ")
               ("Keyword" "#+KEYWORDS: ")
               ("Setfile" "#+SETUPFILE: setLTH/Header.org")
               ;; ("Center"  "#+BEGIN_CENTER\n· · ·\n#+END_CENTER")
               ("Nonum"   ":PROPERTIES:\n:UNNUMBERED: t\n:END:")
               ("Opt"     "#+OPTIONS: toc:2 num:2 d:nil")
               ("Qsty"    "#+QUOTE_STYLE:")
               ("Grayq"   "#+ATTR_LATEX: :environment grayquote")
               ("Doimg"   "#+ATTR_LATEX: :width 0.7\\textwidth \n")
               ("Doimgc"  "#+ATTR_LATEX: :width 0.7\\textwidth\n#+CAPTION: \n")
               ;; ("Right"   "#+BEGIN_EXPORT latex\n\\begin{flushright}\n\n\\end{flushright}\n#+END_EXPORT")
	       ;; ("Wfig"    "#+ATTR_LATEX: :float wrap :width 0.3\\textwidth :placement {r}{0.3\\textwidth}\n[[file:./img/PATH]]\n")
	       ("Spchk"   "원문 보존하고 한글맞춤법과 띄워쓰기 등을 검토해")
	       ("Bskip"   "#+LATEX: \\bigskip")
               ;; ("Mskip"   "#+LATEX: \\medskip")
               ("Nskip"   "#+LATEX: \\vspace{\\baselineskip}")))
      (define-abbrev org-mode-abbrev-table
        (car pair) (cadr pair)))
    ;; Notoc (section에서 제외)
    (define-abbrev
      org-mode-abbrev-table
      "Notoc"
      "#+LATEX: \\addcontentsline{toc}{section}{}"
      (lambda () (backward-char 1)))
    
    ;; Cover (titlepage 삽입용)
    (define-abbrev
      org-mode-abbrev-table
      "Cover"
      "#+begin_src emacs-lisp :exports results :results none :eval export
(make-variable-buffer-local 'org-latex-title-command)
(setq org-latex-title-command
      (concat
       \"\\\\begin{titlepage}\n\"
       \"\\\\includegraphics[width=14.7cm]{./img/PATH}\n\"
       \"\\\\end{titlepage}\n\"))
#+end_src")

    ;; 코딩식 자동 즉시 변환
    (defconst hy/org-symbol-pairs
      '(("->"  . "→") ("<-"  . "←") ("_._" . "·")
        ("=>"  . "⇒") ("<="  . "⇐") ("---" . "―")
        ("^-"  . "↑") ("-^"  . "↓") ("..." . "…")
        ("<<"  . "《") (">>"  . "》")
        ("~="  . "≈") ("+-"  . "±")))
    (defun hy/org-auto-symbol-replace ()
      ;; 빠른 문자 비교를 먼저 하고, 일치할 때만 org 문맥을 검사
      (when (memq last-command-event '(?> ?- ?_ ?= ?^ ?. ?< ?~ ?+))
        (let ((pair (seq-find (lambda (p)
                                (let ((beg (- (point) (length (car p)))))
                                  (and (>= beg (point-min))
                                       (string= (car p)
                                                (buffer-substring-no-properties
                                                 beg (point))))))
                              hy/org-symbol-pairs)))
          (when (and pair
                     (not (org-in-src-block-p))
                     (not (org-at-table-p))
                     (not (org-in-verbatim-emphasis)))
            (delete-char (- (length (car pair))))
            (insert (cdr pair))))))
    (add-hook 'org-mode-hook
              (lambda ()
                (add-hook 'post-self-insert-hook
                          #'hy/org-auto-symbol-replace
                          nil t)))))

;; end here
(provide 'hy-completion)
