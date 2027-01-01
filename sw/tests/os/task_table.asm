; The task table that main builds (docs/os.md 3e, 9f): `tasks` is a vector
; of 4 vectors with 12 words each. The table of programs here has two
; programs, so tasks 0 and 1 can run (state 1) and tasks 2 and 3 are empty
; (state 0). Slots 5 and 7 are not used and not checked. Only the first
; task runs, so tasks 1 to 3 still have the values from main; for task 0,
; the slots that a switch may change (0 to 8) are not checked.
; Stack: -1 (0xfffffff8) if all is well, or the first wrong word and then
; 100 * task + slot, both as FIXNUMs (8 times the number). Only 6 (0x30):
; EPC of task 1 or 2 is wrong.
; end: halt
; expect: stack  0xfffffff8
nyan.start:
        pushraw nyan.vars
        wrreg gb
nyan.next:
        load_abs nyan.p         ; the next check: task, slot, answer
        load_32
        pushnil
        eq
        brtrue nyan.done
        call nyan.get, 0        ; the word in the table
        dup
        load_abs nyan.p
        pushraw 8
        radd
        load_32
        eq
        brnil nyan.bad          ; word
        drop
        load_abs nyan.p
        pushraw 12
        radd
        store_abs nyan.p
        jmp nyan.next
nyan.done:                      ; EPC: compare with the table of programs
        call nyan.epc, 0
        halt
nyan.bad:                       ; word
        load_abs nyan.p
        load_32                 ; task
        call nyan.code, 1
        halt

; tasks[task][slot]
nyan.get:
        pushraw os.globals
        pushraw t.os.tasks
        radd
        load_32
        load_abs nyan.p
        load_32
        objref
        load_abs nyan.p
        pushraw 4
        radd
        load_32
        objref
        ret

; 100 * task + slot, without a multiply instruction
nyan.code:
        load_abs nyan.p
        pushraw 4
        radd
        load_32                 ; slot
nyan.code.loop:
        ldarg 0
        pushi 0
        eq
        brtrue nyan.code.end
        pushi 100
        fxadd
        ldarg 0
        pushi 1
        fxsub
        starg 0
        jmp nyan.code.loop
nyan.code.end:
        ret

; slot 6 (EPC) of tasks 1 and 2
nyan.epc:
        pushraw os.globals
        pushraw t.os.tasks
        radd
        load_32
        pushi 1
        objref
        pushi 6
        objref
        fixraw
        pushraw nyan.other
        req
        brnil nyan.epc.bad
        pushraw os.globals
        pushraw t.os.tasks
        radd
        load_32
        pushi 2
        objref
        pushi 6
        objref
        pushi 0
        eq
        brnil nyan.epc.bad
        pushi -1
        ret
nyan.epc.bad:
        pushi 6
        ret

nyan.other:
        halt

programs.table:
        .word nyan.start, nyan.other, 0, 0

nyan.p: .word nyan.checks
nyan.vars:
        .word 0
; Three words for each check: task, slot, answer (8 times the number;
; 6 is NIL).
nyan.checks:
        .word 0, 72, 0x80000            ; task 0 stack start
        .word 0, 80, 0x84000            ; task 0 heap start
        .word 0, 88, 8                  ; task 0 state
        .word 8, 0, 0x88000             ; task 1 SP
        .word 8, 8, 0                   ; task 1 FP
        .word 8, 16, 0x8c000            ; task 1 HP
        .word 8, 24, 0x98000            ; task 1 HL
        .word 8, 32, 6                  ; task 1 ENV
        .word 8, 72, 0x88000            ; task 1 stack start
        .word 8, 80, 0x8c000            ; task 1 heap start
        .word 8, 88, 8                  ; task 1 state
        .word 16, 0, 0x98000            ; task 2 SP
        .word 16, 8, 0                  ; task 2 FP
        .word 16, 16, 0xa0000           ; task 2 HP
        .word 16, 24, 0xb8000           ; task 2 HL
        .word 16, 32, 6                 ; task 2 ENV
        .word 16, 72, 0x98000           ; task 2 stack start
        .word 16, 80, 0xa0000           ; task 2 heap start
        .word 16, 88, 0                 ; task 2 state
        .word 24, 0, 0xb8000            ; task 3 SP
        .word 24, 8, 0                  ; task 3 FP
        .word 24, 16, 0xbc000           ; task 3 HP
        .word 24, 24, 0xc0000           ; task 3 HL
        .word 24, 32, 6                 ; task 3 ENV
        .word 24, 72, 0xb8000           ; task 3 stack start
        .word 24, 80, 0xbc000           ; task 3 heap start
        .word 24, 88, 0                 ; task 3 state
        .word 6                         ; end
