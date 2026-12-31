; A system call number that does not exist (docs/os.md 8c).
; The OS stops the machine: cause 128 (0x80). STATUS = 3 (interrupts on,
; in a trap) shows that the OS had already started the task.
; end: halt
; expect: cause  0x00000080
; expect: status 0x00000003
nyan.start:
        pushi 5
        call rt.syscall0, 1
        pushi 99                ; not reached
        jmp nyan.start
