; OVERFLOW (cause 2) from fxmul: 32768 * 32768 = 2^30 does not fit in a
; FIXNUM. Tagged it is 2^33, so the low 32 bits are 0: a CPU that keeps
; only the low word sees a good-looking 0 and does not trap.
; 32768 is 16384 + 16384, because pushi only reaches 32767.
; Precise: both operands stay; EPC = the fxmul.
; Uses: jmp, pushi, fxadd, dup, rdreg, halt.
; tests: fxmul
; end: halt
; expect: cause  0x00000002
; expect: epc    0x0000001c
; expect: stack  0x00040000 0x00040000 0x00000002 0x0000001c
        .org 0x000
        jmp main                ; 0x00 reset
        .org 0x008
        jmp handler             ; 0x08 overflow
main:   pushi 16384             ; 0x0c
        dup                     ; 0x10
        fxadd                   ; 0x14  32768, tagged 0x40000
        dup                     ; 0x18
        fxmul                   ; 0x1c  -> OVERFLOW
        halt
handler:
        rdreg cause
        rdreg epc
        halt
