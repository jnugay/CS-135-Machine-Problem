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
seed: .word 1234567 #arbitrary integer != 0 
spawn_mode: .word 0
live_mode:  .word 0
score: .word 0
undo_head: .word 0 # newest saved record in each list (0 = empty list)
redo_head: .word 0
.globl hist_free
hist_free: .word 0 # old records that can be reused
# 16 x 16 = 256 words , 256 x 4 = 1024 bytes
old_board: .space 1024
board: .space 1024

str_score: .asciz "SCORE: "
str_final: .asciz "FINAL SCORE: "
str_hint: .asciz "HINT: "
str_hint_none: .asciz "NONE"
str_error: .asciz "ERROR: invalid input!\n"
str_prompt: .asciz "Enter N (2 to 16): "

str_game_over_banner: .asciz "GAME OVER\n"
str_game_over_close: .asciz "No valid moves remaining.\n"

.text
.globl main
main:
    andi sp, sp, -16

    # Reading N
    li a7, 5 # syscall for read int
    ecall
    
    # check if live mode (then use MMIO) or not (then use I/O)
    li t0, 1
    beq a0, t0, main_set_live
    li t0, -2
    beq a0, t0, main_generate # -2 = new board, but normal input and no drawing
    bnez a0, main_check_n
   
    li a7, 5
    ecall
    
    j main_check_n
   
main_set_live:
    la t0, live_mode
    li t1, 1
    sw t1, 0(t0)

main_generate: # modes 1 and -2: make a new board with two starting tiles
    la a0, str_prompt
    li a7, 4
    ecall
    li a7, 5
    ecall
    li t0, 2
    blt a0, t0, main_generate # ask again until N is 2 to 16
    li t0, 16
    bgt a0, t0, main_generate
    la t0, board_n
    sw a0, 0(t0)

    li a7, 30 # syscall for system time, a0 = lower 32 bits
    ecall
    slli a0, a0, 1 # keep the lower 31 bits
    srli a0, a0, 1
    la t0, seed
    sw a0, 0(t0)
    la t0, spawn_mode
    li t1, 1 # moves always spawn tiles in these modes
    sw t1, 0(t0)

    li s0, 2 # s0 = starting tiles left, the board is already empty
main_generate_tile:
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    jal ra, spawn_tile # returns a0 = empty cells to skip, a1 = 2 or 4
    la t1, board # t1 = current cell
main_generate_find:
    lw t0, 0(t1)
    bnez t0, main_generate_next # not empty
    beqz a0, main_generate_place # this is the chosen cell
    addi a0, a0, -1
main_generate_next:
    addi t1, t1, 4
    j main_generate_find
main_generate_place:
    sw a1, 0(t1)
    addi s0, s0, -1
    bnez s0, main_generate_tile
    j main_cells_ok # skip reading seed, spawn flag and cells
   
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
    li s2, 0 # s2 = number of portals
    
main_read_cell:
    li a7, 5
    ecall
    li t0, -2
    blt a0, t0, main_error # no cell can be below -2
    bne a0, t0, main_read_cell_save
    addi s2, s2, 1 # count the portals
main_read_cell_save:
    sw a0, 0(s1)
    addi s1, s1, 4
    addi s0, s0, -1
    bnez s0, main_read_cell
    beqz s2, main_cells_ok
    li t0, 2
    bne s2, t0, main_error # portals must be 0 or 2
main_cells_ok:

    # set score = 0, then print the starting board
    la t0, score
    sw zero, 0(t0)
    jal ra, print_state
    
    # render using graphics
    la t0, live_mode
    lw t0, 0(t0)
    beqz t0, main_command # no drawing outside live mode
    la a0, board  # a0 = addr of board
    la t0, board_n 
    lw a1, 0(t0) # a1 = N
    li a2, -1 # a2 = -1 (no hint)
    jal ra, render_board

main_command: # loop for user input in game
    la t0, live_mode
    lw t0, 0(t0)
    bnez t0, main_read_live # readu using mmio
    
    #read from standard input
    li a7, 12 
    ecall
    j main_process_live
    
main_read_live:
    jal ra, poll_key # control is in MMIO keyboard
    
main_process_live:
    bltz a0, main_quit # input ended without a Q
    li t0, 32 # space
    ble a0, t0, main_command # skip spaces and new lines
    li t0, 97 # 'a', where lowercase letters start
    blt a0, t0, main_check_command # already a capital
    addi a0, a0, -32 # lowercase to capital
    
main_check_command:
    li t0, 81 # 'Q' is for quit
    beq a0, t0, main_quit
    
    li t0, 72 # 'H' for hint
    beq a0, t0, main_hint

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
    li t0, 85 # 'U'
    beq a0, t0, main_undo
    li t0, 82 # 'R'
    beq a0, t0, main_redo
    j main_command # ignore any other letter

main_undo:
    la s2, undo_head # s2 = list to go back to
    la s3, redo_head # s3 = list that saves the current state
    j main_history
main_redo:
    la s2, redo_head
    la s3, undo_head
main_history:
    lw t0, 0(s2)
    beqz t0, main_history_print # nothing to undo or redo
    mv a0, s3
    jal ra, push_snapshot # save the current state
    mv a0, s2
    jal ra, restore_linked_snapshot # go back to the saved state
main_history_print:
    jal ra, print_state # print even if nothing changed
    la t0, live_mode
    lw t0, 0(t0)
    beqz t0, main_command # no drawing outside live mode
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    li a2, -1
    jal ra, render_board
    j main_command

main_move:
    mv s4, a2
    
    la a0, undo_head
    jal ra, push_snapshot # save the state before the move, lowers sp
    
    la t0, board_n # load address of N
    lw t0, 0(t0) # read N
    mul t0, t0, t0 # t0 = N * N cells
    la t1, board # source = current board
    la t2, old_board # dest = old_board copy
    
main_copy_old_loop:
    lw t3, 0(t1) # load cell from board
    sw t3, 0(t2) # store cell into old_board
    addi t1, t1, 4 # next source word
    addi t2, t2, 4 # next dest word
    addi t0, t0, -1 
    bnez t0, main_copy_old_loop # loop until all cells copied

    la a0, board # a0 = board address
    la t0, board_n # load address of N
    lw a1, 0(t0) # a1 = N
    mv a2, s4 # restore direction
    jal ra, make_move 

    bnez a1, main_move_changed
    la a0, undo_head
    jal ra, discard_snapshot # nothing moved, so drop the saved state
    j main_move_check_over

    
main_move_changed:
    la t0, score 
    lw t1, 0(t0) 
    add t1, t1, a0 
    sw t1, 0(t0) 

    la t0, live_mode
    lw t0, 0(t0)
    beqz t0, main_move_clear_redo # no drawing outside live mode
    la a0, old_board # a0 = old_board address
    la a1, board # a1 = new board address
    la t0, board_n # load address of N
    lw a2, 0(t0) # a2 = N
    mv a3, s4 # a3 = direction (0=W, 1=A, 2=S, 3=D)
    jal ra, animate_move # draw 3 intermediate slide frames
    
main_move_clear_redo:
    la a0, redo_head
    jal ra, clear_history # a new move means nothing to redo
    
    la t0, spawn_mode
    lw t0, 0(t0)
    beqz t0, main_move_check_over # spawnding disabled
    
    #randomizer part
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    jal ra, spawn_tile
    #a0: slot index
    #a1: number (2 or 4)
    beqz a1, main_move_check_over #Board is full, skip placement
    
    la t0, board_n
    lw t0, 0(t0)
    mul t0, t0, t0 # board size
    la t1, board #current cell
    
main_place_loop:
    lw t2, 0(t1) # current slot value
    bnez t2, main_place_next #skip other characters
    beqz a0, main_place_store #store if empty
    addi a0, a0, -1 
    
main_place_next:
    addi t1, t1, 4 #move to next slot
    addi t0, t0, -1
    bnez t0, main_place_loop #loop until found index slot

main_place_store:
    sw a1, 0(t1) #write 2 or 4 on the board
    
main_move_check_over:
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    jal ra, is_game_over #a0 = 1 is gameover, else 0
    bnez a0, main_game_over
    
    jal ra, print_state # print even if nothing moved
    la t0, live_mode
    lw t0, 0(t0)
    beqz t0, main_command # no drawing outside live mode
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    li a2, -1
    jal ra, render_board
    j main_command
    
main_game_over:
    la t0, live_mode
    lw t0, 0(t0)
    beqz t0, main_game_over_print # no drawing outside live mode
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    li a2, -1
    jal ra, render_board
main_game_over_print:
    jal ra, print_game_over
    li a7, 10
    ecall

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
    
main_hint:
    li a7, 5
    ecall
    mv a2, a0
    
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    la t0, seed
    lw a3, 0(t0)
    la t0, spawn_mode
    lw a4, 0(t0)
    jal ra, solve_dfs
    
    mv s0, a0
    la t0, score
    lw t1, 0(t0)
    add s1, t1, a1
    
    la a0, str_hint
    li a7, 4
    ecall
    
    bltz s0, main_hint_none
    beqz s0, main_hint_w
    li t0, 1
    beq s0, t0, main_hint_a
    li t0, 2
    beq s0, t0, main_hint_s
    j main_hint_d
    
main_hint_w:
    li a0, 87 # 'W'
    j main_hint_print_direction
main_hint_a:
    li a0, 65 # 'A'
    j main_hint_print_direction
main_hint_s:
    li a0, 83 # 'S'
    j main_hint_print_direction
main_hint_d:
    li a0, 68 # 'D'
    j main_hint_print_direction

main_hint_print_direction:
    li a7, 11
    ecall
    j main_hint_print_score
    
main_hint_none:
    la a0, str_hint_none
    li a7, 4
    ecall
    
main_hint_print_score:
    li a0, 32
    li a7, 11
    ecall # ' '
    
    mv a0, s1
    li a7, 1
    ecall # 'int'
    li a0, 10
    li a7, 11 # '\n'
    ecall
    
    #for graphics rendering
    la t0, live_mode
    lw t0, 0(t0)
    beqz t0, main_command
    
    la a0, board
    la t0, board_n
    lw a1, 0(t0)
    mv a2, s0
    jal ra, render_board
    j main_command  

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
   
spawn_tile: # Randomizer that fills the empty slot after every valid turn
# in : a0 = board address, a1 = board length
# out: a0 = selected empty cell, a1 = tile value (2 or 4, or 0 if full)
# FOR Stack frame documentation, 0 bytes:
    mul t0, a1, a1 # board size aka num of cells to check
    mv t1, a0 # starting cell
    li t2, 0 # empty cell counter
	
spawn_tile_count_empty_loop:
    lw t3, 0(t1) #cell value
    bnez t3, spawn_tile_count_next #skip non empty
    addi t2, t2, 1 
	
spawn_tile_count_next:
    addi t1, t1, 4 # move to next cell
    addi t0, t0, -1
    bnez t0, spawn_tile_count_empty_loop
	
    bnez t2, spawn_tile_pick_slot_num #move to lcg
    #else return no empty slots
    li a0, 0
    li a1, 0
    ret

spawn_tile_pick_slot_num:
    la t0, seed #address of seed
    lw t1, 0(t0) # seed value
	
    #LCG Formula
    #Sk+1 = (1103515245 * Sk + 12345) mod 2^31
    #Sk = seed
    li t3, 1103515245
    li t4, 12345
	
    #Generate S_1 for slot
    mul t1, t1, t3 # 1103515245 * Sk
    add t1, t1, t4 # _ + 12345
    slli t1, t1, 1 # __ mod 2^31 
    srli t1, t1, 1 # S_1 = t1
	
    remu t6, t1, t2 #t6 = chosen cell index
	
    #Generate S_2 for number
    mul t1, t1, t3 #1103515245 * S_1
    add t1, t1, t4 # _ + 12345
    slli t1, t1, 1 # __ mod 2^31 
    srli t1, t1, 1 #S_2 = t1
	
    sw t1, 0(t0) # new seed

    li t4, 10
    remu t5, t1, t4 # t5 = chosen number 
    li a1, 2 # default tile = 2
    bnez t5, spawn_tile_done # if (S_2 mod 10 != 0), keep 2
    li a1, 4 # else set tile = 4
	
spawn_tile_done: #return results
    mv a0, t6 
    ret


is_game_over:# Checks if there are no valid moves left
# in : a0:board address, a1 = board length
# out: a0 = result (1 if game over, 0 if not)
# FOR Stack frame documentation, 1088 bytes board at offset 64)
# 0 ra | 4 s0 | 8 s1 | 12 s2 | 16  s3 | 20-60 padding | 64-1087 board copy (16*16 = 256 words = 1024 bytes)

    addi sp, sp, -1088
    sw ra, 0(sp)
    sw s0, 4(sp)
    sw s1, 8(sp)
    sw s2, 12(sp)
    sw s3, 16(sp)
    
    #store address and board info in stack
    mv s0, a0
    mv s1, a1
    mul s2, s1, s1
    
    #check board for empty cell
    mv t0, s0 # current cell
    mv t1, s2 # remaining cell counter
    
is_game_over_empty_loop:
    lw t2, 0(t0) #value of current cell
    beqz t2, is_game_over_false # empty cell - not game over
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, is_game_over_empty_loop

    #board is full, check if there are any more valid moves
    li s3, 0
    
is_game_over_direction_loop:
    # copies cell from live board 
    mv t0, s0 #start of live board
    addi t1, sp, 64 # start of temp board
    mv t2, s2 # left to copy
    
is_game_over_copy_loop:
    lw t3, 0(t0) #copy
    sw t3, 0(t1) #paste
    addi t0, t0, 4
    addi t1, t1, 4
    addi t2, t2, -1
    bnez t2, is_game_over_copy_loop #repeat for the whole board
    
    # test moves
    addi a0, sp, 64 # address of temp board
    mv a1, s1 # board length
    mv a2, s3 # direction being tested WASD
    jal ra, make_move #ao = points (not needed), a1 = changed (0 or 1)
    bnez a1, is_game_over_false # if legal move => not game over
    
    # try next direction
    addi s3, s3, 1
    li t0, 4
    blt s3, t0, is_game_over_direction_loop # loop for WASD
    
    # if all direction moves are invalid => game over
    li a0, 1
    j is_game_over_done
    
is_game_over_false:
    li a0, 0 # return 0 = not game over
    
is_game_over_done:
    #restore sp
    lw s3, 16(sp)
    lw s2, 12(sp)
    lw s1, 8(sp)
    lw s0, 4(sp)
    lw ra, 0(sp)
    addi sp, sp, 1088
    ret
    
print_game_over:# Display banner, final board, final score, and a closing message
# in : none | out: none
# FOR Stack frame documentation, 16 bytes
# 12 ra | 0-8 padding

    addi sp, sp, -16
    sw ra, 12(sp)
    
    la a0, str_game_over_banner #print banner
    li a7, 4
    ecall
    
    jal ra, print_state #print score and final board
    
    la a0, str_final
    li a7, 4
    ecall
    la t0, score
    lw a0, 0(t0)
    li a7, 1
    ecall
    li a0, 10
    li a7, 11
    ecall
    
    la a0, str_game_over_close #closing message
    li a7, 4
    ecall
    
    #restore sp
    lw ra, 12(sp)
    addi sp, sp, 16
    ret
    
    
.include "engine.s"
.include "history.s"
.include "graphics.s"