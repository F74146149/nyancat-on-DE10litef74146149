; Three programs call yield in turn; there is no program 1. Each one writes
; its number to a log before it yields, so the log shows the order in which
; the OS runs them. yield must return #nil in every program, and each
; program starts with its own SP (docs/os.md 3e).
; The stack at the end is the log, 0 2 3 0 2 3 0, as raw numbers. A program
; that finds an error halts with 0xbad0 plus its number.
; end: halt
; expect: stack  0x00000000 0x00000002 0x00000003 0x00000000 0x00000002 0x00000003 0x00000000
nyan.start:
        rdreg sp
        load_abs nyan.sp0
        req
        brnil nyan.bad
nyan.loop:
        pushraw 0
        call nyan.log, 1
        drop
        load_abs nyan.p
        pushraw nyan.end
        req
        brtrue nyan.show
        pushi 0
        call rt.syscall0, 1
        pushnil
        eq
        brtrue nyan.loop
nyan.bad:
        pushraw 0xbad0
        halt
nyan.show:
        load_abs nyan.w0
        load_abs nyan.w1
        load_abs nyan.w2
        load_abs nyan.w3
        load_abs nyan.w4
        load_abs nyan.w5
        load_abs nyan.w6
        halt

two.start:
        rdreg sp
        load_abs nyan.sp2
        req
        brnil two.bad
two.loop:
        pushraw 2
        call nyan.log, 1
        drop
        pushi 0
        call rt.syscall0, 1
        pushnil
        eq
        brtrue two.loop
two.bad:
        pushraw 0xbad2
        halt

three.start:
        rdreg sp
        load_abs nyan.sp3
        req
        brnil three.bad
three.loop:
        pushraw 3
        call nyan.log, 1
        drop
        pushi 0
        call rt.syscall0, 1
        pushnil
        eq
        brtrue three.loop
three.bad:
        pushraw 0xbad3
        halt

nyan.log:                       ; write the raw argument to the log
        load_abs nyan.p
        ldarg 0
        store_32
        load_abs nyan.p
        pushraw 4
        radd
        store_abs nyan.p
        pushnil
        ret

programs.table:
        .word nyan.start, 0, two.start, three.start
nyan.sp0: .word 0x10000
nyan.sp2: .word 0x13000
nyan.sp3: .word 0x17000
nyan.p:   .word nyan.w0
nyan.w0:  .word 99
nyan.w1:  .word 99
nyan.w2:  .word 99
nyan.w3:  .word 99
nyan.w4:  .word 99
nyan.w5:  .word 99
nyan.w6:  .word 99
nyan.end: .word 99
