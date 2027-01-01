; The vblank handler adds 1 to the OS variable `ticks` on every vblank, and
; the program goes on. The program waits until ticks = 3. If the handler
; does not count, or counts in the wrong place, the step limit ends the run.
; The program has its own GB, so the handler must change to the OS's.
; max-steps: 400000
; end: halt
; expect: cause  0x00000010
; expect: stack  0x00000018
nyan.start:
        pushraw nyan.globals
        wrreg gb
nyan.wait:
        pushraw os.globals
        pushraw t.os.ticks
        radd
        load_32
        pushi 3
        eq
        brnil nyan.wait
        pushi 3
        halt
nyan.globals:
        .word 0, 0, 0, 0, 0, 0, 0, 0
