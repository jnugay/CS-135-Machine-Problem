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
#36 s8 | 40 s9 | 44 s10 | 48 s11 | 52-63 padding | 64-319 flags (256 bytes)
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