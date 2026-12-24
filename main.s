# a0-a7, t0-t6 : temporary registers
# s0-s11, sp : restored before returning
# ra : saved by any function that calls another

# Cell values | 0 empty |-1 wall |-2 portal | 2, 4, 8, ... 2^n are tiles |

# Macros as suggested by hints
.macro push_frame
    addi sp, sp, -64
    sw ra, 60(sp)
    sw s0, 56(sp)
    sw s1, 52(sp)
    sw s2, 48(sp)
    sw s3, 44(sp)
    sw s4, 40(sp)
    sw s5, 36(sp)
    sw s6, 32(sp)
    sw s7, 28(sp)
    sw s8, 24(sp)
    sw s9, 20(sp)
    sw s10, 16(sp)
    sw s11, 12(sp)
.end_macro

.macro pop_frame
    lw ra, 60(sp)
    lw s0, 56(sp)
    lw s1, 52(sp)
    lw s2, 48(sp)
    lw s3, 44(sp)
    lw s4, 40(sp)
    lw s5, 36(sp)
    lw s6, 32(sp)
    lw s7, 28(sp)
    lw s8, 24(sp)
    lw s9, 20(sp)
    lw s10, 16(sp)
    lw s11, 12(sp)
    addi sp, sp, 64
.end_macro

.data
board_n: .word 0
seed: .word 0
spawn_mode: .word 0
score: .word 0
# 16 x 16 = 256 words , 256 x 4 = 1024 bytes
board: .space 1024

str_score: .asciz "SCORE: "
str_final: .asciz "FINAL SCORE: "
str_hint: .asciz "HINT: "
str_error: .asciz "ERROR: invalid input!\n"

.text
.globl main
main:
    andi sp, sp, -16

    # Reading N
    li a7, 5 # syscall for read int
    ecall
    bnez a0, main_check_n
    li a7, 5
    ecall
main_check_n:
    li t0, 2 # smallest N = 2
    blt a0, t0, main_error # error if less than 2
    li t0, 16 # largest N = 16
    bgt a0, t0, main_error # error if greater than 16
    la t0, board_n
    sw a0, 0(t0)

    # read a non negative seed
    li a7, 5
    ecall
    bltz a0, main_error
    la t0, seed
    sw a0, 0(t0)

    # read spawn flag (0 or 1)
    li a7, 5
    ecall
    li t0, 1
    bgtu a0, t0, main_error
    la t0, spawn_mode
    sw a0, 0(t0)

    # read N * N cells
    la t0, board_n
    lw t0, 0(t0)
    mul s0, t0, t0 # s0 = cells left to read
    la s1, board # s1 = address of the next cell
main_read_cell:
    li a7, 5
    ecall
    sw a0, 0(s1)
    addi s1, s1, 4
    addi s0, s0, -1
    bnez s0, main_read_cell

    # set score = 0, then print the starting board
    la t0, score
    sw zero, 0(t0)
    jal ra, print_state

main_command: # loop for user input in game
    li a7, 12 # syscall to read character
    ecall
    bltz a0, main_quit # input ended without a Q
    li t0, 32 # space
    ble a0, t0, main_command # skip spaces and new lines
    li t0, 97 # 'a', where lowercase letters start
    blt a0, t0, main_check_command # already a capital
    addi a0, a0, -32 # lowercase to capital
main_check_command:
    li t0, 81 # 'Q' is for quit
    beq a0, t0, main_quit

    li a2, 0 # a2 = direction for make_move
    li t0, 87 # 'W'
    beq a0, t0, main_move
    li a2, 1
    li t0, 65 # 'A'
    beq a0, t0, main_move
    li a2, 2
    li t0, 83 # 'S'
    beq a0, t0, main_move
    li a2, 3
    li t0, 68 # 'D'
    beq a0, t0, main_move
    j main_command # ignore any other letter

main_move:
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    jal ra, make_move # returns a0 = points, a1 = changed
    la t0, score
    lw t1, 0(t0)
    add t1, t1, a0 # score = score + points
    sw t1, 0(t0)
    jal ra, print_state # print even if nothing moved
    j main_command

main_quit:
    la a0, str_final
    li a7, 4 # syscall for print string
    ecall
    la t0, score
    lw a0, 0(t0)
    li a7, 1 # syscall for print int
    ecall
    li a0, 10 # newline
    li a7, 11 # syscall for print char
    ecall
    li a7, 10 # exit
    ecall

main_error:
    la a0, str_error
    li a7, 4
    ecall
    li a7, 10
    ecall


print_state: # print the score and the board
# in : nothing (reads score, board_n and board) | out: nothing
# FOR Stack frame documentation, 32 bytes:
# 28 ra | 24 s0 | 20 s1 | 16 s2 | 12 s3 | 0-8 unused
    addi sp, sp, -32
    sw ra, 28(sp)
    sw s0, 24(sp)
    sw s1, 20(sp)
    sw s2, 16(sp)
    sw s3, 12(sp)

    la a0, str_score
    li a7, 4
    ecall
    la t0, score
    lw a0, 0(t0)
    li a7, 1
    ecall
    li a0, 10 # new line
    li a7, 11
    ecall

    la s0, board # s0 = board address
    la t0, board_n
    lw s1, 0(t0) # s1 = N
    li s2, 0 # s2 = r

print_state_row:
    li s3, 0 # s3 = c

print_state_cell:
    beqz s3, print_state_load # no space before the first cell
    li a0, 32 # space
    li a7, 11
    ecall

print_state_load:
    mul t0, s2, s1 # r * N
    add t0, t0, s3 # r * N + c
    slli t0, t0, 2 # times 4 bytes
    add t0, s0, t0 # board + 4(rN + c)
    lw t1, 0(t0) # t1 = cell value

    beqz t1, print_state_empty
    li t2, -1 # wall
    beq t1, t2, print_state_wall
    li t2, -2 # portal
    beq t1, t2, print_state_portal

    mv a0, t1 # numbered tile
    li a7, 1
    ecall
    j print_state_next

print_state_empty:
    # '.'
    li a0, 46
    j print_state_symbol
print_state_wall:
    # '#'
    li a0, 35
    j print_state_symbol
print_state_portal:
    # '@'
    li a0, 64
print_state_symbol:
    li a7, 11
    ecall

print_state_next:
    addi s3, s3, 1
    blt s3, s1, print_state_cell

    li a0, 10 # end of the row
    li a7, 11
    ecall
    addi s2, s2, 1
    blt s2, s1, print_state_row

    lw s3, 12(sp)
    lw s2, 16(sp)
    lw s1, 20(sp)
    lw s0, 24(sp)
    lw ra, 28(sp)
    addi sp, sp, 32
    ret

.include "engine.s"
# commented out because not needed yet
# .include "history.s"
# .include "graphics.s"