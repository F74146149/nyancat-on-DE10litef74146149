; fxmul: FIXNUM multiply. Two tagged words in, one tagged word out.
;   6 * 7 = 42 -> 0x150,  -7 * 3 = -21 -> 0xffffff58,  -5 * -4 = 20 -> 0xa0
;   -16384 * 16384 = -2^28, the smallest FIXNUM -> 0x80000000 (no overflow)
; The first value, 9, checks that fxmul pops exactly two and pushes one.
; Overflow and type error have their own trap_* tests.
; Uses: pushi, halt.
; tests: fxmul
; end: halt
; expect: stack  0x00000048 0x00000150 0xffffff58 0x000000a0 0x80000000
        pushi 9
        pushi 6
        pushi 7
        fxmul
        pushi -7
        pushi 3
        fxmul
        pushi -5
        pushi -4
        fxmul
        pushi -16384
        pushi 16384
        fxmul
        halt
