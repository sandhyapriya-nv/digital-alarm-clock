`timescale 1ns/1ns
module tb;
  reg clk = 0, reset = 1, alarm_button = 0, time_button = 0, fast_watch = 0;
  reg [3:0] key = 10;
  wire sound_alarm;
  wire [7:0] d3, d2, d1, d0;

  alarm_clock dut (clk, reset, alarm_button, time_button, fast_watch, key,
                   sound_alarm, d3, d2, d1, d0);
  always #5 clk = ~clk;

  integer errors = 0, afails = 0, checks = 0;
  integer mins = 0, pending = 0;       // reference model of current time
  integer c_set_time = 0, c_set_alarm = 0, c_show_alarm = 0, c_timeout = 0;
  integer c_ring = 0, c_midnight = 0, c_fast = 0, c_normal = 0, hit = 0;

  // number on the display as HHMM
  function integer shown(input dummy);
    shown = (d3-8'h30)*1000 + (d2-8'h30)*100 + (d1-8'h30)*10 + (d0-8'h30);
  endfunction
  function integer hhmm(input integer m);
    hhmm = (m/60)*100 + (m%60);
  endfunction

  task check(input integer got, input integer exp, input [8*24:1] name);
    begin
      checks = checks + 1;
      if (got !== exp) begin
        errors = errors + 1;
        $display("ERROR %0s: got=%0d exp=%0d t=%0t", name, got, exp, $time);
      end
    end
  endtask

  task press(input [3:0] k);
    begin
      @(negedge clk) key = k;
      repeat (3) @(negedge clk);
      key = 10;
      repeat (3) @(negedge clk);
    end
  endtask

  task type_time(input integer t);
    begin
      press((t/1000)%10); press((t/100)%10); press((t/10)%10); press(t%10);
    end
  endtask

  task set_time(input integer t);
    begin
      type_time(t);
      pending = (t/100)*60 + (t%100);
      @(negedge clk) time_button = 1;
      @(negedge clk) time_button = 0;
      repeat (3) @(negedge clk);
      c_set_time = c_set_time + 1;
      check(shown(0), t, "set time");
    end
  endtask

  task set_alarm(input integer t);
    begin
      type_time(t);
      @(negedge clk) alarm_button = 1;
      @(negedge clk) alarm_button = 0;
      repeat (3) @(negedge clk);
      c_set_alarm = c_set_alarm + 1;
    end
  endtask

  task next_minute;
    begin
      @(posedge dut.one_minute);
      repeat (2) @(negedge clk);
    end
  endtask

  // ---------- reference model ----------
  always @(posedge clk)
    if (reset)               mins = 0;
    else if (dut.load_new_c) mins = pending;
    else if (dut.one_minute) begin
      if (mins == 1439) c_midnight = c_midnight + 1;
      if (fast_watch) c_fast = c_fast + 1; else c_normal = c_normal + 1;
      mins = (mins + 1) % 1440;
    end

  // ---------- assertions and coverage ----------
  always @(negedge clk) if (!reset) begin
    assert (dut.cur_ms_hr*10 + dut.cur_ls_hr < 24 && dut.cur_ms_min*10 + dut.cur_ls_min < 60)
      else begin afails = afails + 1; $error("illegal time"); end
    assert (!(dut.show_a && dut.show_new_time))
      else begin afails = afails + 1; $error("two display modes"); end
    assert (!sound_alarm || dut.alarm_set)
      else begin afails = afails + 1; $error("alarm rang without being set"); end
    if (sound_alarm) c_ring = c_ring + 1;
    if (dut.show_a)  c_show_alarm = c_show_alarm + 1;
  end

  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb);
    repeat (3) @(negedge clk);
    reset = 0;
    repeat (3) @(negedge clk);
    check(shown(0), 0, "after reset");
    check(sound_alarm, 0, "silent after reset");

    set_time(1259);
    set_alarm(1300);
    @(negedge clk) alarm_button = 1;
    repeat (3) @(negedge clk);
    check(shown(0), 1300, "show alarm");
    alarm_button = 0;
    repeat (3) @(negedge clk);
    check(shown(0), 1259, "back to time");

    next_minute;                       // one real minute (15360 cycles)
    check(shown(0), 1300, "12:59 to 13:00");
    check(sound_alarm, 1, "alarm rings");

    fast_watch = 1;
    next_minute;
    check(shown(0), 1301, "13:01");
    check(sound_alarm, 0, "alarm stops");

    press(4'd2);                       // type one key, then wait
    check(dut.show_new_time, 1, "key entry");
    repeat (12*256) @(negedge clk);
    check(dut.show_new_time, 0, "timeout");
    c_timeout = c_timeout + 1;
    check(shown(0), hhmm(mins), "time after timeout");

    set_time(959);  next_minute; check(shown(0), 1000, "09:59 to 10:00");
    set_time(1959); next_minute; check(shown(0), 2000, "19:59 to 20:00");
    set_time(2359); next_minute; check(shown(0), 0,    "23:59 to 00:00");

    $dumpoff;                          // keeps the waveform small
    repeat (1440) begin                // every minute of a full day
      next_minute;
      check(shown(0), hhmm(mins), "full day");
    end

    hit = (c_set_time>0) + (c_set_alarm>0) + (c_show_alarm>0) + (c_timeout>0) +
          (c_ring>0) + (c_midnight>0) + (c_fast>0) + (c_normal>0);
    $display("functional_coverage=%0d%%", hit*100/8);
    $display("assertion_failures=%0d", afails);
    $display("checks=%0d errors=%0d", checks, errors);
    if (errors == 0 && afails == 0 && hit == 8) $display("TEST PASSED");
    else $display("TEST FAILED");
    $finish;
  end
endmodule
