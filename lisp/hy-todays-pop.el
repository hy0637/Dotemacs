;;; hy-todays-pop.el --- Today's information display -*- lexical-binding: t; -*-

;;; Commentary:
;; Display today's date, agenda, and random quotes from cReading.org
;; Holidays are now integrated via org-agenda (no separate holiday lookup needed)
;; OPTIMIZED: Added caching, improved error handling, reduced timeouts
;;
;; 네트워크 조회는 비동기
;; last update: 20261225
;;; Code:

;; ======================================
;;; Global Dependencies
;; ======================================
(require 'cl-lib)
(require 'url)
(require 'xml)
(require 'json)
(require 'dom)


;; ======================================
;;; Configuration Variables
;; ======================================
(defvar kasi-api-key nil
  "KASI API key for lunar calendar and tide data.")

(defvar nokdong-tide-obs-code "SO_0761" 
  "Nokdong port observation code for tide forecast API.")

;; 기본 위치 변수 (함수 실행 시 사용자가 선택한 값으로 동적 변경됩니다)
(defvar hy-weather-location "도양읍"
  "Current location for weather information.")

(defvar hy-weather-format-template "- %s, 최저/최고 %s/%s, 어제보다 %s"
  "Weather display format template.
Format placeholders:
  1st %s = weather status (e.g., '오전 10%% 맑음 오후 10%% 맑음')
  2nd %s = lowest temperature (e.g., '-2°')
  3rd %s = highest temperature (e.g., '11°')
  4th %s = comparison with yesterday (e.g., '3° 높아요')")

;; OPTIMIZED: 캐시 변수 설정 (지역별 캐시 분리 구조 유지)
(defvar hy/--weather-cache nil
  "Cache for weather data: (timestamp . (location . weather-string-cons))")

(defvar hy/--lunar-cache nil
  "Cache for lunar data: ((date . lunar-info) ...)")

(defvar hy/--tide-cache nil
  "Cache for tide data: ((date . tide-times) ...)")


;; ======================================
;;; Helper Functions
;; ======================================
(defun hy/--fetch-async (url callback &optional timeout)
  "URL을 비동기로 가져와 CALLBACK을 한 번만 호출.
성공하면 응답 버퍼를, 실패하거나 TIMEOUT(기본 3초)이 지나면 nil을 넘긴다.
응답 버퍼는 CALLBACK이 끝나면 지운다."
  (let (done buffer timer)
    (cl-labels
        ((finish (result)
           (unless done
             (setq done t)
             (when timer (cancel-timer timer))
             (unwind-protect
                 (with-demoted-errors "todays-pop: %S"
                   (funcall callback result))
               (when (buffer-live-p buffer)
                 (let ((proc (get-buffer-process buffer)))
                   (when proc
                     (set-process-query-on-exit-flag proc nil)
                     (delete-process proc)))
                 (kill-buffer buffer))))))
      (condition-case err
          (let ((url-request-extra-headers '(("User-Agent" . "Emacs"))))
            (setq buffer (url-retrieve
                          url
                          (lambda (status)
                            (setq buffer (current-buffer))
                            (finish (unless (plist-get status :error)
                                      (current-buffer))))
                          nil t))
            (unless done
              (setq timer (run-at-time (or timeout 3) nil (lambda () (finish nil))))))
        (error
         (message "URL fetch failed: %s" (error-message-string err))
         (finish nil))))))

(defun hy/--response-body ()
  "현재 응답 버퍼의 본문을 UTF-8 문자열로 반환."
  (goto-char (point-min))
  (when (re-search-forward "\r?\n\r?\n" nil t)
    (decode-coding-string
     (buffer-substring-no-properties (point) (point-max)) 'utf-8)))


;; ======================================
;;; KASI API Functions
;; ======================================
(defun kasi-load-api-key ()
  "Load API key from lunar_api file."
  (let ((key-file (expand-file-name "lunar_api" 
                                    hy/lisp-path)))
    (unless (file-exists-p key-file)
      (error "lunar_api 파일을 찾을 수 없습니다: %s" key-file))
    (with-temp-buffer
      (insert-file-contents key-file)
      (setq kasi-api-key (string-trim (buffer-string))))))

(defun kasi-get-xml-text (item-node tag)
  "Extract text content from TAG in ITEM-NODE."
  (when-let* ((child (car (xml-get-children item-node tag))))
    (car (xml-node-children child))))


(defun hy/--parse-lunar (body)
  "음력 API의 XML BODY에서 plist를 추출."
  (with-temp-buffer
    (insert body)
    (when-let* ((xml-data (xml-parse-region (point-min) (point-max)))
                (response (car xml-data))
                (xbody (car (xml-get-children response 'body)))
                (items (car (xml-get-children xbody 'items)))
                (item (car (xml-get-children items 'item))))
      (list :year (kasi-get-xml-text item 'lunYear)
            :month (kasi-get-xml-text item 'lunMonth)
            :day (kasi-get-xml-text item 'lunDay)
            :leap (kasi-get-xml-text item 'lunLeapmonth)))))

(defun kasi-get-lunar-date (year month day callback)
  "YEAR, MONTH, DAY의 음력을 조회해 CALLBACK에 plist(실패 시 nil) 전달."
  (let* ((cache-key (format "%s-%s-%s" year month day))
         (cached (alist-get cache-key hy/--lunar-cache nil nil #'string=)))
    (if cached
        (funcall callback cached)
      (condition-case err
          (progn
            (unless kasi-api-key (kasi-load-api-key))
            (hy/--fetch-async
             (format "http://apis.data.go.kr/B090041/openapi/service/LrsrCldInfoService/getLunCalInfo?solYear=%s&solMonth=%s&solDay=%s&ServiceKey=%s"
                     year month day kasi-api-key)
             (lambda (buffer)
               (let ((result (and buffer
                                  (ignore-errors
                                    (with-current-buffer buffer
                                      (hy/--parse-lunar (hy/--response-body)))))))
                 (when result
                   (push (cons cache-key result) hy/--lunar-cache)
                   (setq hy/--lunar-cache (seq-take hy/--lunar-cache 7)))
                 (funcall callback result)))))
        (error
         (message "%s" (error-message-string err))
         (funcall callback nil))))))

(defun hy/calculate-muldae (lunar-day)
  "Calculate tide cycle position from LUNAR-DAY (8-cycle system for Nokdong)."
  (let ((day (string-to-number lunar-day)))
    (cond
     ((<= 1 day 7) (+ day 7))
     ((= day 8) 0)
     ((<= 9 day 15) (- day 8))
     ((<= 16 day 22) (+ (- day 16) 8))
     ((= day 23) 0)
     ((<= 24 day 30) (- day 23))
     (t 1))))


(defun hy/--lunar-string (lunar)
  "LUNAR plist를 \" (음) YYYY-MM-DD\" 형식으로."
  (if lunar
      (format " (음) %s-%s-%s%s"
              (plist-get lunar :year)
              (plist-get lunar :month)
              (plist-get lunar :day)
              (if (equal (plist-get lunar :leap) "윤") " (윤)" ""))
    " (음력 조회 실패)"))


;; ======================================
;;; Tide API Functions
;; ======================================
(defun nokdong-tide-parse-json (json-string)
  "Parse tide forecast JSON-STRING and extract data."
  (condition-case nil
      (let* ((json-object-type 'hash-table)
             (json-array-type 'list)
             (json-key-type 'string)
             (data (json-read-from-string json-string))
             (header (gethash "header" data))
             (body (gethash "body" data)))
        (when (string= (gethash "resultCode" header) "00")
          (when-let* ((items (gethash "items" body))
                      (tide-data (gethash "item" items)))
            (list :data (if (listp tide-data) tide-data (list tide-data))))))
    (error nil)))


(defun nokdong-tide-format-tide-times (tide-data date-str)
  "Format TIDE-DATA for DATE-STR into (HIGH-TIMES . LOW-TIMES) cons."
  (let ((target-date (format "%s-%s-%s" 
                             (substring date-str 0 4)
                             (substring date-str 4 6)
                             (substring date-str 6 8)))
        high-times low-times)
    (dolist (item tide-data)
      (when-let* ((predc-dt (gethash "predcDt" item))
                  (predc-date (substring predc-dt 0 10))
                  (time-only (substring predc-dt 11 16))
                  ((string= predc-date target-date)))
        (let ((extr-se (gethash "extrSe" item)))
          (cond 
           ((member extr-se '("1" "3")) (push time-only high-times))
           ((member extr-se '("2" "4")) (push time-only low-times))))))
    (cons (string-join (sort high-times #'string<) " ")
          (string-join (sort low-times #'string<) " "))))


(defun nokdong-tide-fetch-tide-times (date-str callback)
  "DATE-STR의 (만조 . 간조)를 CALLBACK에 전달. 실패 시 nil."
  (let ((cached (alist-get date-str hy/--tide-cache nil nil #'string=)))
    (if cached
        (funcall callback cached)
      (hy/--fetch-async
       (format "https://apis.data.go.kr/1192136/tideFcstHghLw/GetTideFcstHghLwApiService?serviceKey=%s&obsCode=%s&reqDate=%s&type=json&numOfRows=5"
               kasi-api-key nokdong-tide-obs-code date-str)
       (lambda (buffer)
         (let ((result
                (and buffer
                     (ignore-errors
                       (with-current-buffer buffer
                         (when-let* ((parsed (nokdong-tide-parse-json (hy/--response-body)))
                                     (data (plist-get parsed :data)))
                           (nokdong-tide-format-tide-times data date-str)))))))
           (when result
             (push (cons date-str result) hy/--tide-cache)
             (setq hy/--tide-cache (seq-take hy/--tide-cache 7)))
           (funcall callback result)))))))

(defun hy/format-tide-info (days-offset callback)
  "DAYS-OFFSET일 뒤의 음력과 조석을 함께 조회.
둘 다 도착하면 CALLBACK에 plist (:lunar L :muldae S :tide S) 전달."
  (let* ((decoded (decode-time (time-add (current-time) (days-to-time days-offset))))
         (year (format "%04d" (nth 5 decoded)))
         (month (format "%02d" (nth 4 decoded)))
         (day (format "%02d" (nth 3 decoded)))
         (date-str (concat year month day)))
    ;; API 키는 음력 조회에서 읽히므로 음력을 먼저 요청
    (let (lunar tide (remaining 2))
      (cl-labels
          ((part-done ()
             (when (zerop (setq remaining (1- remaining)))
               (funcall
                callback
                (list :lunar lunar
                      :muldae (if lunar
                                  (let ((m (hy/calculate-muldae (plist-get lunar :day))))
                                    (if (zerop m) "조금" (format "%d물" m)))
                                "물때 정보 없음")
                      :tide (if tide
                                (format "- 간조: %s\n- 만조: %s"
                                        (if (string-empty-p (cdr tide)) "정보 없음" (cdr tide))
                                        (if (string-empty-p (car tide)) "정보 없음" (car tide)))
                              "- 조석 정보 조회 실패"))))))
        (kasi-get-lunar-date year month day
                             (lambda (r) (setq lunar r) (part-done)))
        (nokdong-tide-fetch-tide-times date-str
                                       (lambda (r) (setq tide r) (part-done)))))))


;; ======================================
;;; Weather Functions
;; ======================================
(defun hy/--format-weather-inline (dom)
  "Extract and format weather for inline display in date line.
정규식 필터링으로 도양읍과 북부동 모두 파싱."
  (when-let* ((weekly-forecast (dom-by-class dom "week_item"))
              (day (car weekly-forecast))
              (weather-elem (car (dom-by-class day "weather")))
              (weather-raw (dom-texts weather-elem))
              (weather-clean (replace-regexp-in-string "[ \t\n\r]+" " " weather-raw))
              (weather-normalized (string-trim weather-clean))
              (lowest-elem (car (dom-by-class day "lowest")))
              (highest-elem (car (dom-by-class day "highest")))
              (lowest (string-trim (string-replace "최저기온" "" (dom-texts lowest-elem))))
              (highest (string-trim (string-replace "최고기온" "" (dom-texts highest-elem)))))
    
    (let* ((yesterday-day (nth 1 weekly-forecast))
           (yesterday-highest-elem (car (dom-by-class yesterday-day "highest")))
           (yesterday-high (if yesterday-highest-elem
                               (string-to-number 
                                (string-trim (string-replace "최고기온" "" (dom-texts yesterday-highest-elem))))
                             (string-to-number highest)))
           (today-high (string-to-number highest))
           (temp-diff (- today-high yesterday-high))
           (comparison (cond
                        ((> temp-diff 0) (format "%d° 높아요" temp-diff))
                        ((< temp-diff 0) (format "%d° 낮아요" (abs temp-diff)))
                        (t "어제와 같아요"))))
      (format hy-weather-format-template weather-normalized lowest highest comparison))))


(defun hy/--format-weekly-weather (dom)
  "Extract and format weekly weather forecast from DOM.
요일 이름 뒤에 숨은 많은 공백 제거."
  (when-let* ((weekly-forecast (dom-by-class dom "week_item"))
              (weekly-data (mapcar 
                            (lambda (day)
                              (let* ((date-raw (dom-texts (dom-by-class day "date")))
                                     (date-clean (replace-regexp-in-string "[ \t\n\r]+" " " date-raw))
                                     (date (string-trim date-clean))
                                     
                                     (weather-raw (dom-texts (dom-by-class day "weather")))
                                     (weather-clean (replace-regexp-in-string "[ \t\n\r]+" " " weather-raw))
                                     (weather (string-trim weather-clean))
                                     
                                     (lowest (string-trim (string-replace "최저기온" "" 
                                                                          (dom-texts (dom-by-class day "lowest")))))
                                     (highest (string-trim (string-replace "최고기온" "" 
                                                                          (dom-texts (dom-by-class day "highest"))))))
                                ;; 이쁘게 한 칸 공백만 두고 결합
                                (format "- %s: %s, 최저/최고 %s/%s" date weather lowest highest)))
                            (seq-take (cdr weekly-forecast) 4))))
    (string-join weekly-data "\n")))


(defun hy/--get-weather-info (location callback)
  "LOCATION의 (오늘 . 주간) 날씨를 CALLBACK에 전달. 실패 시 nil. 5분 캐시."
  (if (and hy/--weather-cache
           (string= (cadr hy/--weather-cache) location)
           (< (- (float-time) (car hy/--weather-cache)) 300))
      (funcall callback (cddr hy/--weather-cache))
    (hy/--fetch-async
     (format "https://search.naver.com/search.naver?where=nexearch&sm=top_hty&fbm=0&ie=utf8&query=%s%%20날씨"
             (url-hexify-string location))
     (lambda (buffer)
       (let ((result
              (and buffer
                   (ignore-errors
                     (with-current-buffer buffer
                       (goto-char (point-min))
                       (when (re-search-forward "^$" nil t)
                         (let* ((dom (libxml-parse-html-region (point) (point-max)))
                                (today (hy/--format-weather-inline dom))
                                (weekly (hy/--format-weekly-weather dom)))
                           (and today weekly (cons today weekly)))))))))
         (when result
           (setq hy/--weather-cache (cons (float-time) (cons location result))))
         (funcall callback result))))))


;; ======================================
;;; Helper Functions
;; ======================================
(defun get-random-quote-from-creading ()
  "Extract a random quote from cReading.org file."
  (unless (file-exists-p hy/f-read)
    (error "cReading.org not found at %s" hy/f-read))
  (with-temp-buffer
    (insert-file-contents hy/f-read)
    (let (quotes)
      (goto-char (point-min))
      (while (re-search-forward "^\\* \\(.+\\)" nil t)
        (let* ((title (match-string 1))
               (start (point))
               (end (save-excursion
                      (if (re-search-forward "^\\* " nil t)
                          (match-beginning 0)
                        (point-max))))
               (content (string-trim (buffer-substring-no-properties start end))))
          (push (cons title content) quotes)))
      (if quotes
          (let* ((quote (nth (random (length quotes)) quotes))
                 (raw-result (format "%s\n%s" (car quote) (cdr quote))))
            (string-trim-right raw-result "[ \t\n*]+"))
        "No quotes found in cReading.org"))))


(defun hy/format-agenda-string ()
  "Get formatted 3-day agenda with bullets, removing trailing empty lines."
  (with-temp-buffer
    (org-agenda-list 5)
    (goto-char (point-min))
    (forward-line 1)
    (beginning-of-line)
    (let ((content (buffer-substring-no-properties (point) (point-max))))
      (replace-regexp-in-string "^" "- " (string-trim-right content)))))


;; ======================================
;;; Display Helpers
;; ======================================
(defun hy/--show-text (buffer text)
  "BUFFER의 내용을 TEXT로 바꾸되 커서 위치는 유지."
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (let ((pos (point))
            (inhibit-read-only t))
        (erase-buffer)
        (insert text)
        (goto-char (min pos (point-max)))
        (dolist (win (get-buffer-window-list buffer nil t))
          (set-window-point win (point)))))))

(defun hy/--popup (name)
  "q로 닫는 NAME 버퍼를 만들어 반환."
  (let ((buffer (get-buffer-create name)))
    (with-current-buffer buffer
      (let ((map (make-sparse-keymap)))
        (set-keymap-parent map (current-local-map))
        (define-key map (kbd "q") #'kill-current-buffer)
        (use-local-map map)))
    buffer))

(defun hy/--indent (prefix text)
  "TEXT의 각 줄 앞에 PREFIX를 붙임."
  (replace-regexp-in-string "^" prefix text))

(defun hy/--quote-body (quote indent)
  "인용문 QUOTE를 제목과 INDENT한 본문으로 정리."
  (let ((lines (split-string quote "\n")))
    (concat (car lines) "\n"
            (mapconcat (lambda (line)
                         (format "%s%s\n" indent
                                 (if (string-prefix-p "-" line) line (concat "- " line))))
                       (seq-remove #'string-empty-p
                                   (mapcar #'string-trim (cdr lines)))
                       ""))))

;; ======================================
;;; Main Function
;; ======================================
(defun hy/--today-text (data)
  "DATA plist로 오늘 정보 화면 문자열을 만듦. 값이 `loading'이면 대기 표시."
  (let ((i4 "    ")
        (i8 "        ")
        (wait "불러오는 중…")
        (weather (plist-get data :weather))
        (today (plist-get data :today))
        (tomorrow (plist-get data :tomorrow)))
    (cl-flet ((tide-section (label info)
                (if (eq info 'loading)
                    (format "\n%s● 조석 (%s): %s\n" i4 label wait)
                  (format "\n%s● 조석 (%s): %s\n%s" i4 label (plist-get info :muldae)
                          (hy/--indent i8 (plist-get info :tide))))))
      (concat
       i8 (plist-get data :header) "\n\n"
       i4 (plist-get data :date)
       (if (eq today 'loading)
           (concat " " wait)
         (hy/--lunar-string (plist-get today :lunar)))
       "\n"
       (format "%s● 날씨: %s\n" i4 (plist-get data :location))
       (cond ((eq weather 'loading) (concat i8 wait))
             (weather (concat i8 (car weather) "\n" (hy/--indent i8 (cdr weather))))
             (t (concat i8 "날씨 조회 실패")))
       (tide-section "오늘" today)
       (tide-section "내일" tomorrow)
       (format "\n%s● 일정\n" i4)
       (hy/--indent i8 (plist-get data :agenda))
       (format "\n%s● 글말: " i4)
       (hy/--quote-body (plist-get data :quote) i8)))))

(defun hy/todays-pop ()
  "오늘과 내일의 정보를 팝업 버퍼에 표시. 네트워크 정보는 도착하는 대로 채움."
  (interactive)
  (let* ((location hy-weather-location)
         (data (list :header (hy/emacs-copyright)
                     :date (format-time-string "● 오늘: %Y-%m-%d (%a) /")
                     :location location
                     :agenda (hy/format-agenda-string)
                     :quote (get-random-quote-from-creading)
                     :weather 'loading
                     :today 'loading
                     :tomorrow 'loading))
         (buffer (hy/--popup "*Today info*")))
    (cl-flet ((update (key value)
                (plist-put data key value)
                (hy/--show-text buffer (hy/--today-text data))))
      (hy/--show-text buffer (hy/--today-text data))
      (switch-to-buffer buffer)
      (goto-char (point-min))
      (forward-line 1)
      (hy/--get-weather-info location (lambda (r) (update :weather r)))
      (hy/format-tide-info 0 (lambda (r) (update :today r)))
      (hy/format-tide-info 1 (lambda (r) (update :tomorrow r))))))


;; ======================================
;;; Standalone Commands
;; ======================================
(defun hy/show-lunar-date ()
  "음력 날짜와 물때를 미니버퍼에 표시합니다."
  (interactive)
  (message "음력 조회 중…")
  (hy/format-tide-info
   0 (lambda (info)
       (message "%s (%s)"
                (hy/--lunar-string (plist-get info :lunar))
                (plist-get info :muldae)))))


(defun hy/show-tide-info ()
  "오늘과 내일의 조석 정보를 별도 버퍼에 표시합니다."
  (interactive)
  (let ((buffer (hy/--popup "*Tide Info*"))
        (days (list :today nil :tomorrow nil)))
    (cl-labels
        ((section (label info)
           (if info
               (format "● 조석 (%s): %s\n%s" label
                       (plist-get info :muldae) (plist-get info :tide))
             (format "● 조석 (%s): 불러오는 중…" label)))
         (render ()
           (hy/--show-text buffer
                           (concat (section "오늘" (plist-get days :today)) "\n\n"
                                   (section "내일" (plist-get days :tomorrow))))))
      (render)
      (switch-to-buffer buffer)
      (hy/format-tide-info 0 (lambda (r) (plist-put days :today r) (render)))
      (hy/format-tide-info 1 (lambda (r) (plist-put days :tomorrow r) (render))))))


(defun hy/show-random-quote ()
  "글말(cReading.org)에서 무작위 인용문을 별도 버퍼에 표시합니다."
  (interactive)
  (let* ((quote (get-random-quote-from-creading))
         (buffer (get-buffer-create "*Random Quote*")))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert "● 글말\n\n")
        (let* ((lines (split-string quote "\n"))
               (title (car lines))
               (content-lines (cdr lines)))
          (insert (format "  %s\n" title))
          (dolist (line content-lines)
            (let ((trimmed (string-trim line)))
              (unless (string-empty-p trimmed)
                (insert (format "  %s\n"
                                (if (string-prefix-p "-" trimmed)
                                    trimmed
                                  (concat "- " trimmed))))))))
        (goto-char (point-min))
        (let ((map (make-sparse-keymap)))
          (set-keymap-parent map (current-local-map))
	  (define-key map (kbd "q") #'kill-current-buffer)
          (define-key map (kbd "r")
            (lambda () (interactive) (hy/show-random-quote)))
          (use-local-map map))))
    (switch-to-buffer buffer)))


(defun hy/show-weather (&optional location)
  "날씨 정보를 별도 버퍼에 표시.
   하단 미니버퍼에서 도양읍과 북부동 중 선택."
  (interactive
   (list (completing-read "지역 선택 (기본 도양읍): "
                          '("도양읍" "북부동") nil t nil nil "도양읍")))
  ;; 사용자가 선택한 지역을 실시간 반영
  (setq hy-weather-location (or location hy-weather-location))
  (let ((loc hy-weather-location)
        (buffer (hy/--popup "*Weather Info*")))
    (with-current-buffer buffer
      (local-set-key (kbd "r")
                     (lambda () (interactive)
                       (setq hy/--weather-cache nil)
                       (hy/show-weather hy-weather-location))))
    (hy/--show-text buffer (format "● 날씨: %s\n\n  불러오는 중…\n" loc))
    (switch-to-buffer buffer)
    (hy/--get-weather-info
     loc
     (lambda (data)
       (hy/--show-text
        buffer
        (format "● 날씨: %s\n\n%s\n" loc
                (if data
                    (concat "  " (car data) "\n\n" (hy/--indent "  " (cdr data)))
                  "  날씨 정보를 가져오지 못했습니다.")))))))

;; 데이터 호환성을 위한 캐시 초기화
(setq hy/--weather-cache nil)

(provide 'hy-todays-pop)
;;; hy-todays-pop.el ends here
