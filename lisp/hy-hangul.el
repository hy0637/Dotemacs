;; -*- lexical-binding: t -*-
;;  hy-hangul.el — 두벌식 한글 입력기
;;  NavilIME Hangul.swift + Keyboard002.swift 직접 포팅
;;
;;  키 배치:
;;   q=ㅂ  w=ㅈ  e=ㄷ  r=ㄱ  t=ㅅ  y=ㅛ  u=ㅕ  i=ㅑ  o=ㅐ  p=ㅔ
;;   a=ㅁ  s=ㄴ  d=ㅇ  f=ㄹ  g=ㅎ  h=ㅗ  j=ㅓ  k=ㅏ  l=ㅣ
;;   z=ㅋ  x=ㅌ  c=ㅊ  v=ㅍ  b=ㅠ  n=ㅜ  m=ㅡ
;;   Q=ㅃ  W=ㅉ  E=ㄸ  R=ㄲ  T=ㅆ(초성/종성)  O=ㅒ  P=ㅖ
;;   연속: qq=ㅃ ww=ㅉ ee=ㄸ rr=ㄲ tt=ㅆ(초성) oo=ㅒ pp=ㅖ tt=ㅆ(종성)
;;
;; version 1.2
;;
;;;; 변경 이력
;; v1.0: 두벌식 한글 입력, 겹받침/쌍자음, oo→ㅒ/pp→ㅖ, F9 한자/기호 변환,
;;       노란 preedit, C-g 탈출, C-x/C-c/C-h/M-x 자동 영문 전환, 미니버퍼 한글 입력
;; v1.1: (> (length (this-command-keys)) 1) 조건으로 C-x p p 등 멀티키 시퀀스 충돌 해결
;;       모드라인 변경 없음, prefix override 코드 제거로 단순화
;; v1.2: F9 기능 통합 - 조합 중 F9→한자/기호 변환(기존),
;;       완성된 글자에서 F9→커서 위치 글자 한자 변환(바닐라 방식 채택). M-F9 제거
;;       C-h I 입력기 도움말 추가
;;
;;;; TODO
;; [ ] activate-input-method에 advice로 Unrecognized input method 에러 방어
;;     모든 경로(toggle-korean-input-method, C-\, 시작 시, desktop-read) 커버
;;     condition-case로 에러 잡아 deactivate-input-method 후 메시지 표시
;;     테스트 곤란으로 보류 중


;; quail은 입력기를 켤 때, 한자 사전은 변환할 때 로드 (시작 속도)
(defvar quail-overlay)
(autoload 'hangul-to-hanja-char "hanja-util")
(declare-function quail-setup-overlays "quail")
(declare-function quail-delete-overlays "quail")

;;; ============================================================
;;; 레이아웃 테이블
;;; ============================================================

(defconst hy/hangul-cho-layout
  '(("Q" . #x1108) ("qq" . #x1108)
    ("W" . #x110D) ("ww" . #x110D)
    ("E" . #x1104) ("ee" . #x1104)
    ("R" . #x1101) ("rr" . #x1101)
    ("T" . #x110A) ("tt" . #x110A)
    ("q" . #x1107) ("w" . #x110C) ("e" . #x1103) ("r" . #x1100) ("t" . #x1109)
    ("a" . #x1106) ("A" . #x1106) ("s" . #x1102) ("S" . #x1102)
    ("d" . #x110B) ("D" . #x110B) ("f" . #x1105) ("F" . #x1105)
    ("g" . #x1112) ("G" . #x1112) ("z" . #x110F) ("Z" . #x110F)
    ("x" . #x1110) ("X" . #x1110) ("c" . #x110E) ("C" . #x110E)
    ("v" . #x1111) ("V" . #x1111)))

(defconst hy/hangul-jung-layout
  '(("O" . #x1164) ("oo" . #x1164)
    ("P" . #x1168) ("pp" . #x1168)
    ("y" . #x116D) ("Y" . #x116D) ("u" . #x1167) ("U" . #x1167)
    ("i" . #x1163) ("I" . #x1163)
    ("o" . #x1162) ("p" . #x1166)
    ("h" . #x1169) ("H" . #x1169) ("j" . #x1165) ("J" . #x1165)
    ("k" . #x1161) ("K" . #x1161) ("l" . #x1175) ("L" . #x1175)
    ("b" . #x1172) ("B" . #x1172) ("n" . #x116E) ("N" . #x116E)
    ("m" . #x1173) ("M" . #x1173)
    ("hk" . #x116A) ("Hk" . #x116A) ("HK" . #x116A)
    ("ho" . #x116B) ("Ho" . #x116B) ("HO" . #x116B)
    ("nj" . #x116F) ("Nj" . #x116F) ("NJ" . #x116F)
    ("np" . #x1170) ("Np" . #x1170) ("NP" . #x1170)
    ("hl" . #x116C) ("Hl" . #x116C) ("HL" . #x116C)
    ("nl" . #x1171) ("Nl" . #x1171) ("NL" . #x1171)
    ("ml" . #x1174) ("Ml" . #x1174) ("ML" . #x1174)))

(defconst hy/hangul-jong-layout
  '(("r"  . #x11A8) ("R"  . #x11A9) ("rr" . #x11A9)
    ("rt" . #x11AA) ("Rt" . #x11AA) ("RT" . #x11AA)
    ("s"  . #x11AB) ("S"  . #x11AB)
    ("sw" . #x11AC) ("Sw" . #x11AC) ("SW" . #x11AC)
    ("sg" . #x11AD) ("Sg" . #x11AD) ("SG" . #x11AD)
    ("e"  . #x11AE) ("E"  . #x11AE)
    ("f"  . #x11AF) ("F"  . #x11AF)
    ("fr" . #x11B0) ("Fr" . #x11B0) ("FR" . #x11B0)
    ("fa" . #x11B1) ("Fa" . #x11B1) ("FA" . #x11B1)
    ("fq" . #x11B2) ("Fq" . #x11B2) ("FQ" . #x11B2)
    ("ft" . #x11B3) ("Ft" . #x11B3) ("FT" . #x11B3)
    ("fx" . #x11B4) ("Fx" . #x11B4) ("FX" . #x11B4)
    ("fv" . #x11B5) ("Fv" . #x11B5) ("FV" . #x11B5)
    ("fg" . #x11B6) ("Fg" . #x11B6) ("FG" . #x11B6)
    ("a"  . #x11B7) ("A"  . #x11B7)
    ("q"  . #x11B8) ("Q"  . #x11B8)
    ("qt" . #x11B9) ("Qt" . #x11B9) ("QT" . #x11B9)
    ("t"  . #x11BA) ("T"  . #x11BB) ("tt" . #x11BB)
    ("d"  . #x11BC) ("D"  . #x11BC)
    ("w"  . #x11BD) ("W"  . #x11BD)
    ("c"  . #x11BE) ("C"  . #x11BE)
    ("z"  . #x11BF) ("Z"  . #x11BF)
    ("x"  . #x11C0) ("X"  . #x11C0)
    ("v"  . #x11C1) ("V"  . #x11C1)
    ("g"  . #x11C2) ("G"  . #x11C2)))

(defconst hy/hangul-cho-compat
  '((#x1100 . #x3131) (#x1101 . #x3132) (#x1102 . #x3134)
    (#x1103 . #x3137) (#x1104 . #x3138) (#x1105 . #x3139)
    (#x1106 . #x3141) (#x1107 . #x3142) (#x1108 . #x3143)
    (#x1109 . #x3145) (#x110A . #x3146) (#x110B . #x3147)
    (#x110C . #x3148) (#x110D . #x3149) (#x110E . #x314A)
    (#x110F . #x314B) (#x1110 . #x314C) (#x1111 . #x314D)
    (#x1112 . #x314E)))


;;; ============================================================
;;; 해시테이블 및 유니코드 조합
;;; ============================================================

(defconst hy/hangul-cho-table
  (let ((h (make-hash-table :test 'equal :size 64)))
    (dolist (pair hy/hangul-cho-layout h) (puthash (car pair) (cdr pair) h))))

(defconst hy/hangul-jung-table
  (let ((h (make-hash-table :test 'equal :size 64)))
    (dolist (pair hy/hangul-jung-layout h) (puthash (car pair) (cdr pair) h))))

(defconst hy/hangul-jong-table
  (let ((h (make-hash-table :test 'equal :size 128)))
    (dolist (pair hy/hangul-jong-layout h) (puthash (car pair) (cdr pair) h))))

(defconst hy/hangul-cho-compat-table
  (let ((h (make-hash-table :test 'eql :size 32)))
    (dolist (pair hy/hangul-cho-compat h) (puthash (car pair) (cdr pair) h))))

(defun hy/hangul--norm (cho-k jung-k jong-k)
  (let ((cho  (gethash cho-k  hy/hangul-cho-table))
        (jung (gethash jung-k hy/hangul-jung-table))
        (jong (gethash jong-k hy/hangul-jong-table)))
    (cond
     ((and cho jung jong)
      (string (decode-char 'ucs (+ #xAC00 (* (- cho #x1100) 21 28) (* (- jung #x1161) 28) (- jong #x11A7)))))
     ((and cho jung)
      (string (decode-char 'ucs (+ #xAC00 (* (- cho #x1100) 21 28) (* (- jung #x1161) 28)))))
     (jung (string (decode-char 'ucs jung)))
     (cho  (string (decode-char 'ucs (or (gethash cho hy/hangul-cho-compat-table) #x3131))))
     (t ""))))


;;; ============================================================
;;; Automata 핵심 오토마타
;;; ============================================================

(defun hy/hangul--run (current)
  (let ((cho "") (jung "") (jong "") (done nil))
    (catch 'exit
      (dolist (ch current)
        (let ((can-cho (and (not (and (not (string= cho "")) (not (string= jung ""))))
                            (gethash (concat cho ch) hy/hangul-cho-table)))
              (in-jung (gethash ch hy/hangul-jung-table)))
          (cond
           (can-cho
            (cond
             ((string= cho "") (setq cho ch))
             ((string= jung "") (setq cho (concat cho ch)))
             (t (setq done t) (throw 'exit nil))))
           (in-jung
            (if (not (string= jong ""))
                (let* ((jong-chars (string-to-list jong))
                       (jong-last  (string (car (last jong-chars))))
                       (jong-rest  (apply #'string (butlast jong-chars))))
                  (if (gethash jong-last hy/hangul-cho-table)
                      (progn (setq jong jong-rest) (setq done t) (throw 'exit nil))
                    (if (gethash (concat jung ch) hy/hangul-jung-table)
                        (setq jung (concat jung ch))
                      (setq done t) (throw 'exit nil))))
              (if (gethash (concat jung ch) hy/hangul-jung-table)
                  (setq jung (concat jung ch))
                (setq done t) (throw 'exit nil))))
           ((and (not (string= jung "")) (gethash (concat jong ch) hy/hangul-jong-table))
            (setq jong (concat jong ch)))
           (t (setq done t) (throw 'exit nil))))))
    (let* ((size (+ (length cho) (length jung) (length jong)))
           (remaining (if done (nthcdr size current) nil)))
      (list cho jung jong done remaining))))


;;; ============================================================
;;; Preedit 및 상태 제어
;;; ============================================================

(defvar-local hy/hangul--current nil)
(defvar-local hy/hangul--preedit 0)
(defvar-local hy/hangul--overlay nil)

(defun hy/hangul--char-count (str) (length (string-to-list str)))

(defun hy/hangul--show (str)
  (when (> hy/hangul--preedit 0) (delete-char (- hy/hangul--preedit)))
  (let ((nchars (hy/hangul--char-count str)))
    (if (> nchars 0)
        (progn
          (insert str)
          (setq hy/hangul--preedit nchars)
          (unless (and hy/hangul--overlay (overlay-buffer hy/hangul--overlay))
            (setq hy/hangul--overlay (make-overlay (point) (point)))
            (overlay-put hy/hangul--overlay 'face '(:underline (:color "yellow" :style line))))
          (move-overlay hy/hangul--overlay (- (point) nchars) (point))
          (when (overlayp quail-overlay) (move-overlay quail-overlay (- (point) nchars) (point))))
      (setq hy/hangul--preedit 0)
      (when (and hy/hangul--overlay (overlay-buffer hy/hangul--overlay))
        (delete-overlay hy/hangul--overlay) (setq hy/hangul--overlay nil))
      (when (overlayp quail-overlay) (move-overlay quail-overlay (point) (point))))))

(defun hy/hangul--clear ()
  (when (> hy/hangul--preedit 0) (delete-char (- hy/hangul--preedit)) (setq hy/hangul--preedit 0))
  (when (and hy/hangul--overlay (overlay-buffer hy/hangul--overlay)) (delete-overlay hy/hangul--overlay) (setq hy/hangul--overlay nil))
  (when (overlayp quail-overlay) (move-overlay quail-overlay (point) (point))))

(defun hy/hangul-to-hanja-conversion ()
  (let ((hanja (hangul-to-hanja-char (preceding-char))))
    (when hanja (delete-char -1) (insert (string hanja)))))

(defun hy/hangul-to-hanja-at-point ()
  "커서 위치 한글 글자를 한자로 변환 (F9)."
  (interactive)
  (let* ((char (following-char))
         (char-str (string char)))
    (when (string-match-p "^[가-힣]$" char-str)
      (let ((hanja (hangul-to-hanja-char char)))
        (when hanja
          (delete-char 1)
          (insert (string hanja)))))))

(defun hy/hangul--process (ch)
  (setq hy/hangul--current (append hy/hangul--current (list ch)))
  (let* ((result (hy/hangul--run hy/hangul--current))
         (cho (nth 0 result)) (jung (nth 1 result)) (jong (nth 2 result))
         (done (nth 3 result)) (remaining (nth 4 result)))
    (while done
      (hy/hangul--clear)
      (let ((str (hy/hangul--norm cho jung jong))) (when (> (length str) 0) (insert str)))
      (setq hy/hangul--current remaining)
      (let* ((r2 (hy/hangul--run hy/hangul--current)))
        (setq cho (nth 0 r2) jung (nth 1 r2) jong (nth 2 r2) done (nth 3 r2) remaining (nth 4 r2))))
    (hy/hangul--show (hy/hangul--norm cho jung jong))))

(defun hy/hangul--flush ()
  (when hy/hangul--current
    (let* ((result (hy/hangul--run hy/hangul--current))
           (str (hy/hangul--norm (nth 0 result) (nth 1 result) (nth 2 result))))
      (hy/hangul--clear)
      (when (> (length str) 0) (insert str))
      (setq hy/hangul--current nil))))


(defun hy/hangul--backspace ()
  (if (null hy/hangul--current)
      (delete-char -1)
    (setq hy/hangul--current (butlast hy/hangul--current))
    (let* ((result (hy/hangul--run hy/hangul--current))
           (str (hy/hangul--norm (nth 0 result) (nth 1 result) (nth 2 result))))
      (hy/hangul--show str))))


;;; ============================================================
;;; 입력 메서드 루프
;;; ============================================================

(defun hy/hangul--alpha-p (key)
  (and (>= key ?A) (<= key ?z) (not (and (> key ?Z) (< key ?a)))))

(defun hy/hangul-input-method (key)
  (if (or buffer-read-only
          overriding-terminal-local-map
          overriding-local-map
          (> (length (this-command-keys)) 1)
          (and (boundp 'defining-kbd-macro) defining-kbd-macro)
          (and (boundp 'executing-kbd-macro) executing-kbd-macro)
          (not (hy/hangul--alpha-p key)))
      (list key)
    (let ((input-method-function nil) (echo-keystrokes 0) (help-char nil))
      (hy/hangul--process (string key))
      (unwind-protect
          (catch 'hy/hangul-exit
            (while t
              (let* ((event (read-event nil)))
                (cond
                 ((eq event ?\C-g)
                  (hy/hangul--clear) (setq hy/hangul--current nil)
                  (signal 'quit nil))
		 ((or (eq event 127) (eq event 'backspace)) (hy/hangul--backspace))
		 ((or (eq event 'f9) (eq event 'Hangul_Hanja))
                  (hy/hangul--flush) (hy/hangul-to-hanja-conversion))
                 ((and (integerp event) (hy/hangul--alpha-p event))
                  (if (or overriding-terminal-local-map overriding-local-map)
                      (progn (hy/hangul--flush)
                             (setq unread-command-events (cons event unread-command-events))
                             (throw 'hy/hangul-exit nil))
                    (hy/hangul--process (string event))))
                 (t
                  (hy/hangul--flush)
                  (setq unread-command-events (cons event unread-command-events))
                  (throw 'hy/hangul-exit nil))))))
        (hy/hangul--flush)
        (hy/hangul--clear)))))


;;; ============================================================
;;; 입력기 등록 및 활성화
;;; ============================================================

(defun hy/hangul-input-method-help ()
  "hy-hangul 입력기 도움말 표시."
  (interactive)
  (with-output-to-temp-buffer "*Help*"
    (princ "hy-hangul — 두벌식 한글 입력기 (NavilIME 포팅)

키 배치:
  q=ㅂ  w=ㅈ  e=ㄷ  r=ㄱ  t=ㅅ  y=ㅛ  u=ㅕ  i=ㅑ  o=ㅐ  p=ㅔ
  a=ㅁ  s=ㄴ  d=ㅇ  f=ㄹ  g=ㅎ  h=ㅗ  j=ㅓ  k=ㅏ  l=ㅣ
  z=ㅋ  x=ㅌ  c=ㅊ  v=ㅍ  b=ㅠ  n=ㅜ  m=ㅡ

쌍자음/연속 입력:
  qq=ㅃ  ww=ㅉ  ee=ㄸ  rr=ㄲ  tt=ㅆ  oo=ㅒ  pp=ㅖ

특수 키:
  F9       조합 중 → 한자/기호 변환
           완성 후 → 커서 위치 글자 한자 변환
  S-SPC    한글/영문 전환
  C-g      입력 취소")))

(defun hy/hangul-activate (&rest _)
  (require 'quail)
  (setq deactivate-current-input-method-function #'hy/hangul-deactivate
        describe-current-input-method-function   #'hy/hangul-input-method-help)
  (quail-setup-overlays nil)
  (when (eq (selected-window) (minibuffer-window))
    (add-hook 'minibuffer-exit-hook #'quail-exit-from-minibuffer))
  (setq-local input-method-function #'hy/hangul-input-method)
  (local-set-key (kbd "<f9>")       #'hy/hangul-to-hanja-at-point))
  ;; (global-set-key (kbd "<f9>") #'hy/hangul-to-hanja-at-point)

(defun hy/hangul-deactivate ()
  (hy/hangul--flush) (hy/hangul--clear)
  (quail-delete-overlays)
  (kill-local-variable 'input-method-function)
  ; 로컬 맵에서 키 바인딩 제거
  (local-unset-key (kbd "<f9>")))

(register-input-method
 "korean-hy-hangul" "Korean" #'hy/hangul-activate "한2"
 "두벌식 한글 입력기")

;; en 상태의 F9: 한국어 환경의 기본 한자 변환 명령을 이 파일의 명령으로 대체
(keymap-global-set "<remap> <hangul-to-hanja-conversion>"
                   #'hy/hangul-to-hanja-at-point)

(provide 'hy-hangul)
;;; hy-hangul.el ends here
