; System call -1 (start the first task) works only once (docs/os.md 3g).
; The program calls it again: the OS stops the machine with cause 128 (0x80)
; and does not start the task from the beginning a second time.
; GB is the program's own and its globals are all NIL, so the handler must
; read `task_started` with the OS's GB.
; end: halt
; expect: cause  0x00000080
; expect: status 0x00000003
nyan.start:
        load_abs nyan.runs
        pushraw 1
        radd
        store_abs nyan.runs
        load_abs nyan.runs
        pushraw 1
        req
        brnil nyan.again
        pushraw nyan.globals
        wrreg gb
        pushi -1
        call rt.syscall0, 1
nyan.again:
        halt                    ; a second start ends here, with STATUS = 1
nyan.runs:
        .word 0
nyan.globals:
        .word 6, 6, 6, 6, 6, 6, 6, 6
