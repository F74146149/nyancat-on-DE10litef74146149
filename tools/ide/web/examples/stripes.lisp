; 16 色的橫條紋，每畫完一張往上捲一格。
;
; frame buffer 從 0x100000 開始：一行 20 個字，一個字是橫向 8 個像素，
; 每個像素 4 bit（16 色調色盤）。一個字有 32 bit，放不進 29 bit 的整數，
; 所以用 (mem-set2! 位址 高16位元 低16位元) 寫。顏色 c 重複 4 次是 c × #x1111。
;
; 畫完一張寫 0xFF48 請求交換，再等 bit 0 變回 0（vblank 換好了）。

(define fb #x100000)

(define (fill-row y color)
  (let ((addr (+ fb (* 80 y)))
        (w (* color #x1111))
        (i 0))
    (while (< i 20)
      (mem-set2! (+ addr (* 4 i)) w w)
      (set! i (+ i 1)))))

(define (show-frame)
  (mem-set! #xFF48 0)
  (while (= (logand (mem-ref #xFF48) 1) 1)
    #nil))

(define (main)
  (let ((t 0))
    (while #t
      (let ((y 0))
        (while (< y 120)
          (fill-row y (mod (+ (/ y 8) t) 16))
          (set! y (+ y 1))))
      (show-frame)
      (set! t (+ t 1)))))
