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