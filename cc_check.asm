# Checkpoint 2.3

# 9.1 End-to-End I/O Diff Check
# Open in bash git(bash)

# 1.1 Run for <sample1>
#    export JAVA=java
#    "$JAVA" -jar tools/rars1_6.jar ae1 se2 nc sm main.s <tests/sample1.in> sample1.out
#    diff -u -B -w tests/sample1.expected sample1.out
# PASSED

# 1.2 Run for <sample2>
#    export JAVA=java
#    "$JAVA" -jar tools/rars1_6.jar ae1 se2 nc sm main.s <tests/sample2.in> sample2.out
#    diff -u -B -w tests/sample2.expected sample2.out
# PASSED

# 1.3 Run for <sample3>
#    export JAVA=java
#    "$JAVA" -jar tools/rars1_6.jar ae1 se2 nc sm main.s <tests/sample3.in> sample3.out
#    diff -u -B -w tests/sample3.expected sample3.out
# DOES NOT PASS YET

# 2. No output means it passed

#---------------------------------------

# 9.2. Calling-Convention and Stack Sanity Check(for slide_line)
# 1. files are located in the same directory (cc_check.asm, main.s, engine.s, and tools/rars1_6.jar)
# 2. Open bash (git bash) terminal in the directory
# 3. Run
#     export JAVA=java
#    "$JAVA" -jar tools/rars1_6.jar ae1 se2 nc cc_check.asm main.s
# 4. Should output "PASS: Calling convention preserved!"
# PASSED

# 9.3 Python Automated Regression Tests
# 1. Run 
#    export JAVA = java
#    / usr / bin / python3 -m unittest discover -s tests -v
# PYTHON FILE WHERE

# 9.4 Additional Test Coverage Checklist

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
