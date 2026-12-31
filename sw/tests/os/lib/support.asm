; Helpers for the .lisp tests (see ../check.py).

; The .lisp tests never start a task, but sys.asm needs this label.
nyan.start:
        halt

; (saved-area): the address of the save area, so that a test can look at
; the raw words without saved-ref.
t.saved_area:
        pushraw rt.saved_sp
        rawfix
        ret

; (clobber-gb): GB = 0x8000, as if another program had set its own GB.
t.clobber_gb:
        pushraw 0x8000
        wrreg gb
        pushnil
        ret

; (get-status): the STATUS register.
t.get_status:
        rdreg status
        rawfix
        ret
