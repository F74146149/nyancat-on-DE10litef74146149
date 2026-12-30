; Bad Apple 播放程式（SLM32 Lisp，延伸功能 X2）
;
; 從 SDRAM（0x0400_0000）讀取 scripts/badapple_pack.py 產生的 1-bpp 影格資料，
; 直接透過 runtime 的 fb-mono! 畫到目前 task 的背面 frame buffer，再等 vblank 交換。
;
; SDRAM 資料格式（小端序 32-bit word）：
;   0x0400_0000：frame_count（總影格數，低 16 bit 有效）
;   0x0400_0004 起：每張影格 2,400 bytes（120 行 × 每行 5 個字，1 bit/像素，MSB 在左）
;
; 全程不配置 heap，也不用乘法指令（每張位址直接加 2400），在 2 KB stack / 6 KB heap 下安全運作。

(extern (fb-mono! src y w h n fg bg) rt.fb_mono)
(extern (swap-request!) rt.swap_request)
(extern (swap-pending?) rt.swap_pending)

(define SDRAM_BASE  #x04000000)
(define FRAME_BASE  #x04000004)
(define FRAME_BYTES 2400)
(define SCREEN_H    120)
(define ROW_WORDS   5)
(define COLOR_WHITE 15)
(define COLOR_BLACK 0)

; 讀 SDRAM 開頭的 32-bit header，取低 16 bit 當作總影格數。
(define (read-frame-count)
  (let-word (hi lo) SDRAM_BASE
    lo))

; 請求畫面交換並等待下一次 vblank 生效。
(define (wait-swap)
  (swap-request!)
  (while (swap-pending?)
    #nil))

; 播放一輪（從第 0 張到第 count - 1 張）。
(define (play-once count)
  (let ((i 0)
        (addr FRAME_BASE))
    (while (< i count)
      (fb-mono! addr 0 0 SCREEN_H ROW_WORDS COLOR_WHITE COLOR_BLACK)
      (wait-swap)
      (set! addr (+ addr FRAME_BYTES))
      (set! i (+ i 1)))))

(define (main)
  (let ((count (read-frame-count)))
    (while (> count 0)
      (play-once count))))
