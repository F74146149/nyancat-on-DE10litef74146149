; 改善前的乘法：CPU 沒有 `fxmul` 時，程式只能這樣自己算。matmul.lisp 用 extern 呼叫它。
; 不配置記憶體，也不 call 別的函式；stack 和 local 裡都是 FIXNUM 或馬上用掉的 raw 值。

; bench.mul(a, b)：a × b，用移位和加法，不用 fxmul。放不進 FIXNUM 時觸發 OVERFLOW。
; 圈數是 |b| 的位元數，所以小的那個放在 b 比較快。
; b < 0 時先把 a 變號，之後只看 |b|：這樣加起來的每一步都和答案同號、不會比答案大，
; 中間不會提早 OVERFLOW。a 是最小的 FIXNUM 又要變號時，答案本來就放不下。
; |b| 用 raw 的減法在 tag 過的字上算：最小的 FIXNUM 變成 0x8000_0000，
; 當成無號數右移還是對的，低 3 位元一直是 0，所以 local 裡放的都是 FIXNUM。
bench.mul:
        enter 3                     ; local 0 = a × 2^k，1 = |b| 還沒處理的位元，2 = 目前的和
        ldarg 0
        fixraw                      ; 只用來檢查型別
        drop
        ldarg 0
        stlocal 0
        pushi 0
        stlocal 2
        ldarg 1
        stlocal 1
        ldarg 1
        pushi 0
        fxlt                        ; (b < 0)
        brnil bench.mul.check
        ldlocal 0
        fxneg
        stlocal 0
        pushraw 0
        ldarg 1
        rsub
        stlocal 1                   ; |b|
bench.mul.check:
        ldlocal 1
        pushi 0
        fxeq
        brtrue bench.mul.done          ; b = 0
bench.mul.loop:
        ldlocal 1
        pushraw 8
        rand                        ; 最低位元在 bit 3（下面是 tag）
        pushraw 0
        req
        brtrue bench.mul.next
        ldlocal 2
        ldlocal 0
        fxadd
        stlocal 2
bench.mul.next:
        ldlocal 1
        pushraw 1
        rshr
        settag fixnum
        dup
        stlocal 1
        pushi 0
        fxeq
        brtrue bench.mul.done          ; 沒有位元了就不再加倍，免得多加一次時 OVERFLOW
        ldlocal 0
        dup
        fxadd
        stlocal 0
        jmp bench.mul.loop
bench.mul.done:
        ldlocal 2
        ret
