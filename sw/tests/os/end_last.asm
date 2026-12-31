; Every task ends, one after the other; the machine stops only when no task
; can run (docs/os.md 4d). Task 0 faults first with TYPE_ERROR (1), then
; task 1 runs 10 more rounds, with yields, and faults with BOUNDS (4). The
; machine stops with the cause of the last one, still in the trap.
; end: halt
; expect: cause  0x00000004
; expect: status 0x00000003
nyan.start:
        pushnil
        car                     ; TYPE_ERROR
        jmp nyan.start
one.start:
        load_abs t.rounds
        pushraw 1
        radd
        store_abs t.rounds
        pushi 0
        call rt.syscall0, 1
        drop
        load_abs t.rounds
        pushraw 10
        rult
        brtrue one.start
        pushi 1
        pushi 0
        call rt.make_vector, 2
        pushi 5
        objref                  ; BOUNDS
        jmp one.start
programs.table:
        .word nyan.start, one.start, 0, 0
t.rounds: .word 0
