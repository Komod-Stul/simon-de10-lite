# Simon Memory Game on the DE10-Lite FPGA

A Simon memory game written in Verilog for the Terasic DE10-Lite board (Intel MAX 10, 10M50DAF484C7G). The board shows a random sequence on four LEDs, and the player repeats it with the switches. Every correct round adds one step. Built as the design project for EECS 3201 (Digital Logic Design) at York University, Fall 2026.

## Demo

<p align="center">
  <a href="https://drive.google.com/file/d/1-fDWnulghEzcodEipXKJoEU_rsFdGMu_/view"><img src="docs/demo-thumbnail.jpg" width="380" alt="Demo video: PASS screen"></a>
  &nbsp;
  <img src="docs/fail.jpg" width="380" alt="FAIL screen">
</p>
<p align="center"><b>Click the left image to watch the demo video (4:55).</b><br>
Left: win screen (<code>PASS</code>, high score 04). Right: wrong input (<code>FAIL</code>).<br>
<sub>The demo build uses <code>MAX_LEVEL = 4</code> so the PASS screen can be shown quickly. The code in this repository uses 16.</sub></p>

## Controls

| Input | Function |
|---|---|
| KEY0 | Start a new game (works at any time) |
| SW0–SW3 | Pick one of LEDR0–LEDR3 |
| KEY1 | Confirm the picked switch |
| SW8 | 0 = normal speed, 1 = fast playback |
| SW9 | Reset: stops the game and clears the high score |

## Displays

| Output | Meaning |
|---|---|
| LEDR0–LEDR3 | Sequence playback; during your turn they show the switch you picked |
| LEDR5 | On during your turn |
| LEDR9 | Flashes when KEY1 is pressed with zero or several switches up (the press is ignored) |
| HEX1–HEX0 | Current level (sequence length, 1–16) |
| HEX5–HEX4 | High score (most rounds completed in one game) |
| HEX3–HEX0 | `FAIL` after a wrong step, `PASS` after completing all 16 steps |

## How it works

![FSM](docs/fsm.png)

- **Game controller:** Moore FSM with eight states: IDLE, ADD, PRE, SHOW_ON, SHOW_OFF, INPUT, FAIL, WIN.
- **Random steps:** 16-bit LFSR (x^16 + x^14 + x^13 + x^11 + 1) that runs on every clock and is never reset, so the sequence depends on when the player presses the buttons.
- **Sequence memory:** 16 × 2-bit register array.
- **Playback timing:** counters on the 50 MHz clock (0.6 s on, 0.3 s off at normal speed; 0.25 s / 0.15 s in fast mode). The off-gap makes a repeated LED show as two separate flashes.
- **Buttons:** two-flip-flop synchronizer, 10 ms debounce counter and falling-edge detector, so each press gives exactly one clock pulse. Switches are also synchronized.
- **Displays:** seven-segment digit decoder plus fixed letter patterns for FAIL and PASS.

The game length is set by the `MAX_LEVEL` parameter (default 16). For a quick demo of the win screen, set it to a smaller value such as 4 and recompile.

## Files

| File | Contents |
|---|---|
| `simon.v` | All Verilog: top module `simon`, `button` (synchronize + debounce + edge detect), `digit_decoder` |
| `simon.qsf` | Quartus settings and DE10-Lite pin assignments |
| `simon.qpf` | Quartus project file |
| `docs/fsm.png` | State diagram (source: `docs/fsm.dot`) |
| `docs/*.jpg` | Photos of the board from the demo video |

## Build and run

1. Open `simon.qpf` in Quartus Prime Lite 20.1.
2. Processing → Start Compilation.
3. Tools → Programmer → Hardware Setup → USB-Blaster → Add File `output_files/simon.sof` → Start.
4. Put all switches down and press KEY0.

## Author

Alexandr Pak, Computer Engineering, York University
