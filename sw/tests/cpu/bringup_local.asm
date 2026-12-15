; bringup_local: ldlocal and stlocal without call and enter.
; FP is 0 after reset, and the emulator stops on ldlocal/stlocal when
; FP is 0 ("no frame"), so FP is set to 0x8000 first with wrreg.
; Local n is then at 0x8000 + 16 + 4n.
;   stlocal 0, 1, 2 store 3, 2, 1 (the third needs a refill)
;   stlocal 200 stores 7 at 0x8330: byte2 = 200 has bit 7 set, and it
;   must be zero-extended (U8), not sign-extended
;   the locals are read back in another order: 2, 0, 1, 200
; Uses: pushraw, wrreg, pushi, halt.
; tests: ldlocal, stlocal
; end: halt
; expect: halt at 0x00000038
; expect: fp     0x00008000
; expect: sp     0x00010010
; expect: stack  0x00000008 0x00000018 0x00000010 0x00000038
        pushraw 0x8000          ; 0x00
        wrreg fp                ; 0x04  FP = 0x8000, stack empty
        pushi 1                 ; 0x08
        pushi 2                 ; 0x0c
        pushi 3                 ; 0x10  cache full: write back 1
        stlocal 0               ; 0x14  [0x8010] = 0x18
        stlocal 1               ; 0x18  [0x8014] = 0x10, cache empty
        stlocal 2               ; 0x1c  refill 1, [0x8018] = 0x08
        pushi 7                 ; 0x20
        stlocal 200             ; 0x24  [0x8330] = 0x38
        ldlocal 2               ; 0x28  0x08
        ldlocal 0               ; 0x2c  0x18
        ldlocal 1               ; 0x30  0x10, write back 0x08
        ldlocal 200             ; 0x34  0x38
        halt                    ; 0x38
