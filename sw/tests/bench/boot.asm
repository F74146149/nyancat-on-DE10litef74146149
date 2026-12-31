; Boot code for the benchmark. It runs without the OS and goes right after
; handlers.asm, whose last line is the label lisp.start.
; The heap is 0x8000 to 0xefff. A trap has no handler here, so it stops the
; CPU and shows CAUSE and EPC on the displays.
        pushraw 0
        wrreg env
        pushraw 0x8000
        wrreg hp
        pushraw 0xf000
        wrreg hl
        jmp matmul.start

; bench.finish(x): show the low 24 bits of the FIXNUM x on HEX5 to HEX0, then
; halt with x on the top of the stack, where bench.py reads it.
bench.finish:
        enter 2                 ; local 0 = the digits left, 1 = HEX address
        ldarg 0
        stlocal 0
        pushraw 0xff10          ; HEX0
        rawfix
        stlocal 1
bench.finish.loop:
        ldlocal 1
        fixraw                  ; address
        ldlocal 0
        fixraw
        pushraw 15
        rand
        pushraw 2
        rshl
        pushraw rt.hex7seg
        radd
        load_32                 ; address, segments
        store_32
        ldlocal 0
        pushraw 4
        rshr
        settag fixnum
        stlocal 0
        ldlocal 1
        pushi 4
        fxadd
        dup
        stlocal 1
        pushraw 0xff28          ; one past HEX5
        rawfix
        fxlt
        brtrue bench.finish.loop
        ldarg 0
        halt
