# CS 135 Machine Problem: N × N 2048

A 2048 game for any board size from 2×2 to 16×16, written in 32-bit RISC-V assembly (RV32IM) for RARS v1.6. It adds walls, portals, and undo/redo stored on the stack.

**Status:** Completed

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
