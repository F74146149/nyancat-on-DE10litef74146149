; (save-task i) copies the save area to the vector of task i, and
; (load-task i) copies it back (docs/os.md 9f). There is only one save area,
; so the slot numbers do not depend on i. Tasks 1 and 2 are used, because
; with task 0 a wrong `+ i` has no effect.
; Stack: 0 if all is well, or the number of the first check that failed.
; with: os.lisp
; end: halt
; expect: stack  0x00000000
(define n 0)
(define failed 0)
(define (check ok)
  (set! n (+ n 1))
  (if (and (not ok) (= failed 0)) (set! failed n)))

; Fill the save area with base + slot. ENV gets a tagged value.
(define (fill base env)
  (saved-set! 0 base)
  (saved-set! 1 (+ base 1))
  (saved-set! 2 (+ base 2))
  (saved-set! 3 (+ base 3))
  (saved-set! 4 env)
  (saved-set! 6 (+ base 6))
  (saved-set! 8 (+ base 8)))

(define (check-area base env)
  (check (= (saved-ref 0) base))          ; +1 SP
  (check (= (saved-ref 1) (+ base 1)))    ; +2 FP
  (check (= (saved-ref 2) (+ base 2)))    ; +3 HP
  (check (= (saved-ref 3) (+ base 3)))    ; +4 HL
  (check (eq? (saved-ref 4) env))         ; +5 ENV
  (check (= (saved-ref 6) (+ base 6)))    ; +6 EPC
  (check (= (saved-ref 8) (+ base 8))))   ; +7 GB

(define (check-fixed i)
  (let ((v (vector-ref tasks i)))
    (check (= (vector-ref v 9) 7009))
    (check (= (vector-ref v 10) 7010))
    (check (= (vector-ref v 11) 7011))))

(define (new-task)
  (let ((v (make-vector 12 0)))
    (vector-set! v 9 7009)
    (vector-set! v 10 7010)
    (vector-set! v 11 7011)
    v))

(define (main)
  (set! tasks (make-vector 4 0))
  (vector-set! tasks 0 (new-task))
  (vector-set! tasks 1 (new-task))
  (vector-set! tasks 2 (new-task))
  (vector-set! tasks 3 (new-task))
  (fill 1000 #t)
  (save-task 1)
  (check-area 1000 #t)      ; 1-7    saving does not change the save area
  (fill 2000 #nil)
  (save-task 2)
  (fill 3000 #t)
  (load-task 1)
  (check-area 1000 #t)      ; 8-14   task 1 comes back
  (load-task 2)
  (check-area 2000 #nil)    ; 15-21  task 2 comes back
  (load-task 1)
  (check-area 1000 #t)      ; 22-28  loading does not change the vector
  (check-fixed 1)           ; 29-31  slots 9 to 11 stay the same
  (check-fixed 2)           ; 32-34
  failed)
