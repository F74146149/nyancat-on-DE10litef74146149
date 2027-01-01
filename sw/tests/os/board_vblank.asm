; For the board: two programs that never call yield, so only the vblank
; interrupt can change from one to the other. Both run the same code (b.start);
; GB points to the constants and variables of each program.
;
;   HEX1-0   count of program 0
;   HEX3-2   count of program 1; stays dark if there is no vblank interrupt
;   HEX5-4   OS ticks / 64: one step takes about 1.08 s at 59.5 Hz
;
; The numbers are hexadecimal. SW0 selects what the programs do:
;   up       count slowly, about 5 steps a second, and never stop
;   down     count fast, and stop when both counts are 0x20 or more
;
; At the end LEDR9 is on, and the displays show:
;   PASS     both programs ran and found no error
;   FAIL  n  program n found that its stack, SP, FP, GB, ENV, heap, HP or HL
;            is not its own any more
;   cc eeee  the OS stopped: cause cc, EPC eeee (docs/os.md 4b)
; KEY0 starts again.
;
; On the emulator all switches are down.
; max-steps: 5000000
; end: halt
; expect: stack  0x00005a50 0x0000600d
        .equ SW, 0xff00
        .equ HEX0, 0xff10
        .equ HEX1, 0xff14
        .equ HEX2, 0xff18
        .equ HEX3, 0xff1c
        .equ HEX4, 0xff20
        .equ HEX5, 0xff24
        .equ SLOW, 7000         ; rounds of checks for one count, SW0 up
        .equ FAST, 300          ; SW0 down
        .equ LIMIT, 32

; Offsets of the globals, for ldglobal and stglobal
        .equ g.mark, 0          ; the word that stays on the stack
        .equ g.sp, 1            ; SP with only the mark on the stack
        .equ g.hp, 2            ; HP after one cons
        .equ g.hl, 3
        .equ g.id, 4            ; program number, FIXNUM
        .equ g.hex_low, 5       ; address of the display for the low digit
        .equ g.hex_high, 6
        .equ g.pair, 7          ; the object in this program's heap
        .equ g.count, 8
        .equ g.rounds, 9        ; rounds left before the next count

nyan.start:
        pushraw nyan.globals
        wrreg gb
        jmp b.start
one.start:
        pushraw one.globals
        wrreg gb
        jmp b.start

b.start:
        pushraw 0               ; RAM keeps its values when KEY0 is pressed
        stglobal g.count
        ldglobal g.id
        pushi 7
        cons
        dup
        stglobal g.pair
        wrreg env               ; ENV: any tagged value will do
        ldglobal g.mark
b.count:                        ; mark
        load_abs SW
        pushraw 1
        rand
        pushraw 0
        req
        brtrue b.fast
        pushraw SLOW
        stglobal g.rounds
        jmp b.round
b.fast:
        pushraw FAST
        stglobal g.rounds

b.round:                        ; mark
        dup
        ldglobal g.mark
        req
        brnil b.bad
        rdreg sp
        ldglobal g.sp
        req
        brnil b.bad
        rdreg fp
        pushraw 0
        req
        brnil b.bad
        rdreg hp
        ldglobal g.hp
        req
        brnil b.bad
        rdreg hl
        ldglobal g.hl
        req
        brnil b.bad
        rdreg env
        ldglobal g.pair
        eq
        brnil b.bad
        ldglobal g.pair
        car
        ldglobal g.id
        eq
        brnil b.bad
        ldglobal g.rounds
        pushraw 1
        rsub
        dup
        stglobal g.rounds
        pushraw 0
        req
        brnil b.round

        ldglobal g.count
        pushraw 1
        radd
        stglobal g.count
        ldglobal g.hex_low
        ldglobal g.count
        call b.digit, 1
        store_32
        ldglobal g.hex_high
        ldglobal g.count
        pushraw 4
        rshr
        call b.digit, 1
        store_32

        ldglobal g.id           ; the rest is for program 0 only
        pushi 0
        eq
        brnil b.count
        pushraw os.globals
        pushraw t.os.ticks
        radd
        load_32
        pushraw 9               ; 3 for the FIXNUM tag, 6 for / 64
        rshr
        dup
        call b.digit, 1
        store_abs HEX4
        pushraw 4
        rshr
        call b.digit, 1
        store_abs HEX5

        load_abs SW
        pushraw 1
        rand
        pushraw 0
        req
        brnil b.count           ; SW0 is up: never stop
        load_abs nyan.count
        pushraw LIMIT
        rult
        brtrue b.count
        load_abs one.count
        pushraw LIMIT
        rult
        brtrue b.count

        pushraw 0               ; no more switches: the other program must
        wrreg status            ; not write over the result
        pushraw 0x8c            ; P
        store_abs HEX5
        pushraw 0x88            ; A
        store_abs HEX4
        pushraw 0x92            ; S
        store_abs HEX3
        pushraw 0x92            ; S
        store_abs HEX2
        pushraw 0xff
        store_abs HEX1
        pushraw 0xff
        store_abs HEX0
        pushraw 0x600d
        halt

b.bad:
        pushraw 0
        wrreg status
        pushraw 0x8e            ; F
        store_abs HEX5
        pushraw 0x88            ; A
        store_abs HEX4
        pushraw 0xf9            ; I
        store_abs HEX3
        pushraw 0xc7            ; L
        store_abs HEX2
        pushraw 0xff
        store_abs HEX1
        ldglobal g.id
        fixraw
        call b.digit, 1
        store_abs HEX0
        pushraw 0xbad0
        halt

; b.digit(n): the segments for the low 4 bits of the raw number n
b.digit:
        ldarg 0
        pushraw 15
        rand
        pushraw 2
        rshl
        pushraw rt.hex7seg
        radd
        load_32
        ret

; The order is that of the g.* offsets. The word before each table is its
; size, as in the output of lispc.
        .word 10
nyan.globals:
        .word 0x5a50, 0x10004, 0x10808, 0x11000, 0, HEX0, HEX1, 6
nyan.count:
        .word 0, 0
        .word 10
one.globals:
        .word 0x5a51, 0x11004, 0x11808, 0x13000, 8, HEX2, HEX3, 6
one.count:
        .word 0, 0

programs.table:
        .word nyan.start, one.start, 0, 0
