# Each saved state is one record on the stack:
# 0 next record | 4 record size | 8 format (1 = raw) | 12 score | 16 seed | 20 board

.text

.globl push_snapshot
push_snapshot: # save the board, score and seed in a new record
# in : a0 = address of the list head (undo_head or redo_head)
# out: nothing, but sp stays lower if a new record was made
# FOR Stack frame documentation: no temporary frame, a new record is align16(20 + 4 * N * N) bytes
    la t0, board_n
    lw t0, 0(t0)
    mul t0, t0, t0 # t0 = number of cells
    slli t1, t0, 2 # 4 bytes per cell
    addi t1, t1, 35 # 20 for the header, 15 for rounding up
    andi t1, t1, -16 # t1 = record size, a multiple of 16

    # look for an old record that is big enough
    la t2, hist_free # t2 = address of the link to this record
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
    lw t4, 0(a0)
    sw t4, 0(t3) # next = old head
    sw t3, 0(a0) # head = this record
    li t4, 1
    sw t4, 8(t3) # format = raw
    la t4, score
    lw t4, 0(t4)
    sw t4, 12(t3) # save the score
    la t4, seed
    lw t4, 0(t4)
    sw t4, 16(t3) # save the seed

    la t5, board # t5 = live board
    addi t6, t3, 20 # t6 = saved board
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
# FOR Stack frame documentation: no frame (uses only a and t registers)
    lw t3, 0(a0) # t3 = newest record
    lw t4, 12(t3)
    la t5, score
    sw t4, 0(t5) # score goes back
    lw t4, 16(t3)
    la t5, seed
    sw t4, 0(t5) # seed goes back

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
