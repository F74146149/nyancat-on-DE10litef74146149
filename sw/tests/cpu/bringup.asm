; bringup: the first whole run, with only nop, halt, pushi, radd, jmp.
; One jump forward and one jump back; each jumps over a `pushi 9`.
; Four pushes fill the two-entry TOS cache and write two values back;
; the next two radd need them read back (refill).
;   1 2 3 4 -> radd -> 1 2 7 -> radd -> 1 9 -> radd -> 10
;   pushi -1, pushi 1, radd: 0xfffffff8 + 8 wraps to 0, no trap
;   10 + 0 = 10 (0x50), then pushi 5 (0x28)
; If the forward jmp fails, it halts at 0x0c with 9 on the stack.
; If the backward jmp fails, it halts at 0x48 with 9 on the stack.
; Uses: nothing else.
; tests: nop, halt, pushi, radd, jmp
; end: halt
; expect: halt at 0x0000000c
; expect: sp     0x00010008
; expect: stack  0x00000050 0x00000028
        nop                     ; 0x00
        jmp start               ; 0x04  forward
        pushi 9                 ; 0x08  skipped
back:   halt                    ; 0x0c  the backward jmp lands here
start:  pushi 1                 ; 0x10
        pushi 2                 ; 0x14
        pushi 3                 ; 0x18  cache full: write back 1
        pushi 4                 ; 0x1c  write back 2
        radd                    ; 0x20  3 + 4 = 7       stack 1 2 7
        radd                    ; 0x24  refill 2: 2 + 7 = 9
        radd                    ; 0x28  refill 1: 1 + 9 = 10
        pushi -1                ; 0x2c  0xfffffff8
        pushi 1                 ; 0x30  0x00000008
        radd                    ; 0x34  wraps to 0
        radd                    ; 0x38  10 + 0 = 10
        pushi 5                 ; 0x3c
        jmp back                ; 0x40  backward
        pushi 9                 ; 0x44  skipped
        halt                    ; 0x48  not reached
