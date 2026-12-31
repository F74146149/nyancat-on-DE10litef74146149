; UNIMPL (cause 9) from the 10 [opt] instructions that the CPU does not
; implement (all of them except fxmul, which is in hardware since v2). The handler counts each one in global 0 and
; skips it: EPC = EPC + 4, then iret. Every fault is precise, so the
; marker 1 is the only thing on the stack the whole time, and the
; instructions' own stack effects (out pops, in pushes, ...) never happen.
; At the end: marker 1, count 10 (0x50). EPC was last set to 0x5c.
; Note: EPC + 4 uses `pushraw 4`. The spec's handler example writes
; `pushi 4`, but pushi pushes the FIXNUM 4 = 0x20, which would skip 8 words.
; Uses: jmp, pushraw, wrreg, pushi, ldglobal, stglobal, fxadd, rdreg,
;       radd, iret, halt.
; tests: fxadd
; end: halt
; expect: halt at 0x00000060
; expect: cause  0x00000009
; expect: epc    0x0000005c
; expect: status 0x00000000
; expect: stack  0x00000008 0x00000050
        .org 0x000
        jmp main                ; 0x00 reset
        .org 0x024
        jmp handler             ; 0x24 unimpl
main:   pushraw count           ; 0x28
        wrreg gb                ; 0x2c
        pushi 1                 ; 0x30  marker
        in                      ; 0x34
        out                     ; 0x38
        fxdiv                   ; 0x3c
        fxmod                   ; 0x40
        tailcall main, 0        ; 0x44
        tailcallc 0             ; 0x48
        load_8                  ; 0x4c
        load_16                 ; 0x50
        store_8                 ; 0x54
        store_16                ; 0x58
        ldglobal 0              ; 0x5c
        halt                    ; 0x60
handler:
        ldglobal 0
        pushi 1
        fxadd
        stglobal 0              ; count = count + 1
        rdreg epc
        pushraw 4
        radd
        wrreg epc               ; skip the instruction
        iret
count:  .word 0
