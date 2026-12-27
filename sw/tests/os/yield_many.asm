; 2000 yields in a row. If the OS left one word too many or too few on the
; caller's stack, SP would move by 4 each time. The run is longer than
; 84,000 instructions, so vblank interrupts also arrive in between, some of
; them while the CPU is in the system call.
; Stack: SP, the number of yields. The cause is not checked: a vblank that
; comes during the last yield is taken right after it, and then the cause
; is 16, not 128.
; max-steps: 2000000
; end: halt
; expect: stack  0x00010000 0x000007d0
nyan.start:
        pushi 0
        call rt.syscall0, 1
        drop
        load_abs nyan.n
        pushraw 1
        radd
        store_abs nyan.n
        load_abs nyan.n
        pushraw 2000
        req
        brnil nyan.start
        rdreg sp
        load_abs nyan.n
        halt
nyan.n: .word 0
