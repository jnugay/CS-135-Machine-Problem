.data
.align 2
test_row: .word 2, 2, 2, 2
entry_sp: .word 0
fail_msg: .asciz "FAIL: Calling convention violated!\n"
pass_msg: .asciz "PASS: Calling convention preserved!\n"
.text
    j cc_test
.globl cc_test
cc_test:
    andi sp, sp, -16
    la t0, entry_sp
    sw sp, 0(t0)
    li s0, 0xDEADBEEF
    li s1, 0xCAFEBABE
    li s2, 0x12345678
    li s3, 0x87654321
    li s4, 4
    li s5, 5
    li s6, 6
    li s7, 7
    li s8, 8
    li s9, 9
    li s10, 10
    li s11, 11
    la a0, test_row
    li a1, 4
    jal ra, slide_line
cc_return:
    la t0, cc_return
    bne ra, t0, cc_fail
    li t0, 8
    bne a0, t0, cc_fail
    li t0, 1
    bne a1, t0, cc_fail
    li t0, 0xDEADBEEF
    bne s0, t0, cc_fail
    li t0, 0xCAFEBABE
    bne s1, t0, cc_fail
    li t0, 0x12345678
    bne s2, t0, cc_fail
    li t0, 0x87654321
    bne s3, t0, cc_fail
    li t0, 4
    bne s4, t0, cc_fail
    li t0, 5
    bne s5, t0, cc_fail
    li t0, 6
    bne s6, t0, cc_fail
    li t0, 7
    bne s7, t0, cc_fail
    li t0, 8
    bne s8, t0, cc_fail
    li t0, 9
    bne s9, t0, cc_fail
    li t0, 10
    bne s10, t0, cc_fail
    li t0, 11
    bne s11, t0, cc_fail
    la t0, entry_sp
    lw t0, 0(t0)
    bne sp, t0, cc_fail
    la a0, pass_msg
    li a7, 4
    ecall
    li a7, 10
    ecall
cc_fail:
    la a0, fail_msg
    li a7, 4
    ecall
    li a0, 1
    li a7, 93
    ecall