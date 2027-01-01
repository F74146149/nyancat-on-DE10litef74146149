; The task table, and save, load, switch and end of a task.
; lispc compiles one file, so this file is added after os.lisp first. The
; extern lines for both files are in os.lisp.

(define task_started #nil)
(define tasks #nil)
(define curr_task 0)

(define (wrap v d)
    (if (< v d) v
        (wrap (- v d) d)
    )
)

(define (init-vector i sp hp hl)
    (let (
            (vec (make-vector 12 0))
            (te  (task-entry i))
        )
        (vector-set! vec 0 sp)
        (vector-set! vec 2 hp)
        (vector-set! vec 3 hl)
        (vector-set! vec 4 #nil)
        (vector-set! vec 6 te)
        (vector-set! vec 9 sp)
        (vector-set! vec 10 hp)
        (vector-set! vec 11 (if (= te 0) 0 1))
        vec
    )
)

(define (save-task i)
    (vector-set! (vector-ref tasks i) 0 (saved-ref 0))
    (vector-set! (vector-ref tasks i) 1 (saved-ref 1))
    (vector-set! (vector-ref tasks i) 2 (saved-ref 2))
    (vector-set! (vector-ref tasks i) 3 (saved-ref 3))
    (vector-set! (vector-ref tasks i) 4 (saved-ref 4))
    (vector-set! (vector-ref tasks i) 6 (saved-ref 6))
    (vector-set! (vector-ref tasks i) 8 (saved-ref 8))
)
(define (load-task i)
    (saved-set! 0 (vector-ref (vector-ref tasks i) 0))
    (saved-set! 1 (vector-ref (vector-ref tasks i) 1))
    (saved-set! 2 (vector-ref (vector-ref tasks i) 2))
    (saved-set! 3 (vector-ref (vector-ref tasks i) 3))
    (saved-set! 4 (vector-ref (vector-ref tasks i) 4))
    (saved-set! 6 (vector-ref (vector-ref tasks i) 6))
    (saved-set! 8 (vector-ref (vector-ref tasks i) 8))
    (mem-set! #xFF40 i)
)
(define (next-task)
    (let loop ((x (wrap (+ curr_task 1) 4)) (left 4))
       (if (= left 0)
           -1
           (if ( = 1 ( vector-ref (vector-ref tasks x) 11 ) )
               x
               (loop (wrap (+ x 1) 4) (- left 1)))))
)

(define (switch-task)
    (save-task curr_task)
    (let ((new_task (next-task)))
        (set! curr_task new_task)
        (load-task new_task)
    )
)

(define (end-task)
    (if (not task_started) 2
        (begin
            (vector-set! (vector-ref tasks curr_task) 11 2)
            (let ((next_task (next-task)))
                (if (= -1 next_task) 2
                    (begin (set! curr_task next_task) (load-task next_task) 0)
                )
            )
        )
    )
)
