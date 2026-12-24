# CS 135 Machine Problem: N × N 2048

A 2048 game for any board size from 2×2 to 16×16, written in 32-bit RISC-V assembly (RV32IM) for RARS v1.6. It adds walls, portals, and undo/redo stored on the stack.

**Status:** Setup only

## Requirements

- Java 17 or newer
- RARS v1.6, saved in `tools/rars1_6.jar`
- Delayed Branching turned off in RARS

## Files

| File | Contents |
|---|---|
| `main.s` | Constants, game data, input, printing, commands |
| `engine.s` | Sliding, merging, portals, moves, spawning, hint solver |
| `history.s` | Undo, redo, board packing |
| `graphics.s` | Bitmap display (bonus) |
| `cc_check.asm` | Calling-convention check from the MP specs |
| `tests/` | Sample inputs (`.in`) and expected outputs (`.expected`) |

`main.s` includes the other three `.s` files, so assemble `main.s` only.

## Run

From the project folder:

```sh
java -jar tools/rars1_6.jar ae1 se2 nc sm main.s
```

## Test

Run a sample and compare it with the expected output. No output from `diff` means it matches.

```sh
java -jar tools/rars1_6.jar ae1 se2 nc sm main.s < tests/sample1.in > sample1.out
diff -u -B -w tests/sample1.expected sample1.out
```

| Sample | Covers |
|---|---|
| `sample1` | Movement and merging |
| `sample2` | Wall, portals, and spawning |
| `sample3` | Hint (bonus), undo, and redo |

Check the calling convention (`cc_check.asm` goes first, without `sm`):

```sh
java -jar tools/rars1_6.jar ae1 se2 nc cc_check.asm main.s
```

## Input

One value per line:

1. Board size N (2 to 16)
2. Seed
3. Spawning: `0` for off, `1` for on
4. N² board cells, row by row
5. Commands

| Cell value | Printed as | Meaning |
|---|---|---|
| `0` | `.` | Empty |
| `2`, `4`, `8`, ... | the number | Tile |
| `-1` | `#` | Wall |
| `-2` | `@` | Portal (none or exactly two) |

## Commands

| Command | Action |
|---|---|
| `W` `A` `S` `D` | Move up, left, down, right |
| `U` | Undo |
| `R` | Redo |
| `H`, then a depth from 1 to 5 | Suggest a move (bonus) |
| `Q` | Quit |

## Progress

**Checkpoint 1: board and basic movement (35 points)**

1.1 Board input and output (10)

- [x] Read N, seed, spawn flag, and N² cells
- [x] Accept an optional `0` before N
- [x] Exit with an error if the input is invalid
- [x] Find any cell with `base + 4(rN + c)`
- [x] Print `SCORE: <score>` and the board, using `.`, `#`, and `@`
- [x] Read commands, skipping spaces and new lines
- [x] `Q` prints only `FINAL SCORE: <score>`, then exits

1.2 Sliding without merging (10)

- [x] `A` left
- [x] `D` right
- [x] `W` up
- [x] `S` down
- [x] A move that changes nothing keeps the score and still prints the board

1.3 Merging and score (15)

- [x] Equal neighboring tiles merge
- [x] Each tile merges only once per move (`2 2 2 2` becomes `4 4 . .`)
- [x] Add each merged tile's value to the score
- [x] `slide_line` returns the points and a changed flag
- [x] `sample1` passes

**Checkpoint 2: full game rules (45 points)**

2.1 Spawning and game over (10)

- [ ] Random number formula matches the PDF's seed 42 example
- [ ] Spawn only after a move that changes the board, and only if spawning is on
- [ ] Pick the empty cell with the first number, and 2 or 4 with the second
- [ ] Leave the seed alone if nothing spawns
- [ ] Detect game over: board is full and no move works
- [ ] Print the game over banner, final board, score, and closing message
- [ ] `-2` mode: generate a board and read commands from the console

2.2 Walls and portals (15)

- [ ] Walls never move, and tiles can't cross or merge through them
- [ ] Tiles exit the paired portal in the same direction
- [ ] Tiles stay put when the portal exit is blocked
- [ ] Tiles can merge after leaving a portal
- [ ] Each tile teleports at most once per move
- [ ] Process rows top to bottom and columns left to right
- [ ] Portals work in all four directions
- [ ] `sample2` passes

2.3 Calling convention (20)

- [ ] `slide_line`, `transform_board`, and `make_move` are exported and working
- [ ] Every function restores `sp`, `ra`, and any `s` registers it uses
- [ ] No function relies on `t` or `a` registers surviving a call
- [ ] `sp` stays 16-byte aligned
- [ ] `cc_check.asm` prints PASS

**Checkpoint 3: undo and redo (20 points)**

- [ ] Save the board, score, and seed on the stack before each effective move
- [ ] `U` restores the previous state
- [ ] `R` restores the undone state
- [ ] A new effective move clears the redo history
- [ ] A move that changes nothing leaves undo and redo alone
- [ ] `U` and `R` are safe when there is nothing to undo or redo
- [ ] Reuse freed records instead of always growing the stack
- [ ] Long undo and redo chains work
- [ ] `sample3` passes, apart from the bonus `HINT` line

**Bonus (35 points)**

B.1 Board packing (5)

- [ ] Pack eight cells into each word
- [ ] Unpack back to the same board
- [ ] Save unpacked if any tile is above 8192

B.2 Bitmap display and live keyboard (15)

- [ ] `1` mode: generate a board and read keys without Enter
- [ ] Accept uppercase and lowercase keys
- [ ] Draw colored tiles with pixel digits, walls, and portals
- [ ] Animate slides

B.3 Hint solver (15)

- [ ] Search depths 1 to 5 recursively, with each board copy on the stack
- [ ] Simulate spawns when spawning is on
- [ ] Break ties in the order W, A, S, D
- [ ] Print `HINT: NONE <score>` when no move works
- [ ] Leave the real board, score, and seed unchanged
- [ ] Highlight the best move on the display
- [ ] `sample3` passes fully

**Submission**

- [ ] Documentation PDF, including a stack-frame diagram for every function
- [ ] All `.s` files combined into one `<studentnumber>.asm`
