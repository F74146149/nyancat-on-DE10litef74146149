; A system call number that is not a FIXNUM ends only the task that
; made the call (docs/os.md 4d, 8c). Task 0 goes on and halts.
; Stack: 1 if task 1 made the call once, 0 if it did not go on after it,
; and the state of task 1 in the task table: 2 (0x10), ended.
; end: halt
; expect: stack  0x00000001 0x00000000 0x00000010
nyan.start:
        load_abs t.rounds
        pushraw 1
        radd
        store_abs t.rounds
        pushi 0
        call rt.syscall0, 1
        drop
        load_abs t.rounds
        pushraw 5
        rult
        brtrue nyan.start
        load_abs t.mark
        load_abs t.went_on
        pushraw os.globals
        pushraw t.os.tasks
        radd
        load_32
        pushi 1
        objref
        pushi 11
        objref
        halt
one.start:
        load_abs t.mark
        pushraw 1
        radd
        store_abs t.mark
        pushnil
        call rt.syscall0, 1
        drop
one.bad:
        pushraw 1
        store_abs t.went_on
        jmp one.bad
programs.table:
        .word nyan.start, one.start, 0, 0
t.rounds:  .word 0
t.mark:    .word 0
t.went_on: .word 0
