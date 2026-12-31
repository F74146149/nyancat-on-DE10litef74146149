; Lisp runtime：vector 的小函式（tools/lispc/rt/README.md）
;
; 這些函式都不配置記憶體，也不 call 別的函式；stack 和 local 裡都是 tagged value。
; v 不是 vector 時 objlen 觸發 TYPE_ERROR。

; rt.vector_fill(v, x)：每一格都設成 x，回傳 v。
;! (extern (vector-fill! v x) rt.vector_fill)
rt.vector_fill:
        ldarg 0
        objlen                      ; i = 長度，從後面往前填
rt.vector_fill.loop:
        dup
        pushi 0
        fxeq
        brtrue rt.vector_fill.done  ; i
        pushi 1
        fxsub                       ; i'
        dup
        ldarg 0
        swap                        ; i' v i'
        ldarg 1
        objset                      ; i' v
        drop
        jmp rt.vector_fill.loop
rt.vector_fill.done:
        drop
        ldarg 0
        ret

; rt.vector_argmax(v)：最大的那一格的編號；一樣大時回傳最前面的。空的 vector 回傳 #nil。
; 每一格都要是 FIXNUM，不是時 fxgt 觸發 TYPE_ERROR（只有一格時不比較，不檢查）。
;! (extern (vector-argmax v) rt.vector_argmax)
rt.vector_argmax:
        enter 4                     ; local 0 = i，1 = 目前最大的編號，2 = 目前最大的值，3 = 長度
        ldarg 0
        objlen
        dup
        stlocal 3
        pushi 0
        fxeq
        brtrue rt.vector_argmax.empty
        pushi 0
        stlocal 1
        ldarg 0
        pushi 0
        objref
        stlocal 2
        pushi 1
        stlocal 0
rt.vector_argmax.loop:
        ldlocal 0
        ldlocal 3
        fxeq
        brtrue rt.vector_argmax.done
        ldarg 0
        ldlocal 0
        objref                      ; x
        dup
        ldlocal 2
        fxgt                        ; x (x > 最大)
        brnil rt.vector_argmax.next
        dup
        stlocal 2
        ldlocal 0
        stlocal 1
rt.vector_argmax.next:
        drop
        ldlocal 0
        pushi 1
        fxadd
        stlocal 0
        jmp rt.vector_argmax.loop
rt.vector_argmax.done:
        ldlocal 1
        ret
rt.vector_argmax.empty:
        pushnil
        ret
