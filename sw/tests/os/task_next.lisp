; (next-task) returns the next task that can run (state 1 in slot 11),
; starting with the one after curr_task and going round from 3 to 0. The
; current task itself comes last. If no task can run, it returns -1.
; Stack: 0 if all is well, or the number of the first check that failed.
; with: os.lisp
; end: halt
; expect: stack  0x00000000
(define n 0)
(define failed 0)
(define (check ok)
  (set! n (+ n 1))
  (if (and (not ok) (= failed 0)) (set! failed n)))

(define (state i s) (vector-set! (vector-ref tasks i) 11 s))
(define (states a b c d) (state 0 a) (state 1 b) (state 2 c) (state 3 d))
(define (next-after i)
  (set! curr_task i)
  (next-task))

(define (main)
  (set! tasks (make-vector 4 0))
  (vector-set! tasks 0 (make-vector 12 0))
  (vector-set! tasks 1 (make-vector 12 0))
  (vector-set! tasks 2 (make-vector 12 0))
  (vector-set! tasks 3 (make-vector 12 0))
  (states 1 1 1 1)
  (check (= (next-after 0) 1))     ; 1   all can run: 0 1 2 3 0
  (check (= (next-after 1) 2))     ; 2
  (check (= (next-after 2) 3))     ; 3
  (check (= (next-after 3) 0))     ; 4
  (states 1 0 1 0)
  (check (= (next-after 0) 2))     ; 5   skip the empty ones
  (check (= (next-after 2) 0))     ; 6
  (states 1 0 0 0)
  (check (= (next-after 0) 0))     ; 7   only itself
  (states 0 0 0 1)
  (check (= (next-after 3) 3))     ; 8
  (states 2 1 0 2)
  (check (= (next-after 0) 1))     ; 9   2 = ended: never chosen
  (check (= (next-after 1) 1))     ; 10
  (states 0 2 0 2)
  (check (= (next-after 0) -1))    ; 11  none
  (check (= (next-after 3) -1))    ; 12
  failed)
