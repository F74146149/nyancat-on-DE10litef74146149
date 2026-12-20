; LEDR 是往上數的二進位計數器，HEX0 有一段繞著轉。
; 在 Board 撥 SW，撥得越多數得越慢（每一步等 SW × 100 圈）。
;
; I/O 暫存器的位址見 docs/interfaces.md：
;   0xFF00 SW（讀）  0xFF08 LEDR（寫）  0xFF10–0xFF24 HEX0–HEX5（寫，0 是亮）

(define (wait n)
  (let ((i 0))
    (while (< i n)
      (set! i (+ i 1)))))

(define (main)
  (let ((count 0) (seg 0))
    (while #t
      (mem-set! #xFF08 (logand count #x3FF))        ; LEDR
      (mem-set! #xFF10 (logxor #xFF (shl 1 seg)))   ; HEX0：只亮第 seg 段
      (set! count (+ count 1))
      (set! seg (if (= seg 5) 0 (+ seg 1)))
      (wait (+ 1 (* 100 (mem-ref #xFF00)))))))
