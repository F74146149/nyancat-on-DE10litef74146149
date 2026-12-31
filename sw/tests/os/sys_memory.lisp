; (peek addr) and (poke! addr v) copy a tagged word as it is (docs/os.md 8f).
; mem-ref reads the same word as a raw number, so FIXNUM 5 is 40 there.
; Stack: 0 if all is well, or the number of the first check that failed.
; end: halt
; expect: stack  0x00000000
(extern (peek addr) sys.peek)
(extern (poke! addr v) sys.poke)

(define n 0)
(define failed 0)
(define (check ok)
  (set! n (+ n 1))
  (if (and (not ok) (= failed 0)) (set! failed n)))

(define (main)
  (check (eq? (poke! #x14000 5) #nil))    ; 1
  (check (= (peek #x14000) 5))            ; 2
  (check (= (mem-ref #x14000) 40))        ; 3
  (poke! #x14004 #t)
  (check (eq? (peek #x14004) #t))         ; 4
  (check (= (peek #x14000) 5))            ; 5   the word before it
  (poke! #x14000 #nil)
  (check (eq? (peek #x14000) #nil))       ; 6
  (let ((p (cons 7 8)))
    (poke! #x14000 p)
    (check (eq? (peek #x14000) p)))       ; 7
  failed)
