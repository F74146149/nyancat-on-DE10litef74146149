; A fault before the first task has started: there is no task to end, so
; fault_handler must stop the machine with the cause of the fault
; (docs/os.md 4d). Here main faults with TYPE_ERROR (1) while `tasks` is
; still #nil, so an end-task that uses the table gives a nested fault.
; with: os.lisp
; end: halt
; expect: cause  0x00000001
; expect: status 0x00000002
(define (main)
  (set-trap-handler 1 fault_handler)
  (car #nil))
