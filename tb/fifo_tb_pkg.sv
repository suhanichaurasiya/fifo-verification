// Class-based, UVM-style verification components:
// transaction -> driver -> DUT -> monitor -> scoreboard + coverage
package fifo_tb_pkg;

  localparam int WIDTH = 8;
  localparam int DEPTH = 8;

  //--------------------------------------------------------------------
  // Transaction: one clock cycle of stimulus
  //--------------------------------------------------------------------
  class fifo_txn;
    rand bit             wr_en;
    rand bit             rd_en;
    rand bit [WIDTH-1:0] wr_data;
    int                  wr_weight = 50;  // % chance of a write, tuned per test phase

    constraint c_wr { wr_en dist {1 := wr_weight, 0 := (100 - wr_weight)}; }
    constraint c_rd { rd_en dist {1 := (100 - wr_weight), 0 := wr_weight}; }
  endclass

  //--------------------------------------------------------------------
  // Driver: applies transactions to the interface on the falling edge
  //--------------------------------------------------------------------
  class fifo_driver;
    virtual fifo_if vif;
    function new(virtual fifo_if vif); this.vif = vif; endfunction

    task reset(int cycles = 2);
      vif.rst_n   <= 1'b0;
      vif.wr_en   <= 1'b0;
      vif.rd_en   <= 1'b0;
      vif.wr_data <= '0;
      repeat (cycles) @(negedge vif.clk);
      vif.rst_n <= 1'b1;
    endtask

    task drive(bit wr, bit rd, bit [WIDTH-1:0] data);
      @(negedge vif.clk);
      vif.wr_en   <= wr;
      vif.rd_en   <= rd;
      vif.wr_data <= data;
    endtask

    task idle(); drive(0, 0, '0); endtask
  endclass

  //--------------------------------------------------------------------
  // Coverage collector: functional coverage bins counted per cycle
  // (written as a class so it runs on simulators without covergroup support)
  //--------------------------------------------------------------------
  class fifo_coverage;
    int fill_hits [DEPTH+1];  // each occupancy level 0..DEPTH
    int full_hits, empty_hits;
    int wr_while_full, rd_while_empty;
    int simul_rw, simul_rw_full, simul_rw_empty;
    int full_to_empty_xfers;  // drained completely after being full
    bit seen_full;

    function void sample(bit wr, bit rd, bit full, bit empty, int count);
      fill_hits[count]++;
      if (full)  begin full_hits++;  seen_full = 1; end
      if (empty) begin empty_hits++; if (seen_full) begin full_to_empty_xfers++; seen_full = 0; end end
      if (wr && full)        wr_while_full++;
      if (rd && empty)       rd_while_empty++;
      if (wr && rd)          simul_rw++;
      if (wr && rd && full)  simul_rw_full++;
      if (wr && rd && empty) simul_rw_empty++;
    endfunction

    function real percent();
      int hit = 0, total = 0;
      foreach (fill_hits[i]) begin total++; if (fill_hits[i] > 0) hit++; end
      total += 8;
      hit += (full_hits > 0) + (empty_hits > 0) + (wr_while_full > 0) + (rd_while_empty > 0)
           + (simul_rw > 0) + (simul_rw_full > 0) + (simul_rw_empty > 0) + (full_to_empty_xfers > 0);
      return 100.0 * hit / total;
    endfunction

    function void report();
      int hit = 0;
      foreach (fill_hits[i]) if (fill_hits[i] > 0) hit++;
      $display("[COV] fill levels hit: %0d/%0d", hit, DEPTH+1);
      $display("[COV] full=%0d empty=%0d wr_while_full=%0d rd_while_empty=%0d",
               full_hits, empty_hits, wr_while_full, rd_while_empty);
      $display("[COV] simul_rw=%0d simul_rw_full=%0d simul_rw_empty=%0d full->empty=%0d",
               simul_rw, simul_rw_full, simul_rw_empty, full_to_empty_xfers);
      $display("[COV] functional coverage: %0.1f%%", percent());
    endfunction
  endclass

  //--------------------------------------------------------------------
  // Scoreboard: queue-based reference model, checks data, flags, count
  //--------------------------------------------------------------------
  class fifo_scoreboard;
    bit [WIDTH-1:0] model[$];
    bit [WIDTH-1:0] expected_rd;
    bit             check_rd;
    int             checks, errors;

    // Called with pre-edge inputs/flags; updates the reference model
    function void predict(bit wr, bit rd, bit [WIDTH-1:0] data, bit full, bit empty, int count);
      bit model_full  = (model.size() == DEPTH);
      bit model_empty = (model.size() == 0);
      compare("full",  full,  model_full);
      compare("empty", empty, model_empty);
      compare("count", count, model.size());
      check_rd = 0;
      if (rd && !model_empty) begin
        expected_rd = model.pop_front();
        check_rd = 1;
      end
      if (wr && !model_full) model.push_back(data);
    endfunction

    // Called just after the edge to check registered read data
    function void check_read(bit [WIDTH-1:0] rd_data);
      if (check_rd) compare("rd_data", rd_data, expected_rd);
    endfunction

    function void compare(string what, int actual, int exp);
      checks++;
      if (actual !== exp) begin
        errors++;
        if (errors <= 10)
          $display("[SCB] MISMATCH %s at %0t: got %0d expected %0d", what, $time, actual, exp);
      end
    endfunction

    function void reset(); model.delete(); check_rd = 0; endfunction
  endclass

  //--------------------------------------------------------------------
  // Monitor: samples the interface each cycle, feeds scoreboard + coverage
  //--------------------------------------------------------------------
  class fifo_monitor;
    virtual fifo_if vif;
    fifo_scoreboard scb;
    fifo_coverage   cov;
    function new(virtual fifo_if vif, fifo_scoreboard scb, fifo_coverage cov);
      this.vif = vif; this.scb = scb; this.cov = cov;
    endfunction

    task run();
      forever begin
        @(posedge vif.clk);
        if (!vif.rst_n) begin scb.reset(); continue; end
        // Active region: DUT nonblocking updates have not landed yet,
        // so these are the values the DUT acts on at this edge
        scb.predict(vif.wr_en, vif.rd_en, vif.wr_data, vif.full, vif.empty, int'(vif.count));
        cov.sample(vif.wr_en, vif.rd_en, vif.full, vif.empty, int'(vif.count));
        #1;
        scb.check_read(vif.rd_data);
      end
    endtask
  endclass

endpackage
