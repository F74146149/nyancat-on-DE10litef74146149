; A fault in the only program: the OS ends the task (docs/os.md 4d), and no
; other task can run, so the machine stops with the cause of the fault.
; TYPE_ERROR is 1.
; end: halt
; expect: cause  0x00000001
; expect: status 0x00000003
nyan.start:
        pushi 1
        pushnil
        fxadd
        jmp nyan.start          ; not reached
