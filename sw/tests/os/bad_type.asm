; The number is not a FIXNUM (docs/os.md 8d). Comparing it with = would be a
; TYPE_ERROR inside the trap, and the CPU would stop with a double fault.
; The OS stops the machine: cause 128 (0x80). STATUS = 3 (interrupts on,
; in a trap) shows that the OS had already started the task.
; end: halt
; expect: cause  0x00000080
; expect: status 0x00000003
nyan.start:
        pushnil
        call rt.syscall0, 1
        pushi 99                ; not reached
        jmp nyan.start
