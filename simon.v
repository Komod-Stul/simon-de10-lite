// EECS 3201 - Design Project: Simon memory game on the DE10-Lite
// Alexandr Pak
//
// Controls
//   KEY0: start a new game (any time)
//   SW0-SW3: pick one of LEDR0-LEDR3
//   KEY1: confirm the picked switch
//   SW8: 0 = normal speed, 1 = fast playback
//   SW9: reset (up = game stopped, high score cleared)
// Displays
//   HEX1-HEX0: current level (length of the sequence, 1-16)
//   HEX5-HEX4: high score (most rounds completed in one game)
//   HEX3-HEX0: "FAIL" after a wrong input, "PASS" after completing 16 steps
//   LEDR0-3: sequence playback; during your turn they show the switch you picked
//   LEDR5: on during your turn
//   LEDR9: flashes when KEY1 is pressed with zero or several switches up (press ignored)

module simon #(
    parameter ON_NORM  = 30_000_000,  // 0.6 s  LED on(normal)
    parameter OFF_NORM = 15_000_000,  // 0.3 s  gap(normal)
    parameter ON_FAST  = 12_500_000,  // 0.25 s LED on(fast)
    parameter OFF_FAST = 7_500_000,  // 0.15 s gap(fast)
    parameter PRE_WAIT = 30_000_000,  // 0.6 s pause before each playback
    parameter ERR_TIME = 25_000_000,  // 0.5 s LEDR9 flash
    parameter DEB_TIME = 500_000,  // 10 ms  button debounce
    parameter MAX_LEVEL = 16   // steps needed to win (PASS)
)(
    input MAX10_CLK1_50,
    input [1:0] KEY,
    input [9:0] SW,
    output [9:0] LEDR,
    output [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);
    wire clk = MAX10_CLK1_50;

    // ---------------- inputs ----------------
    // buttons: debounce + one pulse per press
    wire start_press, enter_press;
    button btn0 (.clk(clk), .key_n(KEY[0]), .press(start_press));
    button btn1 (.clk(clk), .key_n(KEY[1]), .press(enter_press));
    defparam btn0.DEB_TIME = DEB_TIME;
    defparam btn1.DEB_TIME = DEB_TIME;

    // switches: two flip-flops to synchronize them to the clock
    reg [9:0] sw_a = 0, sw = 0;
    always @(posedge clk) begin
        sw_a <= SW;
        sw <= sw_a;
    end
    wire reset = sw[9];
    wire fast = sw[8];

    // which switch is picked (combinational): valid only if exactly one of SW0-SW3 is up
    reg [1:0] pick;
    reg pick_valid;
    always @(*) begin
        case (sw[3:0])
            4'b0001: begin pick = 2'd0; pick_valid = 1'b1; end
            4'b0010: begin pick = 2'd1; pick_valid = 1'b1; end
            4'b0100: begin pick = 2'd2; pick_valid = 1'b1; end
            4'b1000: begin pick = 2'd3; pick_valid = 1'b1; end
            default: begin pick = 2'd0; pick_valid = 1'b0; end
        endcase
    end

    // ---------------- random generator ----------------
    // 16-bit LFSR(Linear-feedback Shift Register, x^16 + x^14 + x^13 + x^11 + 1. It runs on every clock and is
    // never reset, so the value read when a step is added depends on exactly
    // when the player pressed the buttons -> a different sequence each game.
    reg [15:0] lfsr = 16'hACE1;
    always @(posedge clk)
        lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};

    // ---------------- sequence memory ----------------
    reg [1:0] seq [0:15];  // up to 16 steps, 2 bits each (which LED)

    // ---------------- game FSM ----------------
    localparam IDLE = 3'd0,  // waiting for KEY0
               ADD = 3'd1,  // append one random step
               PRE = 3'd2, // short pause before playback
               SHOW_ON = 3'd3,  // LED of current step on
               SHOW_OFF = 3'd4, // gap between steps
               INPUT = 3'd5,  // player's turn
               FAIL = 3'd6, // wrong input
               WIN = 3'd7;  // all 16 steps done

    reg [2:0] state = IDLE;
    reg [4:0] level = 0;  // length of the sequence (0-16)
    reg [3:0] idx = 0; // position in the sequence
    reg [24:0] timer = 0; // timing for playback
    reg [4:0] high = 0;  // high score
    reg [24:0] err_timer = 0; // LEDR9 flash

    wire [24:0] on_time  = fast ? ON_FAST  : ON_NORM;
    wire [24:0] off_time = fast ? OFF_FAST : OFF_NORM;

    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            level <= 0;
            idx <= 0;
            timer <= 0;
            high <= 0;
            err_timer <= 0;
        end else begin
            if (err_timer != 0)
                err_timer <= err_timer - 1;

            if (start_press) begin    // KEY0 = new game, any time
                level <= 0;
                state <= ADD;
            end else begin
                case (state)
                    IDLE, FAIL, WIN: ;   // wait for KEY0

                    ADD: begin   // keep old steps, add one new
                        seq[level[3:0]] <= lfsr[1:0];
                        level <= level + 1;
                        idx <= 0;
                        timer <= 0;
                        state <= PRE;
                    end

                    PRE: begin
                        if (timer == PRE_WAIT - 1) begin
                            timer <= 0;
                            state <= SHOW_ON;
                        end else
                            timer <= timer + 1;
                    end

                    SHOW_ON: begin
                        if (timer >= on_time - 1) begin
                            timer <= 0;
                            state <= SHOW_OFF;
                        end else
                            timer <= timer + 1;
                    end

                    SHOW_OFF: begin
                        if (timer >= off_time - 1) begin
                            timer <= 0;
                            if (idx == level - 1) begin
                                idx <= 0;
                                state <= INPUT;
                            end else begin
                                idx <= idx + 1;
                                state <= SHOW_ON;
                            end
                        end else
                            timer <= timer + 1;
                    end

                    INPUT: begin
                        if (enter_press) begin
                            if (!pick_valid)
                                err_timer <= ERR_TIME;  // ignored, flash LEDR9
                            else if (pick != seq[idx])
                                state <= FAIL;  // wrong
                            else if (idx == level - 1) begin   // whole round correct
                                if (level > high)
                                    high <= level;
                                if (level == MAX_LEVEL)
                                    state <= WIN;
                                else
                                    state <= ADD;
                            end else
                                idx <= idx + 1;   // next step
                        end
                    end
                endcase
            end
        end
    end

    // ---------------- LEDs ----------------
    reg [3:0] game_leds;
    always @(*) begin
        game_leds = 4'b0000;
        if (state == SHOW_ON)
            game_leds[seq[idx]] = 1'b1;
        else if (state == INPUT && pick_valid)
            game_leds[pick] = 1'b1;
    end

    assign LEDR = {err_timer != 0, 3'b000, state == INPUT, 1'b0, game_leds};

    // ---------------- displays ----------------
    localparam BLANK = 8'b1111_1111;
    localparam CH_F  = 8'b1000_1110;
    localparam CH_A = 8'b1000_1000;
    localparam CH_I = 8'b1100_1111;
    localparam CH_L = 8'b1100_0111;
    localparam CH_P = 8'b1000_1100;
    localparam CH_S = 8'b1001_0010;

    wire [4:0] lvl_t = level / 10, lvl_o = level % 10;
    wire [4:0] hi_t = high / 10, hi_o  = high % 10;
    wire [7:0] lvl_tens, lvl_ones, hi_tens, hi_ones;
    digit_decoder d0 (.x(lvl_o), .seg(lvl_ones));
    digit_decoder d1 (.x(lvl_t), .seg(lvl_tens));
    digit_decoder d4 (.x(hi_o), .seg(hi_ones));
    digit_decoder d5 (.x(hi_t), .seg(hi_tens));

    assign HEX5 = hi_tens;
    assign HEX4 = hi_ones;
    assign HEX3 = (state == FAIL) ? CH_F : (state == WIN) ? CH_P : BLANK;
    assign HEX2 = (state == FAIL) ? CH_A : (state == WIN) ? CH_A : BLANK;
    assign HEX1 = (state == FAIL) ? CH_I : (state == WIN) ? CH_S : lvl_tens;
    assign HEX0 = (state == FAIL) ? CH_L : (state == WIN) ? CH_S : lvl_ones;
endmodule

// Debounce a push button and give one clock-cycle pulse per press.
// KEY is active-low (0 = pressed).
module button #(parameter DEB_TIME = 500_000) (
    input clk,
    input key_n,
    output press
);
    reg s0 = 1'b1, s1 = 1'b1;  // synchronizer
    always @(posedge clk) begin
        s0 <= key_n;
        s1 <= s0;
    end

    reg stable = 1'b1;  // debounced value
    reg [19:0] cnt    = 0;
    always @(posedge clk) begin
        if (s1 == stable)
            cnt <= 0;
        else if (cnt == DEB_TIME - 1) begin
            stable <= s1;   // input held steady long enough
            cnt    <= 0;
        end else
            cnt <= cnt + 1;
    end

    reg prev = 1'b1;
    always @(posedge clk) prev <= stable;
    assign press = prev & ~stable; // 1 -> 0 = pressed
endmodule

// Digit 0-9 -> seven-segment, active-low {dp,g,f,e,d,c,b,a} (decoder from my Lab 2,3,4)
module digit_decoder (
    input [4:0] x,
    output reg [7:0] seg
);
    always @(*) begin
        case (x)
            5'd0: seg = 8'b1100_0000;
            5'd1: seg = 8'b1111_1001;
            5'd2: seg = 8'b1010_0100;
            5'd3: seg = 8'b1011_0000;
            5'd4: seg = 8'b1001_1001;
            5'd5: seg = 8'b1001_0010;
            5'd6: seg = 8'b1000_0010;
            5'd7: seg = 8'b1111_1000;
            5'd8: seg = 8'b1000_0000;
            5'd9: seg = 8'b1001_0000;
            default: seg = 8'b1111_1111;
        endcase
    end
endmodule