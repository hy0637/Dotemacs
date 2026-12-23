;;; early-init.el --- Early initialization -*- lexical-binding: t -*-
;; Server mode
;;
;; ======================================
;;; GC 최적화 (부팅 속도 극대화)
;; ======================================
(setq gc-cons-threshold most-positive-fixnum   ; 시작 중 GC 중지
      gc-cons-percentage 0.6
      read-process-output-max (* 4 1024 1024))  ; 4MB

;; 파일 핸들러 임시 비활성화 (시작 성능 향상)
(defvar hy--file-name-handler-alist file-name-handler-alist)
(setq file-name-handler-alist nil)

;; 시작 후 복원 (시작 중 추가된 핸들러는 보존, 명시적 GC는 하지 않음)
(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold (* 32 1024 1024)  ; 32MB
                  gc-cons-percentage 0.1
                  file-name-handler-alist
                  (delete-dups (append file-name-handler-alist
                                       hy--file-name-handler-alist)))))

;; 낡은 .elc 대신 새로 고친 .el을 읽기
(setq load-prefer-newer t)

;; ======================================
;;; 성능 최적화
;; ======================================
(setq frame-inhibit-implied-resize t
      inhibit-compacting-font-caches t
      create-lockfiles nil
      ffap-machine-p-known 'reject   ; 네트워크 체크 비활성화
      ;; 입력·스크롤 반응성
      redisplay-skip-fontification-on-input t
      fast-but-imprecise-scrolling t
      bidi-inhibit-bpa t)
(setq-default bidi-paragraph-direction 'left-to-right)

;; ======================================
;;; UI 초기 설정 (창 깜빡임 방지)
;; ======================================
(setq inhibit-startup-message t
      inhibit-startup-screen t
      initial-scratch-message nil
      visible-bell t
      use-dialog-box nil
      use-file-dialog nil)

;; UI 요소 제거 (early-init에서 처리, 툴바가 켜졌다가 꺼지는 깜빡임 사라짐)
(push '(menu-bar-lines . 0) default-frame-alist)
(push '(tool-bar-lines . 0) default-frame-alist)
(push '(vertical-scroll-bars) default-frame-alist)

;; 좌우 여백 (0으로 바짝 붙였을 때 Org-mode 가독성이 답답하다면 두 줄 주석 처리)
(push '(left-fringe . 0) default-frame-alist)  
(push '(right-fringe . 0) default-frame-alist) 

;; 프레임 기본 크기 지정
(push '(width . 120) default-frame-alist)
(push '(height . 50) default-frame-alist)

;; ======================================
;;; Package 시스템
;; ======================================
;; 기본 활성화 + quickstart 파일 사용 (init.el에서 package-initialize 불필요)
(setq package-quickstart t)

;;; early-init.el ends here
