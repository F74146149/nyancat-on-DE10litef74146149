; yield (system call 0) returns #nil (6) to the caller. The word under it,
; GB and SP do not change. GB is the program's own, as in a real program.
; Stack: 0x5a5a, the result, T (14) if GB is the same, SP.
; end: halt
; expect: stack  0x00005a5a 0x00000006 0x0000000e 0x0001000c
nyan.start:
        pushraw nyan.globals
        wrreg gb
        pushraw 0x5a5a
        pushi 0
        call rt.syscall0, 1
        rdreg gb
        pushraw nyan.globals
        req
        rdreg sp
        halt
nyan.globals:
        .word 6, 6, 6, 6
