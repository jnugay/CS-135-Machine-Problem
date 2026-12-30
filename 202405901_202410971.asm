# main.s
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
    
    
# .include "engine.s"
.text

.globl slide_line
slide_line: # slide one line toward index 0
# in : a0 = line address, a1 = N
# out: a0 = gain, a1 = 1 if the line changed, else 0
# FOR Stack frame documentation: no frame (calls nothing, uses only a and t registers)
    mv t0, a0 # t0 = address of the cell being read
    mv t1, a0 # t1 = address of the next free spot
    mv t2, a1 # t2 = cells left to read
    li a0, 0 # gain
    li a1, 0 # changed = 0
    li t4, 0 # t4 = value of the last placed tile (0 = none)
    li t5, -1 # t5 = wall #
    li t6, -2 # t6 = teleporter @

slide_line_loop:
    lw t3, 0(t0) # t3 = cell value
    beqz t3, slide_line_next # skip empty cells
    beq t3, t5, slide_line_wall #movement blocked by a wall
    beq t3, t6, slide_line_portal #teleport
    beq t3, t4, slide_line_merge # same as the last tile
    beq t0, t1, slide_line_placed # already in the right spot
    sw t3, 0(t1) # move the tile
    sw zero, 0(t0) # empty its old spot
    li a1, 1 # changed = 1

slide_line_placed:
    mv t4, t3 # remember this tile
    addi t1, t1, 4 # that spot is taken, go to the next one

slide_line_next:
    addi t0, t0, 4
    addi t2, t2, -1
    bnez t2, slide_line_loop
    ret

slide_line_merge: # given the last placed tile is at -4(t1)
    add t3, t3, t3 # double the value
    sw t3, -4(t1) # save it over the last placed tile
    sw zero, 0(t0) # empty cell being read
    add a0, a0, t3 # gain = gain + new value
    li a1, 1 # changed = 1
    li t4, 0 # this tile can't merge again
    j slide_line_next
    
slide_line_wall:
    addi t1, t0, 4
    li t4, 0 #cant merge with a wall between
    j slide_line_next

slide_line_portal:
    addi t1, t0, 4
    li t4, 0 #cant merge with a portal between
    j slide_line_next
    
    

.globl transform_board
transform_board: # change the board in place
# in : a0 = board address, a1 = N, a2 = op (0 transpose, 1 reverse each row)
# out: nothing
# FOR Stack frame documentation: no frame (calls nothing, uses only a and t registers)
    slli t6, a1, 2 # t6 = bytes in one row
    bnez a2, transform_board_reverse

    # transpose: swap cell (r, c) with cell (c, r)
    # a0 = address of the diagonal cell (r, r)
    mv t0, a1 # t0 = cells from the diagonal to the end of the row
transform_board_diagonal:
    addi t0, t0, -1 # t0 = swaps to do in this row
    beqz t0, transform_board_done # last row has nothing to swap
    mv t1, t0 # t1 = swaps left
    addi t2, a0, 4 # t2 = cell to the right of the diagonal
    add t3, a0, t6 # t3 = cell below the diagonal
transform_board_swap:
    lw t4, 0(t2)
    lw t5, 0(t3)
    sw t5, 0(t2)
    sw t4, 0(t3)
    addi t2, t2, 4 # move right
    add t3, t3, t6 # move down
    addi t1, t1, -1
    bnez t1, transform_board_swap
    add a0, a0, t6 # next diagonal cell is one row down
    addi a0, a0, 4 # and one column right
    j transform_board_diagonal

    # reverse: swap from both ends of each row until the middle
transform_board_reverse:
    mv t0, a1 # t0 = rows left
transform_board_row:
    mv t2, a0 # t2 = left end
    add t3, a0, t6
    addi t3, t3, -4 # t3 = right end
transform_board_ends:
    bgeu t2, t3, transform_board_next_row # met in the middle
    lw t4, 0(t2)
    lw t5, 0(t3)
    sw t5, 0(t2)
    sw t4, 0(t3)
    addi t2, t2, 4
    addi t3, t3, -4
    j transform_board_ends
transform_board_next_row:
    add a0, a0, t6
    addi t0, t0, -1
    bnez t0, transform_board_row

transform_board_done:
    ret

.globl make_move
make_move: # do one whole move
# in : a0 = board address, a1 = N, a2 = direction (0 W, 1 A, 2 S, 3 D)
# out: a0 = gain, a1 = 1 if the board changed, else 0
# FOR Stack frame documentation, 1344 bytes (allocate directly instead of calling macro)
#0 ra | 4 s0 | 8 s1 | 12 s2 | 16 s3 | 20 s4 | 24 s5 | 28 s6 | 32 s7
#36 s8 | 40 s9 | 44 s10 | 48 s11 | 52-63 padding | 64-319 flags (256 bytes) | 320-1343 original board
    addi sp, sp, -1344
    sw ra, 0(sp)
    sw s0, 4(sp)
    sw s1, 8(sp)
    sw s2, 12(sp)
    sw s3, 16(sp)
    sw s4, 20(sp)
    sw s5, 24(sp)
    sw s6, 28(sp)
    sw s7, 32(sp)
    sw s8, 36(sp)
    sw s9, 40(sp)
    sw s10, 44(sp)
    sw s11, 48(sp)
    
    mv s0, a0 # s0 = board address
    mv s1, a1 # s1 = N
    mv s2, a2 # s2 = direction
    li s3, 0 # s3 = total gain
    li s4, 0 # s4 = changed
    li s5, 0 # s5 = row
    addi s11, sp, 64 # s11 = base address of flags

    # save the original board, it is compared with final board at the end
    mul t0, s1, s1 # t0 = cells left to copy
    mv t1, s0 # t1 = current cell of the board
    addi t2, sp, 320 # t2 = current cell of the original board copy
make_move_save_original:
    lw t3, 0(t1)
    sw t3, 0(t2)
    addi t1, t1, 4
    addi t2, t2, 4
    addi t0, t0, -1
    bnez t0, make_move_save_original

    # transform the board so the move becomes a left slide
    # W: transpose | A: nothing | S: transpose then reverse | D: reverse
    li t0, 1
    beq s2, t0, make_move_init_scan # A needs no changes
    li t0, 3
    beq s2, t0, make_move_reverse # D skip transpone, go to reverse
    mv a0, s0
    mv a1, s1
    li a2, 0
    jal ra, transform_board 
    beqz s2, make_move_init_scan # W transposed already

make_move_reverse:
    mv a0, s0
    mv a1, s1
    li a2, 1
    jal ra, transform_board
    
#the next parts traverse the board and look for the two portals if existing
make_move_init_scan:
    li s6, -1 #s6 = portal 0 row (-1: not found yet)
    li s8, -1 #s8 = portal 1 row (-1: not found yet)
    li t0, 0 #t0 = scan row counter
    li a2, -2 #a2 = define portal
    
make_move_scan_row:
    li t1, 0 #t1 = scan col counter
    
make_move_scan_col:
    mul t2, t0, s1 # t2 = r * N
    add t2, t2, t1 # ___ + c
    add t3, s11, t2 # t3 = flag at (r,c)
    slli t2, t2, 2 # 4 * ____ 
    add t2, s0, t2  # get exact memory address by adding offset
    lw t4, 0(t2) # t4 =  value at (r,c)
    
    sb zero, 0(t3) # reset flag to 00
    
    bne t4, a2, make_move_scan_next # skip if not portal
    bgez s6, make_move_scan_second # if portal 0 found, move to next
    mv s6, t0 # s6 = portal 0 row
    mv s7, t1 # s7 = portal 0 col
    j make_move_scan_next
    
make_move_scan_second:
    mv s8, t0 # s8 = portal 1 row
    mv s9, t1 # s9 = portal 1 col
    
make_move_scan_next:
    addi t1, t1, 1 # move next col
    blt t1, s1, make_move_scan_col
    addi t0, t0, 1 # move next row
    blt t0, s1, make_move_scan_row
    
make_move_row: # slide every row left
    li a2, 0 #mode 0 = pass 1 (move to next row)
    
make_move_slide_row:
    mul t0, s5, s1 # t0 = row * N
    slli t1, t0, 2 # times 4 bytes
    add a3, s11, t0 # a3 = read byte ptr @ flag (row, 0)
    mv a4, a3 # a4 = write byte ptr @ flag (row, 0)
    add t0, s0, t1 #t0 = read word ptr @ board (row,0)
    mv t1, t0 # t1 = write word ptr @ board (row, 0)
    mv t2, s1 # t2 = remaining celss
    li t4, 0 # t4 = last merge ellible tile, 0 if none
    li a5, -1 # wall
    li a6, -2 # portal
    
make_move_slide_loop:
    lw t3, 0(t0) #t3 = cell value
    beqz t3, make_move_slide_next # skip empty cell
    beq t3, a5, make_move_slide_wall # wall splits segment
    beq t3, a6, make_move_slide_wall # portal splits segment
    
    lbu t6, 0(a3) #t6 = source flag 
    andi a7, t6, 1 # 0 = merged
    bnez a7, make_move_slide_no_merge # if merged, cant merge again
    beq t3, t4, make_move_slide_merge # match last eligible merge tile
    
make_move_slide_no_merge:
    beq t0, t1, make_move_slide_placed #skip writes
    sw t3, 0(t1) # move tile value
    sw zero, 0(t0) # clear old board cell
    sb t6, 0(a4) # carry flag with tile
    sb zero, 0(a3) # clear old flag
    li s4, 1 # mark board as changed
    
make_move_slide_placed:
    mv t4, t3 # remember tile for merging
    andi a7, t6, 1 # check if already merged
    beqz a7, make_move_slide_advance_write # iff not, keep t4
    li t4, 0 # else, block future merge
    
make_move_slide_advance_write:
    addi t1, t1, 4 # advance write word ptr
    addi a4, a4, 1 # advance write flag ptr
    
make_move_slide_next:
    addi t0, t0, 4 # advance read word ptr
    addi a3, a3, 1 # advance read flag ptr
    addi t2, t2, -1 # remaining cell
    bnez t2, make_move_slide_loop 
    
    #after sliding each row, continue with the portal logic
    bnez a2, make_move_pair_lookup
    bltz s8, make_move_next_row #move_next_row to avoid pass in one go
    li s10, 0
    j make_move_portal_col #col to continue instead of start
    
    
make_move_slide_merge:
    add t3, t3, t3 # double value after merge
    sw t3, -4(t1) # overwrite prev tile
    sw zero, 0(t0) # clr source cell
    lbu a7, -1(a4) # load dest flag byte
    or a7, a7, t6 # preserve flag bit
    ori a7, a7, 1 # set bit 0
    sb a7, -1(a4) # store updated flag
    sb zero, 0(a3) # clr source flag
    add s3, s3, t3 # add pts to s3
    li s4, 1 # makr board as changed
    li t4, 0 # merged tile cant merge again
    j make_move_slide_next
    
make_move_slide_wall:
    addi t1, t0, 4 # restart write word ptr after wall
    addi a4, a3, 1  #restart write flag ptr after wall
    li t4, 0 # prevents merging
    j make_move_slide_next
    
make_move_portal_col: #similar to make_move_scan_col
    mul t5, s5, s1 
    add t5, t5, s10 
    slli t5, t5, 2
    add t5, s0, t5
    lw t6, 0(t5)
    li a6, -2
    bne t6, a6, make_move_portal_next_col 

#the suceeding parts handle the teleportation      
make_move_pair_lookup:
    bne s5, s6, make_move_pair_is_p0 #if row != p0_r, paired exit portal is p0
    bne s10, s7, make_move_pair_is_p0#if col != p0_c, paired exit portal is p0
    mv t3, s8 # enter p0 -> exit p1_r
    mv a0, s9 # enter po -> exit p1_c
    j make_move_pair_ready #paired portal coordinates located
    
make_move_pair_is_p0:
    mv t3, s6 # enter p1 -> exit p0_r
    mv a0, s7 # enter p1 -> exit p0_c
    
make_move_pair_ready:
    mul a5, t3, s1 # a5 = output row * N
    slli a4, a5, 2 #  4*(output row * N)
    add a4, s0, a4 # a4 = board loc(out_row, 0)
    add a5, s11, a5 # a5 = flag(out_row, 0)
    
    #check the tile next to the portal
    addi t0, s10, 1 # t- = src_col = portal col + 1
    bge t0, s1, make_move_portal_next_col # if >= N, no cell behind portal
    mul a3, s5, s1 # a3 = r * N
    add a3, a3, t0 # a3 = r * N + src_col
    slli a2, a3, 2 # a2 = 4*(r * N + src_col)
    add a2, s0, a2 # a2 = board loc(r, src_col)
    add a3, s11, a3 # a3 = flag(r, src_col)
    
    lw t1, 0(a2) # t1 = source cell value
    blez t1, make_move_portal_next_col #skip if empty, wall, or portal
    lbu t2, 0(a3) # t2 = source cell flag
    andi a6, t2, 2 # isolate bit 1 (1 teleported, 0 not)
    bnez a6, make_move_portal_next_col # skip if already teleported
    
    #find exit cell (where the new number should emerge next to the portal)
    addi t4, a0, -1 #t4 = exit col = out_col - 1
    li a7, -2 #a7 = portal value

make_move_skip_portals:
    bltz t4, make_move_portal_next_col # if exit col <0 (out of bounds), teleportation blocked
    slli t5, t4, 2 # t5 = 4 * exit col
    add t5, a4, t5 # t5 = board address (output_row, exit_column)
    lw t6, 0(t5) # t6 = value at exit cell
    bne t6, a7, make_move_exit_found #stop skipping upon finding non-portal cell
    addi t4, t4, -1 # move one cell left this portal
    j make_move_skip_portals #keep checking left
    
make_move_exit_found:
    bne t3, s5, make_move_check_exit_val # if exit in a diff row
    beq t4, t0, make_move_portal_next_col # if exit = source cell aka num did not move

make_move_check_exit_val:
    li a6, -1 # a6 = wall
    beq t6, a6, make_move_portal_next_col # wall at exit blocks teleport
    beqz t6, make_move_empty_exit # else continue transfer
    
    # occupied exit: merge if values match AND neither already merged in the same move
    bne t6, t1, make_move_portal_next_col # different tile blocks telepor
    andi a6, t2, 1 # check if alr merged
    bnez a6, make_move_portal_next_col 
    add a1, a5, t4 # a1 = flag (output_row, exit_colum)
    lbu a6, 0(a1) #a6 = flag at exit cell
    andi a7, a6, 1 # if alr merged flag = 0, block transfer
    bnez a7, make_move_portal_next_col
    mv t5, t4 # t5 = exit_column for merge
    j make_move_do_merge # merge at exit
    
make_move_empty_exit:
    mv t5, t4  # empty exit column
    
make_move_slide_empty:
    addi t4, t5, -1 # t4 = next col to the left
    bltz t4, make_move_do_place # reached left board edge
    
    bne t3, s5, make_move_check_next_val # if different row
    beq t4, t0, make_move_portal_next_col # if self return
    
make_move_check_next_val:
    slli a6, t4, 2
    add a6, a4, a6 # a6 = board address (output_row, next_column)
    lw t6, 0(a6) # t6 = value at next colum
    bnez t6, make_move_hit_obstacle 
    mv t5, t4 # next_column is empty
    j make_move_slide_empty #keep sliding left
    
make_move_hit_obstacle:
    blez t6, make_move_do_place #hit wall or portal
    bne t6, t1, make_move_do_place #hit non matching value
    andi a6, t2, 1 # check if source alr merged
    bnez a6, make_move_do_place # if merged alr, stop at last empty cell
    add a1, a5, t4 #a1 = flag(output_row, next_column)
    lbu a6, 0(a1) # a6 = flag at blocking tile
    andi a7, a6, 1 # check if exit alr merged
    bnez a7, make_move_do_place # alr merged => blocked movemnt
    mv t5, t4 # t5 = next column
    j make_move_do_merge # else merge into exit
    
make_move_do_place:
    slli a6, t5, 2 
    add a6, a4, a6 #a6 = board address(of output
    sw t1, 0(a6) # write teleported num at dest
    add a7, a5, t5 # a7 = flag at destination
    ori a6, t2, 2 # update flag to 1
    sb a6, 0(a7) # store updated flag
    j make_move_finish_transfer
    
make_move_do_merge:
    add t6, t1, t1 #t6 = merged value (double)
    slli a6, t5, 2 
    add a6, a4, a6 # a6 = board addr of dest
    sw t6, 0(a6) # write merged val at dest
    add a7, a5, t5 # a7 = flag at dest
    lbu a6, 0(a7) # load dest current flag
    or a6, a6, t2 # combine source and dest flag
    ori a6, a6, 3 # update to 11 (merged and teleported)
    sb a6, 0(a7) # store updated flag
    add s3, s3, t6 # add merged value to total move pts
    
make_move_finish_transfer:
    sw zero, 0(a2)  # clear source cell to 0
    sb zero, 0(a3) # clear source flag to 0
    li s4, 1 # mark board as changed
    li a2, 1 
    j make_move_slide_row
    
make_move_portal_next_col:
    addi s10, s10, 1 # col +=1
    blt s10, s1, make_move_portal_col # whicle c < N
    #separate portal scan of each row

make_move_next_row:
    addi s5, s5, 1 # r =+1
    blt s5, s1, make_move_row # while r< N
    
make_move_post_transform:
    #restore board oritentaion
    li t0, 1 #A
    beq s2, t0, make_move_done
    beqz s2, make_move_transpose_back
    mv a0, s0 #W
    mv a1, s1
    li a2, 1
    jal ra, transform_board #S
    li t0, 3
    beq s2, t0, make_move_done #D
    

make_move_transpose_back:
    mv a0, s0
    mv a1, s1
    li a2, 0
    jal ra, transform_board

make_move_done:
    beqz s4, make_move_return # no tile moved, so the board is the same
    # tiles moved, but portals can bring them back to where they started
    li s4, 0 # changed = 0 until a different cell is found
    mul t0, s1, s1 # t0 = cells left to compare
    mv t1, s0 # t1 = current cell of the final board
    addi t2, sp, 320 # t2 = current cell of the original board copy
make_move_compare:
    lw t3, 0(t1)
    lw t4, 0(t2)
    bne t3, t4, make_move_differs
    addi t1, t1, 4
    addi t2, t2, 4
    addi t0, t0, -1
    bnez t0, make_move_compare
    j make_move_return # every cell is the same, changed stays 0
make_move_differs:
    li s4, 1 # changed = 1

make_move_return:
    mv a0, s3
    mv a1, s4
    
    lw ra, 0(sp)
    lw s0, 4(sp)
    lw s1, 8(sp)
    lw s2, 12(sp)
    lw s3, 16(sp)
    lw s4, 20(sp)
    lw s5, 24(sp)
    lw s6, 28(sp)
    lw s7, 32(sp)
    lw s8, 36(sp)
    lw s9, 40(sp)
    lw s10, 44(sp)
    lw s11, 48(sp)
    
    addi sp, sp, 1344
    ret
    
# the succeeding part handles the bonus 3
.globl solve_dfs # search depth 1-5 recursively for the best move
# in : a0 = board address, a1 = N, a2 = depth (1 to 5), a3 = seed, a4 = mode (0 or 1)
# out: a0 = best_direction (0 W, 1 A, 2 S, 3 D, or -1 if none), a1 = best_gain (max additional score)
# FOR Stack frame documentation, 64 + align16(4 N^2) bytes (changes per recursive call instead of a fixed upper bound)
#0 s0 | 4 s1 | 8 s2 | 12 s3 | 16 s4 | 20 s5 | 24 s6 | 28 s7 | 32 s8 | 36 s9
#40 ra | 44 allocate_size | 48-63 padding | 64+ local board copy (align16(4 N^2) 

solve_dfs:
    blez a2, solve_dfs_base
    
    mul t0, a1, a1
    slli t0, t0, 2
    addi t0, t0, 15
    andi t0, t0, -16
    addi t0, t0, 64
    sub sp, sp, t0
    
    sw s0, 0(sp) 
    sw s1, 4(sp) 
    sw s2, 8(sp)
    sw s3, 12(sp) 
    sw s4, 16(sp) 
    sw s5, 20(sp) 
    sw s6, 24(sp) 
    sw s7, 28(sp)
    sw s8, 32(sp) 
    sw s9, 36(sp) 
    sw ra, 40(sp) 
    sw t0, 44(sp) 

    mv s0, a0 # s0 = board address
    mv s1, a1 # s1 = N 
    mv s2, a2 # s2 = remaining depth
    mv s3, a3 # s3 = seed
    mv s4, a4 # s4 = spawn mode (0 or 1)  
    li s5, 0 # s5 = current direction
    li s6, -1 # s6 = best direction
    li s7, 0 # s7 = best gain
    mul s8, s1, s1 # s8 = N N
    
solve_dfs_direction_loop: #check all WASD
    li t0, 4 
    bge s5, t0, solve_dfs_done
    
    mv t0, s0 # t0 = live board 
    addi t1, sp, 64 # t1 = local board copy at 64 sp
    mv t2, s8 # t2 = N N
    
solve_dfs_copy_loop:
    lw t3, 0(t0) # t3 = load live cell
    sw t3, 0(t1) # store to local
    addi t0, t0, 4
    addi t1, t1, 4
    addi t2, t2, -1
    bnez t2, solve_dfs_copy_loop # repeat for all cellls
    
    addi a0, sp, 64 # a0 = board addr
    mv a1, s1 # a1 = N
    mv a2, s5 # a2 = current direction
    jal ra, make_move # simulate move on local copy
    
    beqz a1, solve_dfs_next_direction # skip if board did not change
    
    mv s9, a0 # s9 = merge gain 
    mv t6, s3 # t6 = next see
    beqz s4, solve_dfs_recursive # skip simulation if spawn mode 0
    
    addi t0, sp, 64 # t0 = local board
    mv t1, s8 # t1 = remaining cells
    
    li t2, 0 # t2 = count of empty cell
    
solve_dfs_count_empty: # count empty cell 
    lw t3, 0(t0)
    bnez t3, solve_dfs_count_next
    addi t2, t2, 1
    
solve_dfs_count_next:
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, solve_dfs_count_empty
    
    beqz t2, solve_dfs_recursive
    
    li t3, 1103515245
    li t4, 12345
    
    #Generate S_1 for slot
    mul t6, t6, t3 # 1103515245 * Sk
    add t6, t6, t4 # _ + 12345
    slli t6, t6, 1 # __ mod 2^31 
    srli t6, t6, 1 # S_1 = t5
	
    remu t5, t6, t2 #t6 = chosen cell index
	
    #Generate S_2 for number
    mul t6, t6, t3 #1103515245 * S_1
    add t6, t6, t4 # _ + 12345
    slli t6, t6, 1 # __ mod 2^31 
    srli t6, t6, 1 #S_2 = t5

    li t3, 10
    remu t4, t6, t3 # t5 = chosen number 
    li t3, 2 # default tile = 2
    bnez t4, solve_dfs_place_tile # if (S_2 mod 10 != 0), keep 2
    li t3, 4 # else set tile = 4

solve_dfs_place_tile: 
    addi t0, sp, 64 #t0 =  local board

solve_dfs_find_empty:
    lw t1, 0(t0) # t1 = cell value
    bnez t1, solve_dfs_find_next # skip non empty
    beqz t5, solve_dfs_write_tile # write at non empty
    addi t5, t5, -1 # decr emtpy cell counter
    
solve_dfs_find_next:
    addi t0, t0, 4
    j solve_dfs_find_empty
    
solve_dfs_write_tile:
    sw t3, 0(t0) # write 2 or 4 based on simulated
    
solve_dfs_recursive: #perform recursion if depth > 1
    li t0, 1
    ble s2, t0, solve_dfs_compare # skip <= 1
    
    addi a0, sp, 64 
    mv a1, s1 
    addi a2, s2, -1
    mv a3, t6
    mv a4, s4
    jal ra, solve_dfs
    
    add s9, s9, a1 # total gain = current gain + best future gain

solve_dfs_compare: # compare gain from diff direction
    bltz s6, solve_dfs_update_best
    ble s9, s7, solve_dfs_next_direction
    
solve_dfs_update_best: # record best dir
    mv s6, s5 # best direction
    mv s7, s9 # best gain
    
solve_dfs_next_direction: # move to next direction
    addi s5, s5, 1
    j solve_dfs_direction_loop
    
solve_dfs_done:
    mv a0, s6 # a0 = best direction 
    mv a1, s7 # a1 = best gain 
    
    #restore sp
    lw s0, 0(sp) 
    lw s1, 4(sp) 
    lw s2, 8(sp)
    lw s3, 12(sp) 
    lw s4, 16(sp) 
    lw s5, 20(sp) 
    lw s6, 24(sp) 
    lw s7, 28(sp)
    lw s8, 32(sp) 
    lw s9, 36(sp) 
    lw ra, 40(sp) 
    lw t0, 44(sp) 
    add sp, sp, t0
    ret
    
solve_dfs_base:
    li a0, -1 # a0 = -1 
    li a1, 0 # a1 = 0
    ret

# .include "history.s"
# Each saved state is one record on the stack:
# 0 next record | 4 record size | 8 format (0 packed or 1 = raw) | 12 score | 16 seed | 20 board

.text

.globl push_snapshot
push_snapshot: # save the board, score and seed in a new record
# in : a0 = address of the list head (undo_head or redo_head)
# out: nothing, but sp stays lower if a new record was made
# FOR Stack frame documentation, 16 bytes (given back before the record is made)
# 12 ra | 8 s0 | 4 s1 | 0 list head
# a new record is align16(20 + 4 * N * N) bytes when raw or align16(20 + 4 * ceil(N * N / 8)) bytes when packed
    addi sp, sp, -16
    sw ra, 12(sp)
    sw s0, 8(sp)
    sw s1, 4(sp)
    sw a0, 0(sp) # keep the list head
    
    la t0, board_n 
    lw t0, 0(t0)
    mul s1, t0, t0 # s1 = remaining cells
    la s0, board # s0 = current cell

push_snapshot_check_loop:
    lw a0, 0(s0) # a0 = current cell value
    jal ra, pack_board_encode_tile # check if cell fits in 4 bits
    bltz a0, push_snapshot_check_failed # if not then use raw
    
    #else move next cell
    addi s0, s0, 4
    addi s1, s1, -1
    bnez s1, push_snapshot_check_loop
    li a4, 0 # a4: 0=> use packed, 1=>use raw
    j push_snapshot_check_done

push_snapshot_check_failed:
    li a4, 1 # 1 = raw

push_snapshot_check_done:
    lw ra, 12(sp)
    lw s0, 8(sp)
    lw s1, 4(sp)
    lw a5, 0(sp) # a5 = head pointer
    addi sp, sp, 16
    
    la t0, board_n 
    lw a2, 0(t0)
    mul t5, a2, a2 # t5 = number of cells
    bnez a4, push_snapshot_use_raw
    
    # if all cells can be packed => buffer = 4 * ceil(N * N / 8)
    li t2, 8
    divu t1, t5, t2
    remu t2, t5, t2
    beqz t2, push_snapshot_bytes # if exact mult of 8, no extra word needed
    addi t1, t1, 1 # else add 1 word
    
push_snapshot_bytes:
    slli t1, t1, 2
    j push_snapshot_compute_size

push_snapshot_use_raw:
    slli t1, t5, 2 # 4 bytes per cell

push_snapshot_compute_size:
    addi t1, t1, 35 # 20 for the header, 15 for rounding up
    andi t1, t1, -16 # t1 = record size, a multiple of 16
    
    la t2, hist_free

push_snapshot_find:
    lw t3, 0(t2) # t3 = record
    beqz t3, push_snapshot_new # nothing to reuse, make a new one
    lw t4, 4(t3) # t4 = size of this record
    bgeu t4, t1, push_snapshot_reuse # big enough
    mv t2, t3 # next record's link is at offset 0
    j push_snapshot_find

push_snapshot_reuse:
    lw t4, 0(t3)
    sw t4, 0(t2) # take it out of the free list
    j push_snapshot_fill

push_snapshot_new:
    sub sp, sp, t1 # make room on the stack, not given back
    mv t3, sp
    sw t1, 4(t3) # save the record size

push_snapshot_fill:
    lw t4, 0(a5)
    sw t4, 0(t3) # next = old head
    sw t3, 0(a5) # head = this record
    sw a4, 8(t3)# format = 0 (packed) or 1 (raw)
    la t4, score
    lw t4, 0(t4)
    sw t4, 12(t3) # save the score
    la t4, seed
    lw t4, 0(t4)
    sw t4, 16(t3) # save the seed
    
    bnez a4, push_snapshot_copy_raw # if format = 1
    
    #else
    addi sp, sp, -16 # keep ra below the record while calling pack_board
    sw ra, 12(sp)
    la a0, board
    addi a1, t3, 20
    la t4, board_n
    lw a2, 0(t4)
    jal ra, pack_board
    lw ra, 12(sp)
    addi sp, sp, 16
    ret

push_snapshot_copy_raw:
     la t5, board # t5 = live board
     addi t6, t3, 20 # t6 = saved board
     la t4, board_n
     lw t0, 0(t4)
     mul t0, t0, t0

push_snapshot_copy: # copy one cell at a time
    lw t4, 0(t5)
    sw t4, 0(t6)
    addi t5, t5, 4
    addi t6, t6, 4
    addi t0, t0, -1
    bnez t0, push_snapshot_copy
    ret

.globl restore_linked_snapshot
restore_linked_snapshot: # copy the newest record back into the game, then recycle it
# in : a0 = address of the list head, the list must not be empty
# out: nothing
# FOR Stack frame documentation, 16 bytes (only when the record is packed)
# 12 ra | 8 list head | 0-4 padding
    lw t3, 0(a0) # t3 = newest record
    
    lw t4, 12(t3) # t4 = format (0/1)
    la t5, score
    sw t4, 0(t5) # score goes back
    lw t4, 16(t3)
    la t5, seed
    sw t4, 0(t5) # seed goes back
    
    lw t4, 8(t3) 
    bnez t4, restore_linked_snapshot_raw # if raw
    
    # if packed
    addi sp, sp, -16
    sw ra, 12(sp)
    sw a0, 8(sp) # keep the list head
    la a0, board
    addi a1, t3, 20
    la t5, board_n
    lw a2, 0(t5)
    jal ra, unpack_board
    lw a0, 8(sp)
    lw ra, 12(sp)
    addi sp, sp, 16
    j discard_snapshot
    
restore_linked_snapshot_raw:
    la t0, board_n
    lw t0, 0(t0)
    mul t0, t0, t0 # t0 = number of cells
    la t5, board # t5 = live board
    addi t6, t3, 20 # t6 = saved board    

restore_linked_snapshot_copy: # copy one cell at a time
    lw t4, 0(t6)
    sw t4, 0(t5)
    addi t5, t5, 4
    addi t6, t6, 4
    addi t0, t0, -1
    bnez t0, restore_linked_snapshot_copy
    j discard_snapshot # recycle the record, it returns to our caller

.globl discard_snapshot
discard_snapshot: # move the newest record to the free list
# in : a0 = address of the list head
# out: nothing
# FOR Stack frame documentation: no frame (calls nothing, uses only a and t registers)
    lw t3, 0(a0) # t3 = newest record
    beqz t3, discard_snapshot_done # list is empty
    lw t4, 0(t3)
    sw t4, 0(a0) # head = next record
    la t5, hist_free
    lw t4, 0(t5)
    sw t4, 0(t3) # link it to the old free records
    sw t3, 0(t5) # hist_free = this record
discard_snapshot_done:
    ret

.globl clear_history
clear_history: # move every record in a list to the free list
# in : a0 = address of the list head
# out: nothing
# FOR Stack frame documentation: no frame (calls nothing, uses only a and t registers)
    la t5, hist_free
clear_history_loop:
    lw t3, 0(a0) # t3 = newest record
    beqz t3, clear_history_done # list is empty
    lw t4, 0(t3)
    sw t4, 0(a0) # head = next record
    lw t4, 0(t5)
    sw t4, 0(t3) # link it to the old free records
    sw t3, 0(t5) # hist_free = this record
    j clear_history_loop
clear_history_done:
    ret
    
## the succeeding parts are the extra functions for bonus 1
.globl pack_board
# FOR Stack frame documentation, 32 bytes
# 28 ra | 24 s0 | 20 s1 | 16 s2 | 12 s3 | 0-8 padding
pack_board:
    addi sp, sp, -32
    sw ra, 28(sp)
    sw s0, 24(sp)
    sw s1, 20(sp)
    sw s2, 16(sp)
    sw s3, 12(sp)
    
    mv s0, a0 # s0 = board addr
    mv s1, a1 # s1 = addr of output buffer
    mul s2, a2, a2 # s2 = N N
    li s3, 0 # s3 = index
    
pack_board_loop:
    lw a0, 0(s0) # a0 = board cell
    jal ra, pack_board_encode_tile # a0 = 4bit code or -1
    bltz a0, pack_board_failed # stop if tile > 4 bits
    
    li t4, 8
    remu t4, s3,t4
    slli t4, t4, 2 # t4 = nibble index = 4 * (i % 8)
    sll a0, a0, t4
    
    srli t6, s3, 3 # word index = i 3
    slli t6, t6, 2 
    add t6, s1, t6 # t6 = output buffer addres (word index)
    
    bnez t4, pack_board_merge_nibble
    sw a0, 0(t6) # firts nibble overwrites to clean the word
    j pack_board_next_cell

pack_board_merge_nibble:
    lw t0, 0(t6) # load word
    or t0, t0, a0 # combine current nibble into word (does not overwrite other nibbles)
    sw t0, 0(t6) # store updated word


pack_board_next_cell:
    addi s0, s0, 4 # move board pointer
    addi s3, s3, 1 # inc index
    blt s3, s2, pack_board_loop # reapeat for i < NN
    
    li a0, 1 # a0 = ret 1 (packed succseful)
    j pack_board_done
    
pack_board_failed:
    li a0, 0 # a0 = ret 0 (packed failed)

pack_board_done:
    lw ra, 28(sp)
    lw s0, 24(sp)
    lw s1, 20(sp)
    lw s2, 16(sp)
    lw s3, 12(sp)
    addi sp, sp, 32
    ret
    
pack_board_encode_tile:
    beqz a0, pack_board_encode_empty
    li t0, -1
    beq a0, t0, pack_board_encode_wall
    li t0, -2
    beq a0, t0, pack_board_encode_portal
    bltz a0, pack_board_encode_invalid

    # for numbered tile
    li t1, 0 # t1 = exponent = 0
    mv t2, a0 # t2 = current tile value during division
    
pack_board_encode_numbered_loop:
    andi t3, t2, 1
    bnez t3, pack_board_encode_check_exact
    srli t2, t2, 1 # t2 div by 2
    addi t1, t1, 1 # k+=1
    j pack_board_encode_numbered_loop

pack_board_encode_check_exact:
    li t3, 1
    bne t2, t3, pack_board_encode_invalid #reject non power of 2
    blt t1, t3, pack_board_encode_invalid # reject 2^0 = 1
    li t3, 13
    bgt t1, t3, pack_board_encode_invalid # reject > 2^13 (14/15 is for wall/portal)
    mv a0, t1 # a0 = exponent
    ret

pack_board_encode_empty:
    li a0, 0
    ret
    
pack_board_encode_wall:
    li a0, 14
    ret
    
pack_board_encode_portal:
    li a0, 15
    ret
    
pack_board_encode_invalid:
    li a0, -1
    ret
    
.globl unpack_board
# FOR Stack frame documentation, 32 bytes
# 28 ra | 24 s0 | 20 s1 | 16 s2 | 12 s3 | 0-8 padding
unpack_board:
    addi sp, sp, -32
    sw ra, 28(sp)
    sw s0, 24(sp)
    sw s1, 20(sp)
    sw s2, 16(sp)
    sw s3, 12(sp)
    
    mv s0, a0 # s0 = board addr
    mv s1, a1 # s1 = addr of input buffer
    mul s2, a2, a2 # s2 = N N
    li s3, 0 # s3 = index
    
unpack_board_loop:
    srli t6, s3, 3 # word index = i 3
    slli t6, t6, 2
    add t6, s1, t6 # t6 = input buffer (word index)
    lw t0, 0(t6) # load packed word
    
    li t4, 8
    remu t4, s3,t4
    slli t4, t4, 2 # t4 = nibble index = 4 * (i % 8)
    srl t0, t0, t4 # shift target nibble to bits 3,2,1,0
    andi a0, t0, 0xF # mask 4 bit code
    jal ra, unpack_board_decode_tile # a- = decoded board value
    
    sw a0, 0(s0)
    addi s0, s0, 4
    addi s3, s3, 1
    blt s3, s2, unpack_board_loop
    
    lw ra, 28(sp)
    lw s0, 24(sp)
    lw s1, 20(sp)
    lw s2, 16(sp)
    lw s3, 12(sp)
    addi sp, sp, 32
    ret

unpack_board_decode_tile:
    beqz a0, unpack_board_decode_empty
    li t0, 14
    beq a0, t0, unpack_board_decode_wall
    li t0, 15
    beq a0, t0, unpack_board_decode_portal
    li t1, 1
    sll a0, t1, a0 # 0-13 = 2^k 
    ret
    
unpack_board_decode_empty:
    li a0, 0
    ret
     
unpack_board_decode_wall:
    li a0, -1
    ret
    
unpack_board_decode_portal:
    li a0, -2
    ret

# .include "graphics.s"

.data
# define color using 0x00RRGGBB format
    color_text: .word 0x00000000#text 
    color_background: .word 0x00FAF8EF #board background
    color_empty: .word 0x00CDC1B4 # empty cell (.)
    color_wall: .word 0x00C98272# wall (#)
    color_portal: .word 0x00C299F0#portal (@)
    color_hint: .word 0x0000FFFF #FIXED cyan, edge of the board
    color_arrow: .word 0x00FFFFFF #FIXED white, controls
    color_tiles: #(2^n tiles)
        .word 0x00EEE4DA # 2
        .word 0x00EDE0C8 # 4
        .word 0x00F2B179 # 8
        .word 0x00F59563 # 16
        .word 0x00F67C5F # 32
        .word 0x00F65E3B # 64
        .word 0x00EDCF72 # 128
        .word 0x00EDCC61 # 256
        .word 0x00EDC850 # 512
        .word 0x00EDC53F # 1024
        .word 0x00EDC22E # 2048
        .word 0x00EDBF1D# 2048 + 

# draw numbers/symbols using 0 (not filled) and 1 (filled)in a 3x5 grid (grid size can be anything <= 32)
glyph_digits:
    .word 0x69999996 # 0: 0110 1001 1001 1001 1001 1001 1001 0110
    .word 0x26222227 # 1: 0010 0110 0010 0010 0010 0010 0010 0111
    .word 0x6912488F # 2: 0110 1001 0001 0010 0100 1000 1000 1111
    .word 0x69161196 # 3: 0110 1001 0001 0110 0001 0001 1001 0110
    .word 0x26AAF222 # 4: 0010 0110 1010 1010 1111 0010 0010 0010
    .word 0xF88E1196 # 5: 1111 1000 1000 1110 0001 0001 1001 0110
    .word 0x688E9996 # 6: 0110 1000 1000 1110 1001 1001 1001 0110
    .word 0xF1122444 # 7: 1111 0001 0001 0010 0010 0100 0100 0100
    .word 0x69969996 # 8: 0110 1001 1001 0110 1001 1001 1001 0110
    .word 0x69971116 # 9: 0110 1001 1001 0111 0001 0001 0001 0110
glyph_wall: .word 0x99F99F99 # #: 1001 1001 1111 1001 1001 1111 1001 1001
glyph_portal: .word 0x69BAB986 # @: 0110 1001 1011 1010 1011 1001 1000 0110


.text 
#Enables immediate WASD controls
# in: nothing | out: ASCII code of key pressed
poll_key :
    li t0 , 0xFFFF0000 #load starting address
    lw t1 , 0( t0 ) # get value (0 or 1)
    andi t1 , t1 , 1  
    beqz t1 , poll_key #repeat loop until 0 becomes 1
    lw a0 , 4( t0 ) # ASCII from 0 xFFFF0004
    ret

.globl render_board
render_board:
# FOR Stack frame documentation, 64 bytes
# 60 ra | 56 s0 | 52 s1 | 48 s2 | 44 s3 | 40 s4 | 36 s5 | 32 s6 | 28 s7
# 24 s8 | 20 s9 | 16 s10 | 12 s11 | the rest are padding
    push_frame
    
    mv s0, a0 # s0 = board address
    mv s1, a1 # s1 = N
    mv s2, a2 # s2 = hint
    
    # clear display using bg color
    li a0, 0 
    li a1, 0
    li a2, 256
    li a3, 256
    la t0, color_background 
    lw a4, 0(t0)
    jal t6, render_board_fill_rectangle

    li t0, 240 #t0 =total grid length excluding hint
    divu s3, t0, s1 # s3 = C = floor(240 / N)
    addi s4, s3, -2 # s4 = side = C - 2
    
    li s5, 0 #row counter
    
render_board_row:
    li s6, 0 # col counter
    
render_board_col:
    #load board(r,c)
    mul t0, s5, s1 # t0 = rN
    add t0, t0, s6 # t0 = __ +c
    slli t0, t0, 2 # t0 = 4 * __
    add t0, s0, t0 # board address (r,c)
    lw s9, 0(t0) # value of (r,c)
    
    #get starting position of pixel (9 + cC, 9 + rC)
    mul t1, s6, s3 # t1 = cC
    addi s7, t1, 9 # s7 = x = 9 + cC
    mul t1, s5, s3 # t1 = rC
    addi s8, t1, 9 # s8 = y = 9 + rC
    
    jal ra, render_board_draw_tile
    
    addi s6, s6, 1 # increment col
    blt s6, s1,  render_board_col #repeat for current row
    addi s5, s5, 1 # increment row
    blt s5, s1, render_board_row # increment for all row
    bltz s2, render_board_done
    
    # call when _hint is invoked
    li t0, 3
    bgt s2, t0, render_board_done
    jal ra, render_board_draw_hint

render_board_done:
    pop_frame
    ret
    
#HELPER FUNCTION, NO SP
#fill color using fill_rectangle algorithm
# cell (r,c) => C = floor(240/N)
# start: (9 + cC, 9 + rC) 
# side: C ? 2
# in: 
   # a0: 9 + cC (top left x)
   # a1: 9 + rC (top left y)
   # a2: C - 2 (width)
   # a3: C - 2 (height)
   # a4 = 0x00RRGGBB (color)
# out: nothing
render_board_fill_rectangle:
    blez a2, render_board_fill_done
    blez a3, render_board_fill_done
    li   t0, 0x10040000 #base address of bitmap display
    slli t1, a1, 8 # t1 = y * 256 (determine row in 0-255, 256-511, etc.)
    add t1, t1, a0 # t1 = __ + x (determine exact index)
    slli t1, t1, 2 # t1 = * 4 bytes per pixel
    add t0, t0, t1 # t0 =  exact address of pixel
    mv t2, a3 # #t2 = row counter
    
render_board_fill_row: 
    mv t3, t0 # t3 = starting pixel
    mv t4, a2 # t4 = column counter
    
render_board_fill_col:
    sw a4, 0(t3) # write color into pixel
    addi t3, t3, 4 # move to next pixel
    addi t4, t4, -1 # decrement remaining coln
    bnez t4, render_board_fill_col # repeat for entire row
    
    addi t0, t0, 1024 # then move to next row (256*4)
    addi t2, t2, -1 # decrement remaining row
    bnez t2, render_board_fill_row # repeat for all rows
    
render_board_fill_done:
    jr t6

#HELPER FUNCTION, NO SP
# Draw and color tile (4 steps)
# 1 Get color
render_board_draw_tile:
    beqz s9, render_board_tile_empty # 0 (empty)
    li t0, -1
    beq s9, t0, render_board_tile_wall # -1 (wall)
    li t0, -2
    beq s9, t0, render_board_tile_portal # -2 (portal)
    
    #initialize log loop
    li t1, 0 # t1 = shift left/right to change log
    mv t2, s9 # t2 = tile value
    
render_board_log_loop: #_log handles the 2^n colors
    srli t2, t2, 1 # divice by 2 repeatedly to get n
    beqz t2, render_board_log_done
    addi t1, t1, 1 # increment n
    j render_board_log_loop
    
render_board_log_done:
    addi t1, t1, -1 # index based numbering 
    li t0, 11 # max index
    ble t1, t0, render_board_log_color # keep index <= 11
    mv t1, t0 # else, higher index will be fixed to 11
    
render_board_log_color:
    la t0, color_tiles # address of color_tiles
    slli t2, t1, 2 # t2 = address * 4
    add t0, t0, t2 # t0 = __ + 2
    
    lw a4, 0(t0) # a4 = fill color
    la t0, color_text # t0 = load dark text color
    lw s10, 0(t0) # s10 = fill color
    j render_board_paint_tile 
    
render_board_tile_empty:
    la t0, color_empty # t0 = address of empty cell color
    lw a4, 0(t0) # a4 = fill color
    j render_board_paint_tile # 

render_board_tile_wall:
    la t0, color_wall # t0 = adrres of wall color
    lw a4, 0(t0) # a4 = fill color
    la t0, color_text # t0 = address of text color
    lw s10, 0(t0) # s10 = text color
    j render_board_paint_tile

render_board_tile_portal:
    la t0, color_portal #t0 = address of portal color
    lw a4, 0(t0) # a4 = fill color
    la t0, color_text # t0 = address of text color
    lw s10, 0(t0) # s10 = text color
    j render_board_paint_tile
    
# 2 Paint tile background
render_board_paint_tile:
    mv a0, s7 # a0 = x
    mv a1, s8 # a1 = y
    mv a2, s4 # a2 = width
    mv a3, s4 # a3 = height
    jal t6, render_board_fill_rectangle
    beqz s9, render_board_tile_done
    
    #scale glyph
    li s11, 1 #default scale = 1
    li t0, 24 #threshold cell
    blt s4, t0, render_board_glyph_pick #(N>=10)
    li s11, 2 # s11 = scale = 2
    li t0, 34
    blt s4, t0, render_board_glyph_pick #N = 7,8,9
    li s11, 3 # s11 = scale = 3 (N<)
    li t0, 48
    blt s4, t0, render_board_glyph_pick # N = 5,6
    li s11, 4 # s11 = scale = 4 (N<=4)
    
# 3 Get wall, portal, digit glyph and init
render_board_glyph_pick:
    li t0, -1
    beq s9, t0, render_board_glyph_draw_wall
    li t0, -2
    beq s9, t0, render_board_glyph_draw_portal
    j render_board_glyph_draw_digit
    
render_board_glyph_draw_wall:
    la t0, glyph_wall # t0 = address of wall glyph
    lw a2, 0(t0) # a2 = wall bitmap
    j render_board_draw_symbol
    
render_board_glyph_draw_portal:
    la t0, glyph_portal # t0 = address of portal glyph
    lw a2, 0(t0) # a2 = portal bitmap
    j render_board_draw_symbol

render_board_draw_symbol:
    li t0, 4 # t0 = glyph width
    mul t0, t0, s11 # t0 = scaled width
    sub t0, s4, t0 # t0 = remaining horizontal space
    srai t0, t0, 1 # t0 = half horizontal margin
    add a0, s7, t0 # a0 = x center
    
    li t0, 8 # t0 glyph height
    mul t0, t0, s11 # t0 = scaled height
    sub t0, s4, t0 # t0 = remaining vertical space
    srai t0, t0, 1 # t0 = half vertical margine
    add s8, s8, t0 # a1 = y center

    mv a3, s11 # a3 = scale
    mv a4, s10 # a4 = foreground color
    jal t5, render_board_draw_glyph
    j render_board_tile_done
    
render_board_glyph_draw_digit:
    # get digits in reverse (similar todigit palindrome)
    mv t0, s9 # t0 = remaining tile to devide
    li t1, 10 # t1 = divisor 10
    li t2, 0 # t2 = digit count
    
render_board_extract_digit:
    remu t3, t0, t1 # t3 = t0%10
    divu t0, t0, t1 # t0 = t0 / 10
    add t4, sp, t2 # t4 = address of t2
    sb t3, 0(t4) # store digit
    addi t2, t2, 1 # increment digit count
    bnez t0, render_board_extract_digit
    
render_board_digit_scale_check:
    li t0, 1
    ble s11, t0, render_board_digit_scale_validated # min scale = 1
    
    # if scale doesnt fit, drop down 
    li t3, 5 # pitch = 5*scale
    mul t3, t3, s11 
    mul t4, t2, t3 # total width = count * pitch
    sub t4, t4, s11 # minus trailing gap
    bgt t4, s4, render_board_digit_scale_drop
    
    # check height 
    slli t4, s11, 3 # t4 = height = 8 * scale
    ble t4, s4, render_board_digit_scale_validated
    
render_board_digit_scale_drop: 
    addi s11, s11, -1 # drop scale 1 at a time (4->3->2->1)
    j render_board_digit_scale_check
    
render_board_digit_scale_validated:
    li t3, 5
    mul t3, t3, s11 # t3 = pitch (5*scale)
    mul t4, t2, t3
    sub t4, t4, s11 # t4 = exact wdtih
    sub t4, s4, t4 # t4 = leftover horizontal space
    srai t4, t4, 1 # t4 = half margin
    add s7, s7, t4 # s7 = starting x of leftmost digit
    
    li t4, 8
    mul t4, t4, s11 # t4 = exact height (5*scale)
    sub t4, s4, t4 # t4 = leftover vertical space
    srai t4, t4, 1 # t4 = half margin
    add s8, s8, t4 # s8 = starting y of digit
    
    addi t2, t2, -1
    
render_board_digit_loop:
    bltz t2, render_board_tile_done #stop when all digits are draw
    sb t2, 10(sp) #save digit index
    
    add t4, sp, t2 
    lbu t3, 0(t4) #t3 = digit (0...9)
    la t4, glyph_digits
    slli t3, t3, 2 # t3 = byte offset
    add t4, t4, t3
    lw a2, 0(t4) # a2 = 15 bit digit bitmap
    
    mv a0, s7 # curr digit x
    mv a1, s8 # curr digit y
    mv a3, s11 # scale
    mv a4, s10 # text color
    jal t5, render_board_draw_glyph
    
    lbu t2, 10(sp) # restore index
    addi t2, t2, -1 # move next digit
    li t3, 5
    mul t3, t3, s11 # advance x by pitch = 5*scale
    add s7, s7, t3
    j render_board_digit_loop
    
render_board_tile_done:
    ret
    
# 4 Draw glyphs
render_board_draw_glyph:
    mv s9, a0 #s7 = x
    mv a7, a2 #s7 = 15 bit bitmap
    mv s11, a3 # s11 = scale
    li a5, 0 # a5 = dy
    
render_board_glyph_row:
    li a6, 0 # a6 = dx col index
    
render_board_glyph_col:
    # bit index = 31 - (4dy +dx) | 31 from 32->zero indexing
    li t2, 4
    mul t2, a5, t2
    add t2, t2, a6
    li t3, 31
    sub t2, t3, t2 # t2 = 14 - (3dy +dx)
    srl t2, a7, t2
    andi t2, t2, 1 # (0 = skip, 1 = fill)
    beqz t2, render_board_glyph_next
    
    mul t2, a6, s11  # t2 = dx * scale
    add a0, s9, t2 # a0 = x + dx * scale
    mul t2, a5, s11 # t2 = dy * scale
    add a1, s8, t2 # a1 = y + dy * scale
    mv a2, s11 # a2 = scaled width
    mv a3, s11 # a3 = scaled height
    jal t6, render_board_fill_rectangle
    
render_board_glyph_next:
    addi a6, a6, 1 # increment column
    li t2, 4
    blt a6, t2, render_board_glyph_col # repeat while <4
    addi a5, a5, 1 # increment row
    li t2, 8
    blt a5, t2, render_board_glyph_row # repeat while <8
    jr t5
    
#HELPER FUNCTION, NO SP
# Called only when clicking H 
render_board_draw_hint:
    la t0, color_hint # address of edge
    lw a4, 0(t0) # cyan color
    beqz s2, render_board_hint_top # W(0) -> draw top
    li t0, 1
    beq s2, t0, render_board_hint_left # A(1) -> draw left
    li t0, 2
    beq s2, t0, render_board_hint_bottom # S(2) -> draw bottom
    j render_board_hint_right # D(3) -> draw right

render_board_hint_top:
    li a0, 0 # x = 248 (start)
    li a1, 0 # y = 0
    li a2, 256 # width = 256
    li a3, 8 # height = 8 
    jal t6, render_board_fill_rectangle
    
la t0, color_arrow
    lw a4, 0(t0)
    li a0, 127
    li a1, 1
    li a2, 2
    li a3, 1
    jal t6, render_board_fill_rectangle
    
    # 1st - 4th row | different rectangle with varying length
    li a0, 126
    li a1, 2
    li a2, 5
    li a3, 1
    jal t6, render_board_fill_rectangle
    li a0, 124
    li a1, 3
    li a2, 9
    li a3, 1
    jal t6, render_board_fill_rectangle
    li a0, 121
    li a1, 4
    li a2, 14
    li a3, 2
    jal t6, render_board_fill_rectangle
    ret
    
    
render_board_hint_left:
    li a0, 0 # x = 0 (start)
    li a1, 0 # y = 0
    li a2, 8 # width = 8
    li a3, 256 # height = 256
    jal t6, render_board_fill_rectangle
    
    # 1st to 4th column | different rectangle with varying length
    la t0, color_arrow
    lw a4, 0(t0)
    li a0, 1
    li a1, 127
    li a2, 1
    li a3, 2
    jal t6, render_board_fill_rectangle
    li a0, 2
    li a1, 126
    li a2, 1
    li a3, 5
    jal t6, render_board_fill_rectangle
    li a0, 3
    li a1, 124
    li a2, 1
    li a3, 9
    jal t6, render_board_fill_rectangle
    li a0, 4
    li a1, 121
    li a2, 2
    li a3, 14
    jal t6, render_board_fill_rectangle
    ret
    
render_board_hint_bottom:
    li a0, 0 # x = 0 (start)
    li a1, 248 # y = 248
    li a2, 256 # width = 256
    li a3, 8 # height = 8
    jal t6, render_board_fill_rectangle
    
    # 1st to 4th row | different rectangle with varying length
    la t0, color_arrow
    lw a4, 0(t0)
    li a0, 121
    li a1, 250
    li a2, 14
    li a3, 2
    jal t6, render_board_fill_rectangle
    li a0, 124
    li a1, 252
    li a2, 9
    li a3, 1
    jal t6, render_board_fill_rectangle
    li a0, 126
    li a1, 253
    li a2, 5
    li a3, 1
    jal t6, render_board_fill_rectangle
    li a0, 127
    li a1, 254
    li a2, 2
    li a3, 1
    jal t6, render_board_fill_rectangle
    ret    

render_board_hint_right:
    li a0, 248 # x = 248 (start)
    li a1, 0 # y = 0
    li a2, 8 # width = 8
    li a3, 256 # height = 256
    jal t6, render_board_fill_rectangle
    
    #1st to 4th column | different rectangle with varying length
    la t0, color_arrow
    lw a4, 0(t0)
    li a0, 250
    li a1, 121
    li a2, 2
    li a3, 14
    jal t6, render_board_fill_rectangle
    li a0, 252
    li a1, 124
    li a2, 1
    li a3, 9
    jal t6, render_board_fill_rectangle
    li a0, 253
    li a1, 126
    li a2, 1
    li a3, 5
    jal t6, render_board_fill_rectangle
    li a0, 254
    li a1, 127
    li a2, 1
    li a3, 2
    jal t6, render_board_fill_rectangle
    ret

.globl animate_move
animate_move:
    # FOR Stack frame documentation, 96 bytes
   # 92 ra | 88 s0 | 84 s1 | 80 s2 | 76 s3 | 72 s4 | 68 s5 | 64 s6
   # 60 s7 | 56 s8 | 52 s9 | 48 s10 | 44 s11 | 40 dr | 36 dc | 32 step
   # 28 r  | 24 c  | 16-23 padding

    addi sp, sp, -96
    sw ra , 92(sp)
    sw s0, 88(sp)
    sw s1, 84(sp)
    sw s2, 80(sp)
    sw s3, 76(sp)
    sw s4, 72(sp)
    sw s5, 68(sp)
    sw s6, 64(sp)
    sw s7, 60(sp)
    sw s8, 56(sp)
    sw s9, 52(sp)
    sw s10, 48(sp)
    sw s11, 44(sp)

    mv s0, a0 #s0 = old board addr
    mv s1, a1 #s1 = new board addr
    mv s2, a2 # s2 = N
    
    #convert direction WASD to delta row (dr) and delta col (dc)
    li t0, 0 # default dr = 0
    li t1, 0 # default dc = 0
    
    beqz a3, animate_move_direction_up # if dir = W(0), jump to up
    li t2, 1 
    beq a3, t2, animate_move_direction_left # if dir = A(1), jump to left
    li t2, 2
    beq a3, t2, animate_move_direction_down # if dir = S(2), jump to right
    j animate_move_direction_right # if dir = D(3), jump to right
   
animate_move_direction_up: #(-1,0)
    li t0, -1
    j animate_move_direction_done
    
animate_move_direction_left: #(0,-1)
    li t1, -1
    j animate_move_direction_done
    
animate_move_direction_down: #(1, 0)
    li t0, 1
    j animate_move_direction_done 
      
animate_move_direction_right:#(0,1)
    li t1, 1
    j animate_move_direction_done
    
animate_move_direction_done:
    sw t0, 40(sp) # save dr
    sw t1, 36(sp) # save dc
    
    li t0, 240 # t0 = total grid exc hint
    divu s3, t0, s2 # s3 = C floor(240/N)
    addi s4, s3, -2 # s3 = side = C - 2
    
    #Note: draws three intermediate frames at 1/4, 2/4, and 3/4 displacement
    li t0, 1 #start at step = 1 (1/4 displacement)
    
animate_move_step_loop:
    sw t0, 32(sp)# save current step
    #clear the display so the previous frame and hint do not stay
    li a0, 0
    li a1, 0
    li a2, 256
    li a3, 256
    la t0, color_background
    lw a4, 0(t0)
    jal t6, render_board_fill_rectangle
    
    #pass A: draw empty cell, wall, portal
    li s5, 0 #s5 = row counter

animate_move_background_row:
    li s6, 0
    
animate_move_background_column:
    mul t1, s5, s2 # t1 = r*N
    add t1, t1, s6 # t1 = __+c
    slli t1, t1, 2 # t1 = 4 * __
    add t1, s0, t1# t1 = addr of old board (r,c)
    lw s9, 0(t1) # s9 = vaalue of old board(r,c)
    
    blez s9, animate_move_background_draw # draw empty cell, wall, portal
    li s9, 0 
    
animate_move_background_draw:
    mul t1, s6, s3 # t1 = cC
    addi s7, t1, 9 # s7 = pixel x = 9 + cC
    mul t1, s5, s3 # t1 = rC
    addi s8, t1, 9 # s8 = pixel y = 9 +rC
    jal ra, render_board_draw_tile
   
    addi s6, s6, 1 # inc column counter
    blt s6, s2, animate_move_background_column # repeat for current row
    addi s5, s5, 1 # inc row counter
    blt s5, s2, animate_move_background_row # repeat for all row
    
    # pass B: heuristically animate each old positive tile along its forward ray
    li s5, 0 # reset row counter
    
animate_move_foreground_row:
    li s6, 0 # reset col counter
    
animate_move_foreground_column:
    mul t1, s5, s2
    add t1, t1, s6
    slli t1, t1, 2
    add t1, s0, t1
    lw s9, 0(t1)
    blez s9, animate_move_foreground_next
   
    sw s5, 28(sp) # save r
    sw s6, 24(sp) # save c
    
    # scan this old tile forward ray for the farthest matching new value (same or doubled)
    lw t0, 40(sp) # t1 = dr
    lw t1, 36(sp) # t2= dc
    add t2, s5, t0 # t2 = scan row rr = r + dr
    add t3, s6, t1 # t3 = scan col cc = c +dc
    li t4, 0 # t4 = bestdistance
    li t5, 1 # t5 = curr distance
    slli t6, s9, 1 # t6 = 2*s9 (doubled target value)
    
animate_move_ray_loop:
    bltz t2, animate_move_ray_done # stop if scan ro rr < 0 or board edge
    bge t2, s2, animate_move_ray_done # stop if scan row rr >= N or board edge
    bltz t3, animate_move_ray_done # stop if scan col <  0 or board edge
    bge t3, s2, animate_move_ray_done # stop if scan col >= N or board edge
    
    mul a5, t2, s2 # a5 = rr * N
    add a5, a5, t3 # a5 = __ + cc
    slli a5, a5, 2 # a5 = 4 * __
    
    add a6, s0, a5 # a6 = addr of old board (rr,cc)
    lw a7, 0(a6) # a5 = old board ()
    bltz a7, animate_move_ray_done # stop scanning at old wall, portal
    
    add a6, s1, a5 # a6 = addr of new board (rr,cc)
    lw a7, 0(a6) # a5 = new board ()
    bltz a7, animate_move_ray_done #  stop scanning at new wall, empty, portal
    
    beq a7, s9, animate_move_ray_match # match if new == old val
    beq a7, t6, animate_move_ray_match # match if new == doubled old val
    j animate_move_ray_advance # else keep scanning
    
animate_move_ray_match:
    mv t4, t5 # rec farthest matching dist
    
animate_move_ray_advance:
    add t2, t2, t0 # rr = rr + dr
    add t3, t3, t1 # cc = cc + dc
    addi t5, t5, 1 # inc curr distnance
    j animate_move_ray_loop 
    
animate_move_ray_done:
    lw t5, 32(sp) # load current step ( 1 = 1/4, 2 = 2/4, 3 = 3/4)
    mul t4, t4, s3 # t4 = best dist * C
    mul t4, t4, t5 # t4 = ___ * step
    srai t4, t4, 2 # t4 = ___ / 4
    
    #get in between pixel x = 9 + cC + dc * offset
    mul t2, s6, s3
    addi t2, t2, 9
    mul t3, t1, t4
    add s7, t2, t3 # s7 = in between pixel x
    
    #get in between pixel y = 9 + rC + dr * offset
    mul t2, s5, s3
    addi t2, t2, 9
    mul t3, t0, t4
    add s8, t2, t3 # s8 = in between pixel y
    
    jal ra, render_board_draw_tile # draw tile at (s7,s8)
    
    lw s5, 28(sp) # restore r
    lw s6, 24(sp) # restore c
    
animate_move_foreground_next:
    addi s6, s6, 1 # incr col counter
    blt s6, s2, animate_move_foreground_column # repeat for current row
    addi s5, s5, 1 # incr row counter
    blt s5, s2, animate_move_foreground_row # repeat for all row

    lw t0, 32(sp) # t0 = get current step
    addi t0, t0, 1 # inc step
    li t1, 3 # t1 = 3
    ble t0, t1, animate_move_step_loop # repeat while step<=3

    mv a0, s1 # a0 = new board addr
    mv a1, s2 # a1 = N
    li a2, -1
    jal ra, render_board

    
    # restore sp
    lw ra , 92(sp)
    lw s0, 88(sp)
    lw s1, 84(sp)
    lw s2, 80(sp)
    lw s3, 76(sp)
    lw s4, 72(sp)
    lw s5, 68(sp)
    lw s6, 64(sp)
    lw s7, 60(sp)
    lw s8, 56(sp)
    lw s9, 52(sp)
    lw s10, 48(sp)
    lw s11, 44(sp)
    addi sp, sp, 96
    ret