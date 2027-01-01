; (use-os-globals) and (enable-interrupts) (docs/os.md 9b, 9e).
; clobber-gb sets another GB first; without (use-os-globals) after it, the
; variables here would be read from the wrong place.
; Stack: 0 if all is well, or the number of the first check that failed.
; end: halt
; expect: stack  0x00000000
(extern (use-os-globals) sys.use_os_globals)
(extern (enable-interrupts) sys.enable_interrupts)
(extern (clobber-gb) t.clobber_gb)
(extern (get-status) t.get_status)

(define n 0)
(define failed 0)
(define (check ok)
  (set! n (+ n 1))
  (if (and (not ok) (= failed 0)) (set! failed n)))
(define g 1234)

(define (main)
  (clobber-gb)
  (let ((r (use-os-globals)))
    (check (eq? r #nil))                  ; 1
    (check (= g 1234)))                   ; 2
  (check (= (get-status) 0))              ; 3   off after reset
  (check (eq? (enable-interrupts) #nil))  ; 4
  (check (= (get-status) 1))              ; 5   IE is bit 0
  failed)
