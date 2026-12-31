; A program that is interrupted must not notice it: its argument, local
; variable, FP, GB, global variables and SP stay the same. The loop takes
; about 200,000 instructions and vblank comes every 84,000, so there are
; two interrupts. If a handler forgets (use-os-globals), it changes
; nyan.globals, and nothing traps.
; Stack: 0 if all is well, or the number of the first check that failed.
;   1 argument, 2 local, 3 FP, 4 GB, 5 globals, 6 SP
; max-steps: 400000
; end: halt
; expect: cause  0x00000010
; expect: stack  0x00000000
nyan.start:
        pushraw nyan.globals
        wrreg gb
        pushi 5
        call nyan.f, 1
        rdreg sp                ; result SP   (SP = 0x10004 before rdreg)
        load_abs nyan.sp
        req
        brnil nyan.bad_sp
        halt
nyan.bad_sp:
        drop
        pushi 6
        halt

nyan.f: enter 1
        pushi 77
        stlocal 0
        rdreg fp
        store_abs nyan.fp
nyan.loop:
        load_abs nyan.n
        pushraw 1
        radd
        store_abs nyan.n
        load_abs nyan.n
        pushraw 25000
        req
        brnil nyan.loop
        pushi 1
        ldarg 0
        pushi 5
        eq
        brnil nyan.bad
        drop
        pushi 2
        ldlocal 0
        pushi 77
        eq
        brnil nyan.bad
        drop
        pushi 3
        rdreg fp
        load_abs nyan.fp
        req
        brnil nyan.bad
        drop
        pushi 4
        rdreg gb
        pushraw nyan.globals
        req
        brnil nyan.bad
        drop
        pushi 5
        ldglobal 0
        pushi 100
        eq
        brnil nyan.bad
        ldglobal 1
        pushi 101
        eq
        brnil nyan.bad
        ldglobal 2
        pushi 102
        eq
        brnil nyan.bad
        ldglobal 3
        pushi 103
        eq
        brnil nyan.bad
        drop
        pushi 0
nyan.bad:
        ret                     ; the number of the check, or 0

nyan.n:  .word 0
nyan.fp: .word 0
nyan.sp: .word 0x10004
nyan.globals:
        .word 800, 808, 816, 824        ; FIXNUM 100 to 103
