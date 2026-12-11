`timescale 1ns/1ns
// Digital alarm clock: 256 Hz clock, HH:MM, ASCII digits for an LCD

module timegen (
  input  clk, reset, reset_count, fast_watch,
  output reg one_second,
  output     one_minute
);
  reg [13:0] count;
  reg        one_minute_reg;

  // minute pulse: 256 Hz x 60 = 15360 cycles
  always @(posedge clk or posedge reset)
    if (reset)                    begin count <= 0; one_minute_reg <= 0; end
    else if (reset_count)         begin count <= 0; one_minute_reg <= 0; end
    else if (count == 14'd15359)  begin count <= 0; one_minute_reg <= 1; end
    else                          begin count <= count + 1'b1; one_minute_reg <= 0; end

  // second pulse: every 256 cycles
  always @(posedge clk or posedge reset)
    if (reset)                    one_second <= 0;
    else if (reset_count)         one_second <= 0;
    else                          one_second <= (count[7:0] == 8'd255);

  assign one_minute = fast_watch ? one_second : one_minute_reg;
endmodule

module fsm (
  input        clk, reset, one_second, time_button, alarm_button,
  input  [3:0] key,
  output       load_new_a, show_a, show_new_time, load_new_c, shift, reset_count
);
  parameter SHOW_TIME = 3'b000, KEY_ENTRY = 3'b001, KEY_STORED = 3'b010,
            SHOW_ALARM = 3'b011, SET_ALARM_TIME = 3'b100,
            SET_CURRENT_TIME = 3'b101, KEY_WAITED = 3'b110;
  parameter NOKEY = 4'd10;

  reg [2:0] pre_state, next_state;
  reg [3:0] count1, count2;     // timeout counters (seconds)
  wire time_out;                // active low

  always @(posedge clk or posedge reset)
    if (reset)                        count1 <= 0;
    else if (pre_state != KEY_ENTRY)  count1 <= 0;
    else if (count1 == 4'd9)          count1 <= 0;
    else if (one_second)              count1 <= count1 + 1'b1;

  always @(posedge clk or posedge reset)
    if (reset)                        count2 <= 0;
    else if (pre_state != KEY_WAITED) count2 <= 0;
    else if (count2 == 4'd9)          count2 <= 0;
    else if (one_second)              count2 <= count2 + 1'b1;

  assign time_out = (count1 == 4'd9 || count2 == 4'd9) ? 1'b0 : 1'b1;

  always @(posedge clk or posedge reset)
    if (reset) pre_state <= SHOW_TIME;
    else       pre_state <= next_state;

  always @(*)
    case (pre_state)
      SHOW_TIME:
        if (alarm_button)      next_state = SHOW_ALARM;
        else if (key != NOKEY) next_state = KEY_STORED;
        else                   next_state = SHOW_TIME;
      KEY_STORED:              next_state = KEY_WAITED;
      KEY_WAITED:
        if (key == NOKEY)      next_state = KEY_ENTRY;
        else if (!time_out)    next_state = SHOW_TIME;
        else                   next_state = KEY_WAITED;
      KEY_ENTRY:
        if (alarm_button)      next_state = SET_ALARM_TIME;
        else if (time_button)  next_state = SET_CURRENT_TIME;
        else if (!time_out)    next_state = SHOW_TIME;
        else if (key != NOKEY) next_state = KEY_STORED;
        else                   next_state = KEY_ENTRY;
      SHOW_ALARM:              next_state = alarm_button ? SHOW_ALARM : SHOW_TIME;
      default:                 next_state = SHOW_TIME;
    endcase

  assign show_new_time = (pre_state == KEY_ENTRY || pre_state == KEY_STORED ||
                          pre_state == KEY_WAITED);
  assign show_a      = (pre_state == SHOW_ALARM);
  assign load_new_a  = (pre_state == SET_ALARM_TIME);
  assign load_new_c  = (pre_state == SET_CURRENT_TIME);
  assign reset_count = (pre_state == SET_CURRENT_TIME);
  assign shift       = (pre_state == KEY_STORED);
endmodule

module keyreg (
  input            clk, reset, shift,
  input      [3:0] key,
  output reg [3:0] ms_hr, ls_hr, ms_min, ls_min
);
  always @(posedge clk or posedge reset)
    if (reset)      {ms_hr, ls_hr, ms_min, ls_min} <= 16'h0;
    else if (shift) {ms_hr, ls_hr, ms_min, ls_min} <= {ls_hr, ms_min, ls_min, key};
endmodule

module counter (
  input            clk, reset, one_minute, load_new_c,
  input      [3:0] new_ms_hr, new_ls_hr, new_ms_min, new_ls_min,
  output reg [3:0] ms_hr, ls_hr, ms_min, ls_min
);
  always @(posedge clk or posedge reset)
    if (reset)           {ms_hr, ls_hr, ms_min, ls_min} <= 16'h0;
    else if (load_new_c) {ms_hr, ls_hr, ms_min, ls_min} <=
                         {new_ms_hr, new_ls_hr, new_ms_min, new_ls_min};
    else if (one_minute) begin
      if (ms_hr == 2 && ls_hr == 3 && ms_min == 5 && ls_min == 9)       // 23:59
        {ms_hr, ls_hr, ms_min, ls_min} <= 16'h0;
      else if (ls_hr == 9 && ms_min == 5 && ls_min == 9) begin          // x9:59
        ms_hr <= ms_hr + 1'b1; ls_hr <= 0; ms_min <= 0; ls_min <= 0;
      end else if (ms_min == 5 && ls_min == 9) begin                    // xx:59
        ls_hr <= ls_hr + 1'b1; ms_min <= 0; ls_min <= 0;
      end else if (ls_min == 9) begin                                   // xx:x9
        ms_min <= ms_min + 1'b1; ls_min <= 0;
      end else
        ls_min <= ls_min + 1'b1;
    end
endmodule

module alarm_reg (
  input            clk, reset, load_new_a,
  input      [3:0] new_ms_hr, new_ls_hr, new_ms_min, new_ls_min,
  output reg [3:0] ms_hr, ls_hr, ms_min, ls_min,
  output reg       alarm_set      // stops the alarm ringing at 00:00 after reset
);
  always @(posedge clk or posedge reset)
    if (reset) begin
      {ms_hr, ls_hr, ms_min, ls_min} <= 16'h0;
      alarm_set <= 0;
    end else if (load_new_a) begin
      {ms_hr, ls_hr, ms_min, ls_min} <= {new_ms_hr, new_ls_hr, new_ms_min, new_ls_min};
      alarm_set <= 1;
    end
endmodule

module lcd_driver (
  input      [3:0] alarm_time, current_time, key,
  input            show_a, show_new_time,
  output reg [7:0] display_time,
  output           digit_match
);
  reg [3:0] value;

  always @(*)
    if (show_new_time) value = key;
    else if (show_a)   value = alarm_time;
    else               value = current_time;

  always @(*)
    if (value <= 4'd9) display_time = 8'h30 + value;   // ASCII '0' to '9'
    else               display_time = 8'h3A;           // error

  assign digit_match = (current_time == alarm_time);
endmodule

module alarm_clock (
  input        clk, reset, alarm_button, time_button, fast_watch,
  input  [3:0] key,
  output       sound_alarm,
  output [7:0] display_ms_hr, display_ls_hr, display_ms_min, display_ls_min
);
  wire one_second, one_minute, reset_count;
  wire load_new_a, load_new_c, show_a, show_new_time, shift, alarm_set;
  wire [3:0] key_ms_hr, key_ls_hr, key_ms_min, key_ls_min;
  wire [3:0] cur_ms_hr, cur_ls_hr, cur_ms_min, cur_ls_min;
  wire [3:0] al_ms_hr, al_ls_hr, al_ms_min, al_ls_min;
  wire [3:0] match;

  timegen   u_tg  (.clk(clk), .reset(reset), .reset_count(reset_count),
                   .fast_watch(fast_watch), .one_second(one_second), .one_minute(one_minute));
  fsm       u_fsm (.clk(clk), .reset(reset), .one_second(one_second),
                   .time_button(time_button), .alarm_button(alarm_button), .key(key),
                   .load_new_a(load_new_a), .show_a(show_a), .show_new_time(show_new_time),
                   .load_new_c(load_new_c), .shift(shift), .reset_count(reset_count));
  keyreg    u_key (.clk(clk), .reset(reset), .shift(shift), .key(key),
                   .ms_hr(key_ms_hr), .ls_hr(key_ls_hr), .ms_min(key_ms_min), .ls_min(key_ls_min));
  counter   u_cnt (.clk(clk), .reset(reset), .one_minute(one_minute), .load_new_c(load_new_c),
                   .new_ms_hr(key_ms_hr), .new_ls_hr(key_ls_hr),
                   .new_ms_min(key_ms_min), .new_ls_min(key_ls_min),
                   .ms_hr(cur_ms_hr), .ls_hr(cur_ls_hr), .ms_min(cur_ms_min), .ls_min(cur_ls_min));
  alarm_reg u_al  (.clk(clk), .reset(reset), .load_new_a(load_new_a),
                   .new_ms_hr(key_ms_hr), .new_ls_hr(key_ls_hr),
                   .new_ms_min(key_ms_min), .new_ls_min(key_ls_min),
                   .ms_hr(al_ms_hr), .ls_hr(al_ls_hr), .ms_min(al_ms_min), .ls_min(al_ls_min),
                   .alarm_set(alarm_set));

  lcd_driver u_d3 (al_ms_hr,  cur_ms_hr,  key_ms_hr,  show_a, show_new_time, display_ms_hr,  match[3]);
  lcd_driver u_d2 (al_ls_hr,  cur_ls_hr,  key_ls_hr,  show_a, show_new_time, display_ls_hr,  match[2]);
  lcd_driver u_d1 (al_ms_min, cur_ms_min, key_ms_min, show_a, show_new_time, display_ms_min, match[1]);
  lcd_driver u_d0 (al_ls_min, cur_ls_min, key_ls_min, show_a, show_new_time, display_ls_min, match[0]);

  assign sound_alarm = alarm_set & (&match);
endmodule
