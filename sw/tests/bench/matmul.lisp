; Matrix multiplication, to measure what a hardware `fxmul` gains.
;
; C = A x B, 16 x 16, repeated `repeat` times. The elements are between -128
; and 127, like the weights of a small language model with 8-bit weights.
; A matrix is one vector: element (row, col) is at 16 x row + col. The indices
; only go up by 1 or by 16, so the only multiplication is the one in `dot`.
;
; LEDR0 is on while it multiplies. Then the six displays show the low 24 bits
; of a checksum of C, and the CPU halts (LEDR9 on).
;
; bench.py makes two versions from this file. "after" is this file as it is.
; "before" calls the software `mul` of mul.asm in place of `*`, for a CPU
; without `fxmul`. Nothing here allocates after the three vectors.

(extern (make-vector n x) rt.make_vector)
(extern (xorshift s) rt.xorshift)
(extern (mul a b) bench.mul)
(extern (finish x) bench.finish)

(define repeat 256)
(define rows 16)            ; how many rows of C to compute
(define seed 1)

(define (fill-random v)
  (let ((i 0))
    (while (< i 256)
      (set! seed (xorshift seed))
      (vector-set! v i (- (logand seed 255) 128))
      (set! i (+ i 1)))))

; The sum of k products: a row of A from ia, a column of B from ib.
(define (dot a b ia ib k sum)
  (if (= k 0)
      sum
      (dot a b (+ ia 1) (+ ib 16) (- k 1)
           (+ sum (* (vector-ref a ia) (vector-ref b ib))))))

(define (matmul a b c)
  (let ((row 0) (col 0) (end (shl rows 4)))
    (while (< row end)
      (set! col 0)
      (while (< col 16)
        (vector-set! c (+ row col) (dot a b row col 16 0))
        (set! col (+ col 1)))
      (set! row (+ row 16)))))

(define (checksum c)
  (let ((i 0) (sum 1))
    (while (< i 256)
      (set! sum (logxor (xorshift sum) (vector-ref c i)))
      (set! i (+ i 1)))
    sum))

(define (main)
  (let ((a (make-vector 256 0))
        (b (make-vector 256 0))
        (c (make-vector 256 0))
        (n repeat))
    (fill-random a)
    (fill-random b)
    (mem-set! #xFF08 1)
    (while (> n 0)
      (matmul a b c)
      (set! n (- n 1)))
    (mem-set! #xFF08 0)
    (finish (checksum c))))
