; rt.make_vector(n, x)：ldarg 0 = n（非負 fixnum），ldarg 1 = x
;! (extern (make-vector n x) rt.make_vector)
rt.make_vector:
        enter 1                     ; local 0 = vector
        ldarg 0
        allocv vector               ; n -- vec（payload 還沒初始化）
        stlocal 0
        ldarg 0                     ; i = n，從後面往前填
rt.make_vector.loop:
        dup                         ; i i
        pushi 0
        fxeq                        ; i (i = 0)
        brtrue rt.make_vector.done  ; i
        pushi 1
        fxsub                       ; i'          （i' = i - 1）
        dup                         ; i' i'
        ldlocal 0                   ; i' i' vec
        swap                        ; i' vec i'
        ldarg 1                     ; i' vec i' x
        objset                      ; i' vec
        drop                        ; i'
        jmp rt.make_vector.loop
rt.make_vector.done:
        drop
        ldlocal 0
        ret
