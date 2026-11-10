.text
.align  2
.globl  _start

_start:
    nop

    li  x1, 0x00007e00
    li  x2, 0xb6db6db7
    li  x4, 0x00001200
    mul x3, x1, x2
    bne x3, x4, fail

    li  x1, 0x00000000
    li  x2, 0x00000000
    li  x4, 0x00000000
    mul x3, x1, x2
    bne x3, x4, fail

    li  x1, 0x00000001
    li  x2, 0x00000001
    li  x4, 0x00000001
    mul x3, x1, x2
    bne x3, x4, fail

    li  x1, 0x00000003
    li  x2, 0x00000007
    li  x4, 0x00000015
    mul x3, x1, x2
    bne x3, x4, fail

    li  x1, 0xaaaaaaab
    li  x2, 0x0002fe7d
    li  x4, 0x0000ff7f
    mul x3, x1, x2
    bne x3, x4, fail

    li  x1, 0xffffffff
    li  x2, 0xffffffff
    li  x4, 0x00000001
    mul x3, x1, x2
    bne x3, x4, fail

    li  x1, 0x00000001
    li  x2, 0xffffffff
    li  x4, 0xffffffff
    mul x3, x1, x2
    bne x3, x4, fail

    li  x1, 0xffffffff
    li  x2, 0x00000001
    li  x4, 0xffffffff
    mul x3, x1, x2
    bne x3, x4, fail

fail:
    nop

.end _start
.size _start, .-_start
