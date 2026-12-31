
.equ KEY, 0xFF04
.equ SW, 0xFF00
.equ LEDR, 0xFF08
.equ HEX0, 0xFF10
.equ HEX1, 0xFF14
.equ display_task, 0xFF44
.org 0
jmp main
.org 0x0400
main:
        pushnil
        wrreg env
        call io_init,0
        drop
loop:
        call io_update,0
        drop
        jmp loop
io_init:
        
        load_abs KEY
        pushraw 2
        rand
        pushraw 1
    	rshr
        dup
        store_abs previous
        store_abs current
        pushraw 0              
        store_abs count
        pushraw 0              
        store_abs t
        pushraw 0              
        store_abs LEDR
        pushraw 0              
        store_abs last
        pushnil
        ret

io_update:
        load_abs KEY
        pushraw 2
        rand
        pushraw 1
        rshr
        store_abs current
        load_abs previous
        load_abs current
        call button_edge,2   
        brnil update
        load_abs count
        pushraw 1
        radd 
        store_abs count
        load_abs count
        pushraw 100
        req
        brnil update
        pushraw 0
        store_abs count

update:
        call switch_task, 0
        drop
        load_abs current
        store_abs previous
        load_abs count
        store_abs LEDR
        load_abs count
        call display_number,1
        drop
        pushnil
        ret
display_number:
    pushraw 0
    store_abs t
    ldarg 0
bcd:
    dup
    store_abs last
    pushraw 10
    rult
    brnil sub
    load_abs last
    call get_hex,1
    store_abs HEX0
    load_abs t
    call get_hex,1
    store_abs HEX1
    pushnil
    ret
sub:
    load_abs last
    pushraw 10
    rsub
    load_abs t
    pushraw 1
    radd
    store_abs t
    jmp bcd
button_edge:
    ldarg 1
    pushraw 1
    req
    ldarg 0
    pushraw 0
    req
    rand
    ret
switch_task:
    load_abs SW
    pushraw 3
    rand
    store_abs display_task
    pushnil    
    ret
get_hex:
    pushraw hex_table
    ldarg 0
    pushraw 2
    rshl
    radd
    load_32
    ret


previous: .word 1
current: .word 1
t: .word 0
count: .word 0
last: .word 0
hex_table:
        .word 0xC0
        .word 0xF9
        .word 0xA4
        .word 0xB0
        .word 0x99
        .word 0x92
        .word 0x82
        .word 0xF8
        .word 0x80
        .word 0x90        
        
