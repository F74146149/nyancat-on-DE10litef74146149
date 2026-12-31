; (saved-ref i) and (saved-set! i v) (docs/os.md 9e).
; The words are also read with mem-ref and peek, so an error that is the
; same in both functions is found: every word is raw, except 4 (ENV), which
; is a tagged value and must not be converted.
; Stack: 0 if all is well, or the number of the first check that failed.
; end: halt
; expect: stack  0x00000000
(extern (saved-ref i) sys.saved_ref)
(extern (saved-set! i v) sys.saved_set)
(extern (peek addr) sys.peek)
(extern (poke! addr v) sys.poke)
(extern (saved-area) t.saved_area)

(define n 0)
(define failed 0)
(define (check ok)
  (set! n (+ n 1))
  (if (and (not ok) (= failed 0)) (set! failed n)))

(define (slot i) (+ (saved-area) (shl i 2)))

; Write i, read it back, and look at the raw word.
(define (round-trip i v)
  (check (eq? (saved-set! i v) #nil))
  (check (= (saved-ref i) v))
  (check (= (mem-ref (slot i)) v)))

(define (main)
  (round-trip 0 #x10000)              ; 1-3    SP
  (round-trip 1 101)                  ; 4-6    FP
  (round-trip 2 102)                  ; 7-9    HP
  (round-trip 3 103)                  ; 10-12  HL
  (round-trip 6 106)                  ; 13-15  EPC
  (round-trip 8 108)                  ; 16-18  GB
  (check (eq? (saved-set! 4 #t) #nil)) ; 19    ENV
  (check (eq? (saved-ref 4) #t))      ; 20
  (check (eq? (peek (slot 4)) #t))    ; 21
  (saved-set! 4 #nil)
  (check (eq? (saved-ref 4) #nil))    ; 22
  (let ((p (cons 7 8)))
    (saved-set! 4 p)
    (check (eq? (saved-ref 4) p)))    ; 23     a pointer stays the same
  (check (= (saved-ref 0) #x10000))   ; 24     the others did not change
  (check (= (saved-ref 1) 101))       ; 25
  (check (= (saved-ref 2) 102))       ; 26
  (check (= (saved-ref 3) 103))       ; 27
  (check (= (saved-ref 6) 106))       ; 28
  (check (= (saved-ref 8) 108))       ; 29
  failed)
