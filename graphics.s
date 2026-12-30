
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
    # FOR Stack frame documentation, 80 bytes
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
    
    
    
 
    
