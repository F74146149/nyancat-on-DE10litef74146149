;! (extern (syscall0 i) rt.syscall0)
rt.syscall0:
    ldarg 0
    trap user
    ret
