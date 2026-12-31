; System call 1 returns the OS variable `ticks` and does not switch.
; First 100 calls before the first vblank: each returns 0, and program 1 has
; not run yet, so the call did not switch to it.
; Then calls until ticks = 4: each result is a FIXNUM between the values of
; the variable before and after the call. SP and GB must not change.
; Stack: 0x600d if all is well, or 0xbad0 plus the number of the check.
; max-steps: 1000000
; end: halt
; expect: stack  0x0000600d
nyan.start:
        pushraw nyan.globals
        wrreg gb
nyan.first:
        pushi 1
        call rt.syscall0, 1
        pushi 0
        eq
        brnil nyan.bad1
        load_abs one.count
        pushraw 0
        req
        brnil nyan.bad2
        load_abs nyan.left
        pushraw 1
        rsub
        dup
        store_abs nyan.left
        pushraw 0
        req
        brnil nyan.first

nyan.next:
        call nyan.ticks, 0
        store_abs nyan.before
        pushi 1
        call rt.syscall0, 1
        dup
        store_abs nyan.now
        tagp fixnum
        brnil nyan.bad3
        call nyan.ticks, 0
        store_abs nyan.after
        load_abs nyan.before
        load_abs nyan.now
        fxle
        brnil nyan.bad4
        load_abs nyan.now
        load_abs nyan.after
        fxle
        brnil nyan.bad4
        rdreg sp
        load_abs nyan.sp
        req
        brnil nyan.bad5
        rdreg gb
        pushraw nyan.globals
        req
        brnil nyan.bad5
        load_abs nyan.now
        pushi 4
        fxge
        brnil nyan.next
        load_abs one.count      ; vblank still switches
        pushraw 0
        req
        brtrue nyan.bad6
        pushraw 0x600d
        halt
nyan.bad1:
        pushraw 0xbad1
        halt
nyan.bad2:
        pushraw 0xbad2
        halt
nyan.bad3:
        pushraw 0xbad3
        halt
nyan.bad4:
        pushraw 0xbad4
        halt
nyan.bad5:
        pushraw 0xbad5
        halt
nyan.bad6:
        pushraw 0xbad6
        halt
nyan.ticks:                     ; the OS variable
        pushraw os.globals
        pushraw t.os.ticks
        radd
        load_32
        ret
nyan.sp:     .word 0x10000
nyan.left:   .word 100
nyan.before: .word 0
nyan.now:    .word 0
nyan.after:  .word 0
nyan.globals:
        .word 0, 0

one.start:
        load_abs one.count
        pushraw 1
        radd
        store_abs one.count
        pushi 0
        call rt.syscall0, 1
        drop
        jmp one.start
one.count:   .word 0

programs.table:
        .word nyan.start, one.start, 0, 0
