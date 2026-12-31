; Lisp runtime：從記憶體讀小於一個字的資料（tools/lispc/rt/README.md）
;
; load_8、load_16 是 [opt]，min 版 CPU 上觸發 UNIMPL，所以用 load_32 加移位做。
; 一個字裡的位元組順序是小端（規格檔 v0.2.4）：位址 4k 是 bit 7–0，4k + 3 是 bit 31–24。
; 可以讀主記憶體和 SDRAM。這些函式都不配置記憶體，也不 call 別的函式。
; 每次都要 load 一整個字；一個字的 4 個 byte 都要用時，let-word 讀一次比較快。

; rt.byte_ref(addr)：位址 addr 的 byte，0 到 255。addr 不用對齊。
;! (extern (byte-ref addr) rt.byte_ref)
rt.byte_ref:
        ldarg 0
        fixraw
        pushraw 3
        rnot
        rand
        load_32                     ; 那個 byte 所在的字
        ldarg 0
        fixraw
        pushraw 3
        rand
        pushraw 3
        rshl                        ; 8 × (addr & 3)
        rshr
        pushraw 255
        rand
        rawfix
        ret

; rt.sbyte_ref(addr)：同 byte-ref，但當成有號數，-128 到 127。
;! (extern (sbyte-ref addr) rt.sbyte_ref)
rt.sbyte_ref:
        ldarg 0
        fixraw
        pushraw 3
        rnot
        rand
        load_32
        pushraw 24
        ldarg 0
        fixraw
        pushraw 3
        rand
        pushraw 3
        rshl
        rsub                        ; 24 − 8 × (addr & 3)
        rshl                        ; 要的 byte 移到最高 8 bit
        pushraw 24
        rsar                        ; 帶符號移回來
        rawfix
        ret

; rt.s16(x)：把 x 的低 16 位元當成有號數，-32768 到 32767。
; 給 let-word、mem-hi、mem-lo 讀出來的 0 到 65535 用。
;! (extern (s16 x) rt.s16)
rt.s16:
        ldarg 0
        fixraw
        pushraw 16
        rshl
        pushraw 16
        rsar
        rawfix
        ret
