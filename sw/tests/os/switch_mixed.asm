; Two programs that call yield in every round, for 1000 rounds each. Vblanks
; also arrive, in the programs and during the system calls.
; Each program checks in every round that its stack, SP, FP, GB, globals,
; ENV, heap object, HP and HL are still its own.
; Stack: 0x5a50 and 0 if all is well. A program that finds an error halts
; with 0xbad0 plus its number on top.
; max-steps: 3000000
; end: halt
; expect: stack  0x00005a50 0x00000000
nyan.start:
        pushraw nyan.globals
        wrreg gb
        pushi 1
        pushi 5
        cons                    ; the first object in this task's heap
        dup
        stglobal 1
        wrreg env               ; ENV: any tagged value will do
        rdreg hp
        store_abs nyan.hp
        pushraw 23120
nyan.loop:                        ; 0x5a50
        load_abs t.count0
        pushraw 1
        radd
        store_abs t.count0
        pushi 0
        call rt.syscall0, 1
        pushnil
        eq
        brnil nyan.bad
        dup
        pushraw 23120
        req
        brnil nyan.bad            ; the word on the stack
        rdreg sp
        load_abs nyan.sp
        req
        brnil nyan.bad
        rdreg fp
        pushraw 0
        req
        brnil nyan.bad
        rdreg gb
        pushraw nyan.globals
        req
        brnil nyan.bad
        ldglobal 0
        pushi 100
        eq
        brnil nyan.bad
        rdreg env
        ldglobal 1
        eq
        brnil nyan.bad
        ldglobal 1
        car
        pushi 1
        eq
        brnil nyan.bad
        rdreg hp
        load_abs nyan.hp
        req
        brnil nyan.bad
        rdreg hl
        load_abs nyan.hl
        req
        brnil nyan.bad
        load_abs t.count1        ; both programs have run long enough?
        load_abs t.limit
        rult
        brtrue nyan.loop
        load_abs t.count0
        load_abs t.limit
        rult
        brtrue nyan.loop
        pushraw 0
        halt
nyan.bad:
        pushraw 47824
        halt
nyan.sp:  .word 0x10004
nyan.hp:  .word 0
nyan.hl:  .word 0x11000
nyan.globals:
        .word 800, 6

one.start:
        pushraw one.globals
        wrreg gb
        pushi 2
        pushi 6
        cons                    ; the first object in this task's heap
        dup
        stglobal 1
        wrreg env               ; ENV: any tagged value will do
        rdreg hp
        store_abs one.hp
        pushraw 23121
one.loop:                        ; 0x5a51
        load_abs t.count1
        pushraw 1
        radd
        store_abs t.count1
        pushi 0
        call rt.syscall0, 1
        pushnil
        eq
        brnil one.bad
        dup
        pushraw 23121
        req
        brnil one.bad            ; the word on the stack
        rdreg sp
        load_abs one.sp
        req
        brnil one.bad
        rdreg fp
        pushraw 0
        req
        brnil one.bad
        rdreg gb
        pushraw one.globals
        req
        brnil one.bad
        ldglobal 0
        pushi 200
        eq
        brnil one.bad
        rdreg env
        ldglobal 1
        eq
        brnil one.bad
        ldglobal 1
        car
        pushi 2
        eq
        brnil one.bad
        rdreg hp
        load_abs one.hp
        req
        brnil one.bad
        rdreg hl
        load_abs one.hl
        req
        brnil one.bad
        jmp one.loop
one.bad:
        pushraw 47825
        halt
one.sp:  .word 0x11004
one.hp:  .word 0
one.hl:  .word 0x13000
one.globals:
        .word 1600, 6

programs.table:
        .word nyan.start, one.start, 0, 0
t.count0: .word 0
t.count1: .word 0
t.limit:  .word 1000
