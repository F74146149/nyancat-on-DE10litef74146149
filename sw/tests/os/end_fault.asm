; Tasks that fault end, and the others keep running (docs/os.md 4d). Task 0
; counts and yields. Task 1 faults with TYPE_ERROR, task 2 with BOUNDS and
; task 3 with UNIMPL (`/`, which the CPU does not have). Each writes a mark first. No task
; that ended runs again: its mark would go up a second time if it started
; again, and the word after the fault would be written if it went on.
; Stack: marks of tasks 1, 2, 3 (1 each), the "went on" word (0), and the
; states in the task table as FIXNUMs: 1 for task 0, 2 for the others.
; end: halt
; expect: stack  0x00000001 0x00000001 0x00000001 0x00000000 0x00000008 0x00000010 0x00000010 0x00000010
nyan.start:
        load_abs t.rounds
        pushraw 1
        radd
        store_abs t.rounds
        pushi 0
        call rt.syscall0, 1
        drop
        load_abs t.rounds
        pushraw 20
        rult
        brtrue nyan.start
        load_abs t.mark1
        load_abs t.mark2
        load_abs t.mark3
        load_abs t.went_on
        pushi 0
        call t.state, 1
        pushi 1
        call t.state, 1
        pushi 2
        call t.state, 1
        pushi 3
        call t.state, 1
        halt

t.state:                        ; slot 11 of the task
        pushraw os.globals
        pushraw t.os.tasks
        radd
        load_32
        ldarg 0
        objref
        pushi 11
        objref
        ret

one.start:
        load_abs t.mark1
        pushraw 1
        radd
        store_abs t.mark1
        pushnil
        car                     ; TYPE_ERROR
        jmp t.bad
two.start:
        load_abs t.mark2
        pushraw 1
        radd
        store_abs t.mark2
        pushi 2
        pushi 0
        call rt.make_vector, 2
        pushi 2
        objref                  ; BOUNDS
        jmp t.bad
three.start:
        load_abs t.mark3
        pushraw 1
        radd
        store_abs t.mark3
        pushi 6
        pushi 7
        fxdiv                   ; UNIMPL
        jmp t.bad
t.bad:
        pushraw 1
        store_abs t.went_on
        jmp t.bad

programs.table:
        .word nyan.start, one.start, two.start, three.start
t.rounds:  .word 0
t.mark1:   .word 0
t.mark2:   .word 0
t.mark3:   .word 0
t.went_on: .word 0
