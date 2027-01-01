; TYPE_ERROR (cause 1) from fxmul with a non-FIXNUM operand. Here it is the
; left operand (below the top); trap_type_error_fxadd has it on the top.
; Precise: both operands stay; EPC = the fxmul.
; Uses: jmp, pushi, pusht, rdreg, halt.
; tests: fxmul
; end: halt
; expect: cause  0x00000001
; expect: epc    0x00000010
; expect: stack  0x0000000e 0x00000008 0x00000001 0x00000010
        .org 0x000
        jmp main                ; 0x00 reset
        jmp handler             ; 0x04 type_error
main:   pusht                   ; 0x08  T = 0x0e, not a FIXNUM
        pushi 1                 ; 0x0c
        fxmul                   ; 0x10  -> TYPE_ERROR
        halt                    ; 0x14  not reached
handler:
        rdreg cause
        rdreg epc
        halt
