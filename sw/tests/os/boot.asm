; The state in which the OS starts the first task (docs/os.md, 3):
; SP = 0x10000, FP = 0, ENV = NIL (6), and STATUS = 1: interrupts are on
; and the CPU is no longer in a trap.
; end: halt
; expect: stack  0x00010000 0x00000000 0x00000006 0x00000001
nyan.start:
        rdreg sp
        rdreg fp
        rdreg env
        rdreg status
        halt
