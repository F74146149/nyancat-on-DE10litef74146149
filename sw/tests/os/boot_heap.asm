; The first task starts with its own empty heap (docs/os.md 3e): HP is
; 0x10800 and HL is 0x11000. A cons goes to the start of it: the pointer is
; 0x10800 with the CONS tag (1), and HP moves by 8.
; end: halt
; expect: stack  0x00010800 0x00011000 0x00010801 0x00010808
nyan.start:
        rdreg hp
        rdreg hl
        pushi 1
        pushi 2
        cons
        rdreg hp
        halt
