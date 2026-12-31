;!(extern (enable-interrupts) sys.enable_interrupts)
sys.enable_interrupts:
    pushraw 1
    wrreg status
    pushnil
    ret

;!(extern (use-os-globals) sys.use_os_globals)
sys.use_os_globals:
    pushraw os.globals
    wrreg gb
    pushnil
    ret

;!(extern (task-entry i) sys.task_entry)
sys.task_entry:
    pushraw programs.table
    ldarg 0
    fixraw
    pushraw 2
    rshl
    radd
    load_32
    rawfix
    ret

;!(extern (peek addr) sys.peek)
sys.peek:
    ldarg 0
    fixraw
    load_32
    ret

;!(extern (poke! addr v) sys.poke)
sys.poke:
    ldarg 0
    fixraw
    ldarg 1
    store_32
    pushnil
    ret

;!(extern (saved-ref i) sys.saved_ref)
sys.saved_ref:
    pushraw rt.saved_sp
    ldarg 0
    fixraw
    pushraw 2
    rshl
    radd

    load_32

    ldarg 0
    pushi 4
    fxeq
    brtrue sys.saved_ref.done
    rawfix
sys.saved_ref.done:
    ret 


;!(extern (saved-set! i v) sys.saved_set)
sys.saved_set:
    pushraw rt.saved_sp
    ldarg 0
    fixraw
    pushraw 2
    rshl
    radd
    ldarg 1

    ldarg 0
    pushi 4
    fxeq
    brtrue sys.saved_set.done
    fixraw
sys.saved_set.done:
    store_32
    pushnil
    ret 
