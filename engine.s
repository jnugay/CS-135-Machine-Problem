# engine.s: sliding, merging and moves
# included by main.s, do not run this file on its own

.text

.globl slide_line
slide_line: # slide one line toward index 0
# in : a0 = line address, a1 = N
# out: a0 = points, a1 = 1 if the line changed, else 0
# FOR Stack frame documentation: no frame (calls nothing, uses only a and t registers)
    mv t0, a0 # t0 = address of the cell being read
    mv t1, a0 # t1 = address of the next free spot
    mv t2, a1 # t2 = cells left to read
    li a0, 0 # points
    li a1, 0 # changed = 0
    li t4, 0 # t4 = value of the last placed tile (0 = none)

slide_line_loop:
    lw t3, 0(t0) # t3 = cell value
    beqz t3, slide_line_next # skip empty cells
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
    add a0, a0, t3 # points = points + new value
    li a1, 1 # changed = 1
    li t4, 0 # this tile can't merge again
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
# out: a0 = points, a1 = 1 if the board changed, else 0
# FOR Stack frame documentation, 64 bytes (push_frame):
# 60 ra | 56 s0 | 52 s1 | 48 s2 | 44 s3 | 40 s4 | 36 s5 | 32-12 s6 to s11 | 0-8 unused
    push_frame
    mv s0, a0 # s0 = board address
    mv s1, a1 # s1 = N
    mv s2, a2 # s2 = direction
    li s3, 0 # s3 = total points
    li s4, 0 # s4 = changed
    li s5, 0 # s5 = row

    # transform the board so the move becomes a left slide
    # W: transpose | A: nothing | S: transpose then reverse | D: reverse
    li t0, 1
    beq s2, t0, make_move_row # A
    li t0, 3
    beq s2, t0, make_move_reverse # D
    mv a0, s0
    mv a1, s1
    li a2, 0
    jal ra, transform_board
    beqz s2, make_move_row # W

make_move_reverse:
    mv a0, s0
    mv a1, s1
    li a2, 1
    jal ra, transform_board

make_move_row: # slide every row left
    mul t0, s5, s1 # row * N
    slli t0, t0, 2 # times 4 bytes
    add a0, s0, t0 # a0 = start of the row
    mv a1, s1
    jal ra, slide_line
    add s3, s3, a0 # add the points
    or s4, s4, a1 # changed if any row changed
    addi s5, s5, 1
    blt s5, s1, make_move_row

    # turn board back, in the opposite order
    li t0, 1
    beq s2, t0, make_move_done # A
    beqz s2, make_move_transpose_back # W
    mv a0, s0
    mv a1, s1
    li a2, 1
    jal ra, transform_board
    li t0, 3
    beq s2, t0, make_move_done # D

make_move_transpose_back:
    mv a0, s0
    mv a1, s1
    li a2, 0
    jal ra, transform_board

make_move_done:
    mv a0, s3
    mv a1, s4
    pop_frame
    ret


	

	
	
