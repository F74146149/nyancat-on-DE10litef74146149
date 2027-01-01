; Lisp runtime：在 frame buffer 上畫字（tools/lispc/rt/README.md）
;
; 一個字元 8 × 8 個像素，剛好寬一個 frame buffer 的字，所以畫面是 20 欄 × 15 列。
; 不配置記憶體，也不 call 別的函式。
;
; 字型是 font8x8_basic（Daniel Hepper，public domain，源自 IBM 的 public domain VGA 字型），
; https://github.com/dhepper/font8x8 ，只留 ASCII 32–126。原檔最左邊的像素在最低位元，
; 這裡左右反過來，最左邊的像素在最高位元，和 frame buffer 一樣。

; rt.draw_char(col, row, ch, fg, bg)：在第 col 欄（0–19）、第 row 列（0–14）畫字元 ch，回傳 #nil。
; ch 是 Lisp 的字元，例如 #\A；手上是整數時先用 integer->char。不是字元時觸發 TYPE_ERROR。
; ASCII 32–126 以外的字元（包括換行）畫成 ?。fg、bg 是顏色編號，只看低 4 bit；
; 背景也會畫，所以可以直接蓋掉舊的字。col、row 不檢查範圍。
;! (extern (draw-char col row ch fg bg) rt.draw_char)
rt.draw_char:
        enter 5                     ; local 0 = bg 的字，1 = fg XOR bg，2 = 字型的位址，3 = 字型的 4 行，4 = 畫到哪裡停
        ldarg 2
        tagp char
        brnil rt.draw_char.bad
        ldarg 2
        settag fixnum
        pushi 32
        fxsub                       ; 字型表的第幾個
        dup
        fixraw
        pushraw 95
        rult                        ; 當成無號數比：小於 32 的變成很大的數，一起擋掉
        brtrue rt.draw_char.known
        drop
        pushi 31                    ; ?
rt.draw_char.known:
        fixraw
        pushraw 3
        rshl
        pushraw rt.draw_char.font
        radd
        stlocal 2                   ; 一個字元兩個字
        ldarg 4
        fixraw
        pushraw 15
        rand
        pushraw 2
        rshl
        pushraw rt.draw_char.colors
        radd
        load_32
        dup
        stlocal 0
        ldarg 3
        fixraw
        pushraw 15
        rand
        pushraw 2
        rshl
        pushraw rt.draw_char.colors
        radd
        load_32
        rxor
        stlocal 1
        ldarg 1
        fixraw
        dup
        pushraw 7
        rshl
        swap
        pushraw 5
        rshl
        radd                        ; row × 160：一列字是 8 行 × 20 個字
        ldarg 0
        fixraw
        radd
        pushraw 2
        rshl
        pushraw 16
        pushraw 16
        rshl
        radd                        ; dst
        dup
        pushraw 640
        radd
        stlocal 4                   ; 8 行 × 80 bytes
rt.draw_char.half:                  ; dst：字型的一個字是 4 行，最上面那行在最高 8 bit
        ldlocal 2
        load_32
        stlocal 3
        ldlocal 2
        pushraw 4
        radd
        stlocal 2
rt.draw_char.line:
        dup                         ; dst dst
        ldlocal 3
        pushraw 26
        rshr
        pushraw 0x3C
        rand
        pushraw rt.draw_char.masks
        radd
        load_32
        pushraw 16
        rshl
        ldlocal 3
        pushraw 22
        rshr
        pushraw 0x3C
        rand
        pushraw rt.draw_char.masks
        radd
        load_32
        ror
        ldlocal 1
        rand
        ldlocal 0
        rxor
        store_32                    ; dst（算法和 fb.asm 的 rt.fb_mono 一樣）
        ldlocal 3
        pushraw 8
        rshl
        stlocal 3
        pushraw 80
        radd                        ; 下一行
        dup
        ldlocal 4
        req
        brtrue rt.draw_char.done
        dup
        ldlocal 4
        pushraw 320
        rsub
        req                         ; 畫完 4 行：換下一個字型的字
        brtrue rt.draw_char.half
        jmp rt.draw_char.line
rt.draw_char.done:
        pushnil
        ret
rt.draw_char.bad:
        pushnil
        fixraw                      ; TYPE_ERROR，不會往下走

; 下面兩張表和 fb.asm 的 rt.fb_colors、rt.fb_masks 內容一樣。各放一份，
; 這樣只畫字的程式不用加 fb.asm：IDE 只看 Lisp 用到的函式加檔案，不會再找檔案之間的關係。
rt.draw_char.colors:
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
rt.draw_char.masks:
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

; 每個字元兩個字：第一個是上面 4 行，第二個是下面 4 行；每 8 bit 一行，由上到下是高到低。
rt.draw_char.font:
        .word 0x00000000, 0x00000000   ; 32：空白
        .word 0x183C3C18, 0x18001800   ; 33：!
        .word 0x6C6C0000, 0x00000000   ; 34："
        .word 0x6C6CFE6C, 0xFE6C6C00   ; 35：#
        .word 0x307CC078, 0x0CF83000   ; 36：$
        .word 0x00C6CC18, 0x3066C600   ; 37：%
        .word 0x386C3876, 0xDCCC7600   ; 38：&
        .word 0x6060C000, 0x00000000   ; 39：'
        .word 0x18306060, 0x60301800   ; 40：(
        .word 0x60301818, 0x18306000   ; 41：)
        .word 0x00663CFF, 0x3C660000   ; 42：*
        .word 0x003030FC, 0x30300000   ; 43：+
        .word 0x00000000, 0x00303060   ; 44：,
        .word 0x000000FC, 0x00000000   ; 45：-
        .word 0x00000000, 0x00303000   ; 46：.
        .word 0x060C1830, 0x60C08000   ; 47：/
        .word 0x7CC6CEDE, 0xF6E67C00   ; 48：0
        .word 0x30703030, 0x3030FC00   ; 49：1
        .word 0x78CC0C38, 0x60CCFC00   ; 50：2
        .word 0x78CC0C38, 0x0CCC7800   ; 51：3
        .word 0x1C3C6CCC, 0xFE0C1E00   ; 52：4
        .word 0xFCC0F80C, 0x0CCC7800   ; 53：5
        .word 0x3860C0F8, 0xCCCC7800   ; 54：6
        .word 0xFCCC0C18, 0x30303000   ; 55：7
        .word 0x78CCCC78, 0xCCCC7800   ; 56：8
        .word 0x78CCCC7C, 0x0C187000   ; 57：9
        .word 0x00303000, 0x00303000   ; 58：:
        .word 0x00303000, 0x00303060   ; 59：;
        .word 0x183060C0, 0x60301800   ; 60：<
        .word 0x0000FC00, 0x00FC0000   ; 61：=
        .word 0x6030180C, 0x18306000   ; 62：>
        .word 0x78CC0C18, 0x30003000   ; 63：?
        .word 0x7CC6DEDE, 0xDEC07800   ; 64：@
        .word 0x3078CCCC, 0xFCCCCC00   ; 65：A
        .word 0xFC66667C, 0x6666FC00   ; 66：B
        .word 0x3C66C0C0, 0xC0663C00   ; 67：C
        .word 0xF86C6666, 0x666CF800   ; 68：D
        .word 0xFE626878, 0x6862FE00   ; 69：E
        .word 0xFE626878, 0x6860F000   ; 70：F
        .word 0x3C66C0C0, 0xCE663E00   ; 71：G
        .word 0xCCCCCCFC, 0xCCCCCC00   ; 72：H
        .word 0x78303030, 0x30307800   ; 73：I
        .word 0x1E0C0C0C, 0xCCCC7800   ; 74：J
        .word 0xE6666C78, 0x6C66E600   ; 75：K
        .word 0xF0606060, 0x6266FE00   ; 76：L
        .word 0xC6EEFEFE, 0xD6C6C600   ; 77：M
        .word 0xC6E6F6DE, 0xCEC6C600   ; 78：N
        .word 0x386CC6C6, 0xC66C3800   ; 79：O
        .word 0xFC66667C, 0x6060F000   ; 80：P
        .word 0x78CCCCCC, 0xDC781C00   ; 81：Q
        .word 0xFC66667C, 0x6C66E600   ; 82：R
        .word 0x78CCE070, 0x1CCC7800   ; 83：S
        .word 0xFCB43030, 0x30307800   ; 84：T
        .word 0xCCCCCCCC, 0xCCCCFC00   ; 85：U
        .word 0xCCCCCCCC, 0xCC783000   ; 86：V
        .word 0xC6C6C6D6, 0xFEEEC600   ; 87：W
        .word 0xC6C66C38, 0x386CC600   ; 88：X
        .word 0xCCCCCC78, 0x30307800   ; 89：Y
        .word 0xFEC68C18, 0x3266FE00   ; 90：Z
        .word 0x78606060, 0x60607800   ; 91：[
        .word 0xC0603018, 0x0C060200   ; 92：\
        .word 0x78181818, 0x18187800   ; 93：]
        .word 0x10386CC6, 0x00000000   ; 94：^
        .word 0x00000000, 0x000000FF   ; 95：_
        .word 0x30301800, 0x00000000   ; 96：`
        .word 0x0000780C, 0x7CCC7600   ; 97：a
        .word 0xE060607C, 0x6666DC00   ; 98：b
        .word 0x000078CC, 0xC0CC7800   ; 99：c
        .word 0x1C0C0C7C, 0xCCCC7600   ; 100：d
        .word 0x000078CC, 0xFCC07800   ; 101：e
        .word 0x386C60F0, 0x6060F000   ; 102：f
        .word 0x000076CC, 0xCC7C0CF8   ; 103：g
        .word 0xE0606C76, 0x6666E600   ; 104：h
        .word 0x30007030, 0x30307800   ; 105：i
        .word 0x0C000C0C, 0x0CCCCC78   ; 106：j
        .word 0xE060666C, 0x786CE600   ; 107：k
        .word 0x70303030, 0x30307800   ; 108：l
        .word 0x0000CCFE, 0xFED6C600   ; 109：m
        .word 0x0000F8CC, 0xCCCCCC00   ; 110：n
        .word 0x000078CC, 0xCCCC7800   ; 111：o
        .word 0x0000DC66, 0x667C60F0   ; 112：p
        .word 0x000076CC, 0xCC7C0C1E   ; 113：q
        .word 0x0000DC76, 0x6660F000   ; 114：r
        .word 0x00007CC0, 0x780CF800   ; 115：s
        .word 0x10307C30, 0x30341800   ; 116：t
        .word 0x0000CCCC, 0xCCCC7600   ; 117：u
        .word 0x0000CCCC, 0xCC783000   ; 118：v
        .word 0x0000C6D6, 0xFEFE6C00   ; 119：w
        .word 0x0000C66C, 0x386CC600   ; 120：x
        .word 0x0000CCCC, 0xCC7C0CF8   ; 121：y
        .word 0x0000FC98, 0x3064FC00   ; 122：z
        .word 0x1C3030E0, 0x30301C00   ; 123：{
        .word 0x18181800, 0x18181800   ; 124：|
        .word 0xE030301C, 0x3030E000   ; 125：}
        .word 0x76DC0000, 0x00000000   ; 126：~
