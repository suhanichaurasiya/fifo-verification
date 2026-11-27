// Top-level testbench: DUT, assertions, and directed + constrained-random tests
// Plusargs: +TEST=directed|random|all  +NUM_TXNS=<n>   (seed set by simulator)
`timescale 1ns/1ps
module tb_top;
  import fifo_tb_pkg::*;

  logic clk = 0;
  always #5 clk = ~clk;

  fifo_if #(.WIDTH(WIDTH), .DEPTH(DEPTH)) vif (clk);

  sync_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (
    .clk(clk), .rst_n(vif.rst_n), .wr_en(vif.wr_en), .rd_en(vif.rd_en),
    .wr_data(vif.wr_data), .rd_data(vif.rd_data),
    .full(vif.full), .empty(vif.empty), .count(vif.count)
  );

  //------------------------------------------------------------------
  // SVA checkers
  //------------------------------------------------------------------
  int assert_fails = 0;

  a_not_full_and_empty: assert property (@(posedge clk) disable iff (!vif.rst_n)
    !(vif.full && vif.empty)) else begin assert_fails++; $display("[SVA] full and empty both high"); end

  a_count_in_range: assert property (@(posedge clk) disable iff (!vif.rst_n)
    vif.count <= DEPTH) else begin assert_fails++; $display("[SVA] count out of range"); end

  a_no_overflow: assert property (@(posedge clk) disable iff (!vif.rst_n)
    (vif.full && vif.wr_en && !vif.rd_en) |=> (vif.count == $past(vif.count)))
    else begin assert_fails++; $display("[SVA] write while full changed count"); end

  a_no_underflow: assert property (@(posedge clk) disable iff (!vif.rst_n)
    (vif.empty && vif.rd_en && !vif.wr_en) |=> (vif.count == $past(vif.count)))
    else begin assert_fails++; $display("[SVA] read while empty changed count"); end

  //------------------------------------------------------------------
  // Environment
  //------------------------------------------------------------------
  fifo_driver     drv;
  fifo_monitor    mon;
  fifo_scoreboard scb;
  fifo_coverage   cov;

  // Directed test plan items (see README test plan)
  task automatic directed_tests();
    $display("[TEST] D1 reset: flags after reset");
    drv.reset();
    drv.idle();

    $display("[TEST] D2 fill to full");
    for (int i = 0; i < DEPTH; i++) drv.drive(1, 0, 8'(8'hA0 + i));

    $display("[TEST] D3 overflow: write while full");
    repeat (3) drv.drive(1, 0, 8'hFF);

    $display("[TEST] D4 simultaneous read+write while full");
    drv.drive(1, 1, 8'h5A);

    $display("[TEST] D5 drain to empty");
    for (int i = 0; i < DEPTH; i++) drv.drive(0, 1, '0);

    $display("[TEST] D6 underflow: read while empty");
    repeat (3) drv.drive(0, 1, '0);

    $display("[TEST] D7 simultaneous read+write while empty");
    drv.drive(1, 1, 8'h3C);

    $display("[TEST] D8 mid-level streaming read+write");
    repeat (3) drv.drive(1, 0, 8'h11);
    for (int i = 0; i < 6; i++) drv.drive(1, 1, 8'(i));

    $display("[TEST] D9 reset mid-operation");
    drv.reset();
    drv.idle();
  endtask

  task automatic random_test(int n);
    fifo_txn t = new();
    int phase_weights[3] = '{80, 20, 50};  // write-heavy, read-heavy, balanced
    $display("[TEST] R1 constrained-random: %0d transactions", n);
    for (int i = 0; i < n; i++) begin
      t.wr_weight = phase_weights[(i / 50) % 3];
      if (!t.randomize()) begin $display("[TEST] randomize failed"); $finish; end
      drv.drive(t.wr_en, t.rd_en, t.wr_data);
    end
  endtask

  initial begin
    string test;
    int    n;
    if (!$value$plusargs("TEST=%s", test))   test = "all";
    if (!$value$plusargs("NUM_TXNS=%d", n))  n    = 1000;
`ifdef WAVES
    $dumpfile("waves.vcd");
    $dumpvars(0, tb_top);
`endif
    scb = new();
    cov = new();
    drv = new(vif);
    mon = new(vif, scb, cov);
    fork mon.run(); join_none

    drv.reset();
    if (test == "directed" || test == "all") directed_tests();
    if (test == "random"   || test == "all") random_test(n);
    drv.idle();
    repeat (2) @(posedge clk);

    cov.report();
    $display("[SCB] checks=%0d errors=%0d  [SVA] failures=%0d", scb.checks, scb.errors, assert_fails);
    if (scb.errors == 0 && assert_fails == 0) $display("TEST PASSED");
    else                                      $display("TEST FAILED");
    $finish;
  end
endmodule
