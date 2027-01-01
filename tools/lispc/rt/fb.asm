; Lisp runtime：frame buffer（tools/lispc/rt/README.md）
;
; frame buffer 視窗照 docs/interfaces.md：0x0010_0000 起 2,400 個字，只能寫；
; 第 y 行（0–119）的第 w 個字（0–19）在 0x0010_0000 + 4 × (y × 20 + w)。
; 一個字裡最左邊的像素在最高 4 bit，16 色的編號照 docs/emulator.md「畫面」（2026-12-11 全組接受）。
; frame buffer 不能讀，所以沒有「只改一個像素」「透明色」的函式：圖一律對齊 8 個像素，
; 圖的背景要先畫進圖裡。
;
; y、w、h、n 的意思在每個函式都一樣：第 y 行、第 w 個字開始，高 h 行、寬 n 個字。
; 不檢查範圍，超出畫面會寫到別的行或視窗外面。h、n 小於等於 0 時什麼都不畫。
; 寫的都是目前 task 的背面。交換之後拿到的背面是上上張的內容，每張都要重畫會變的地方。
;
; 這些函式都不配置記憶體，也不 call 別的函式，中間的 raw value 不會碰到 GC。
; 0x0010_0000 超過 pushraw 的 16 位元，用 pushraw 16、pushraw 16、rshl 做出來。

; rt.fb_addr(y, w)：第 y 行第 w 個字的位址（FIXNUM），給 mem-set2! 用。
; 不檢查 y、w 的範圍，和 mem-set! 一樣。
; y × 20 用 y × 16 + y × 4 算，不用 fxmul（[opt]）。
;! (extern (fb-addr y w) rt.fb_addr)
rt.fb_addr:
        ldarg 0
        fixraw                      ; y
        dup
        pushraw 4
        rshl                        ; y  y×16
        swap
        pushraw 2
        rshl                        ; y×16  y×4
        radd                        ; y×20
        ldarg 1
        fixraw
        radd                        ; y×20 + w
        pushraw 2
        rshl                        ; 4 × (y×20 + w)
        pushraw 16
        pushraw 16
        rshl                        ; 0x0010_0000
        radd
        rawfix                      ; 位址在 256 MB 以下，是 FIXNUM
        ret

; rt.fb_fill(hi, lo)：2,400 個字都寫成「高 16 位元 hi、低 16 位元 lo」，回傳 #nil。
; hi、lo 的意思和 mem-set2! 一樣（codegen.md「32 位元的字」）：lo 沒有遮掉高位元，
; 要放 0 到 65535。寫的是目前 task 的背面，要 swap-request! 才看得到。
;! (extern (fb-fill hi lo) rt.fb_fill)
rt.fb_fill:
        ldarg 1
        fixraw                      ; lo
        ldarg 0
        fixraw                      ; lo hi
        pushraw 16
        rshl                        ; lo  hi<<16
        ror                         ; word（raw）
        pushraw 0                   ; word off（off 從 0 到 0x257C）
rt.fb_fill.loop:
        dup                         ; word off off
        pushraw 16
        pushraw 16
        rshl                        ; word off off 0x0010_0000
        ror                         ; word off addr（off < 0x0010_0000，OR 等於加）
        pick 2                      ; word off addr word
        store_32                    ; word off
        pushraw 4
        radd                        ; word off+4
        dup
        pushraw 0x2580              ; 2400 × 4
        req
        brnil rt.fb_fill.loop       ; word off
        drop
        drop
        pushnil
        ret

; rt.fb_color16(c)：4 個同樣顏色的像素，c × 0x1111，給 fb-fill、fb-rect!、mem-set2! 的 hi、lo 用。
; 只看 c 的低 4 bit。
;! (extern (color16 c) rt.fb_color16)
rt.fb_color16:
        ldarg 0
        fixraw
        pushraw 15
        rand
        pushraw 2
        rshl
        pushraw rt.fb_colors
        radd
        load_32                     ; c × 0x1111_1111
        pushraw 16
        rshr                        ; c × 0x1111
        rawfix
        ret

; rt.fb_rect(y, w, h, n, hi, lo)：把一塊長方形的每個字寫成 hi、lo（意思和 fb-fill 一樣）。回傳 #nil。
; 每個字 10 條指令。
;! (extern (fb-rect! y w h n hi lo) rt.fb_rect)
rt.fb_rect:
        enter 4                     ; local 0 = 字，1 = 這一行的起點，2 = 這一行的終點，3 = 剩幾行
        ldarg 3
        pushi 0
        fxle
        brtrue rt.fb_rect.done      ; n <= 0
        ldarg 5
        fixraw
        ldarg 4
        fixraw
        pushraw 16
        rshl
        ror
        stlocal 0                   ; hi<<16 | lo
        ldarg 0
        fixraw
        dup
        pushraw 4
        rshl
        swap
        pushraw 2
        rshl
        radd                        ; y × 20
        ldarg 1
        fixraw
        radd
        pushraw 2
        rshl
        pushraw 16
        pushraw 16
        rshl
        radd
        stlocal 1                   ; 0x0010_0000 + 4 × (y × 20 + w)
        ldarg 2
        stlocal 3
rt.fb_rect.row:
        ldlocal 3
        pushi 0
        fxle
        brtrue rt.fb_rect.done
        ldlocal 1
        ldarg 3
        fixraw
        pushraw 2
        rshl
        radd
        stlocal 2                   ; 終點 = 起點 + 4n
        ldlocal 1                   ; dst
rt.fb_rect.word:
        dup
        ldlocal 0
        store_32                    ; dst
        pushraw 4
        radd
        dup
        ldlocal 2
        req
        brnil rt.fb_rect.word       ; dst
        drop
        ldlocal 1
        pushraw 80
        radd
        stlocal 1                   ; 下一行：一行 20 個字
        ldlocal 3
        pushi 1
        fxsub
        stlocal 3
        jmp rt.fb_rect.row
rt.fb_rect.done:
        pushnil
        ret

; rt.fb_blit(src, y, w, h, n)：從位址 src 複製 h × n 個字到畫面，回傳 #nil。
; src 的圖一行接一行緊密排列，一行 n 個字，中間沒有空位。src 可以在主記憶體或 SDRAM。
; 記 src − dst 的差（local 2），迴圈裡只要動 dst 一個位址，每個字 12 條指令。
;! (extern (fb-blit! src y w h n) rt.fb_blit)
rt.fb_blit:
        enter 4                     ; local 0 = 這一行的起點，1 = 這一行的終點，2 = src − dst，3 = 剩幾行
        ldarg 4
        pushi 0
        fxle
        brtrue rt.fb_blit.done      ; n <= 0
        ldarg 1
        fixraw
        dup
        pushraw 4
        rshl
        swap
        pushraw 2
        rshl
        radd
        ldarg 2
        fixraw
        radd
        pushraw 2
        rshl
        pushraw 16
        pushraw 16
        rshl
        radd
        stlocal 0
        ldarg 0
        fixraw
        ldlocal 0
        rsub
        stlocal 2                   ; 負的也沒關係，加回來時只留 32 位元
        ldarg 3
        stlocal 3
rt.fb_blit.row:
        ldlocal 3
        pushi 0
        fxle
        brtrue rt.fb_blit.done
        ldlocal 0
        ldarg 4
        fixraw
        pushraw 2
        rshl
        radd
        stlocal 1
        ldlocal 0                   ; dst
rt.fb_blit.word:
        dup
        dup
        ldlocal 2
        radd
        load_32                     ; dst dst 字
        store_32                    ; dst
        pushraw 4
        radd
        dup
        ldlocal 1
        req
        brnil rt.fb_blit.word       ; dst
        drop
        ldlocal 0
        pushraw 80
        radd
        stlocal 0
        ldlocal 2                   ; dst 多走 80，src 只多走 4n：差要加上 4n − 80
        ldarg 4
        fixraw
        pushraw 2
        rshl
        radd
        pushraw 80
        rsub
        stlocal 2
        ldlocal 3
        pushi 1
        fxsub
        stlocal 3
        jmp rt.fb_blit.row
rt.fb_blit.done:
        pushnil
        ret

; rt.fb_mono(src, y, w, h, n, fg, bg)：畫 1 bit 一個像素的圖，1 是顏色 fg、0 是顏色 bg。回傳 #nil。
; 這裡的 n 是「來源」一行有幾個字：一個字 32 個像素，畫成 4 個 frame buffer 的字，
; 所以整行 160 個像素時 n = 5。來源的字最左邊的像素在 bit 31，和 frame buffer 一樣由高往低。
; src 一行接一行緊密排列，可以在主記憶體或 SDRAM。fg、bg 只看低 4 bit。
; 每 4 個像素查一次表變成 16 bit 的遮罩，字 = bg XOR (遮罩 AND (fg XOR bg))，不用跳躍。
;! (extern (fb-mono! src y w h n fg bg) rt.fb_mono)
rt.fb_mono:
        enter 8                     ; local 0 = bg 的字，1 = fg XOR bg，2 = 這一行的起點，3 = 這一行的終點
                                    ;       4 = src，5 = 來源的字（往左移著用），6 = 這個來源字的終點，7 = 剩幾行
        ldarg 4
        pushi 0
        fxle
        brtrue rt.fb_mono.done      ; n <= 0
        ldarg 6
        fixraw
        pushraw 15
        rand
        pushraw 2
        rshl
        pushraw rt.fb_colors
        radd
        load_32
        dup
        stlocal 0                   ; bg
        ldarg 5
        fixraw
        pushraw 15
        rand
        pushraw 2
        rshl
        pushraw rt.fb_colors
        radd
        load_32
        rxor
        stlocal 1                   ; bg XOR fg
        ldarg 1
        fixraw
        dup
        pushraw 4
        rshl
        swap
        pushraw 2
        rshl
        radd
        ldarg 2
        fixraw
        radd
        pushraw 2
        rshl
        pushraw 16
        pushraw 16
        rshl
        radd
        stlocal 2
        ldarg 0
        fixraw
        stlocal 4
        ldarg 3
        stlocal 7
rt.fb_mono.row:
        ldlocal 7
        pushi 0
        fxle
        brtrue rt.fb_mono.done
        ldlocal 2
        ldarg 4
        fixraw
        pushraw 4
        rshl
        radd
        stlocal 3                   ; 終點 = 起點 + 16n
        ldlocal 2                   ; dst
rt.fb_mono.src:
        ldlocal 4
        load_32
        stlocal 5
        ldlocal 4
        pushraw 4
        radd
        stlocal 4
        dup
        pushraw 16
        radd
        stlocal 6                   ; 一個來源字畫 4 個字
rt.fb_mono.word:
        dup                         ; dst dst
        ldlocal 5
        pushraw 26
        rshr
        pushraw 0x3C
        rand                        ; bit 31–28 × 4
        pushraw rt.fb_masks
        radd
        load_32
        pushraw 16
        rshl                        ; dst dst 左邊 4 個像素的遮罩
        ldlocal 5
        pushraw 22
        rshr
        pushraw 0x3C
        rand                        ; bit 27–24 × 4
        pushraw rt.fb_masks
        radd
        load_32
        ror                         ; dst dst 遮罩
        ldlocal 1
        rand
        ldlocal 0
        rxor                        ; dst dst 字
        store_32                    ; dst
        ldlocal 5
        pushraw 8
        rshl
        stlocal 5
        pushraw 4
        radd
        dup
        ldlocal 6
        req
        brnil rt.fb_mono.word       ; dst
        dup
        ldlocal 3
        req
        brnil rt.fb_mono.src        ; dst
        drop
        ldlocal 2
        pushraw 80
        radd
        stlocal 2
        ldlocal 7
        pushi 1
        fxsub
        stlocal 7
        jmp rt.fb_mono.row
rt.fb_mono.done:
        pushnil
        ret

; 第 c 格是 8 個顏色 c 的像素：c × 0x1111_1111。
rt.fb_colors:
        .word 0x00000000
        .word 0x11111111
        .word 0x22222222
        .word 0x33333333
        .word 0x44444444
        .word 0x55555555
        .word 0x66666666
        .word 0x77777777
        .word 0x88888888
        .word 0x99999999
        .word 0xAAAAAAAA
        .word 0xBBBBBBBB
        .word 0xCCCCCCCC
        .word 0xDDDDDDDD
        .word 0xEEEEEEEE
        .word 0xFFFFFFFF

; 第 i 格：4 bit 的 i，每個 bit 變成 4 bit（0 → 0，1 → F），最左邊的像素是 bit 3。
rt.fb_masks:
        .word 0x0000
        .word 0x000F
        .word 0x00F0
        .word 0x00FF
        .word 0x0F00
        .word 0x0F0F
        .word 0x0FF0
        .word 0x0FFF
        .word 0xF000
        .word 0xF00F
        .word 0xF0F0
        .word 0xF0FF
        .word 0xFF00
        .word 0xFF0F
        .word 0xFFF0
        .word 0xFFFF
