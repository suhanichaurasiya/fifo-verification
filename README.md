# Synchronous FIFO Verification Testbench

A class-based, UVM-style SystemVerilog testbench that verifies a parameterized synchronous FIFO
with directed tests, constrained-random stimulus, a scoreboard reference model, SVA assertions,
functional coverage, and a Python regression runner.

## Results

| Metric | Result |
|---|---|
| Regression | **50/50 seeds passing**, 1,000 random transactions + 9 directed tests per seed |
| Scoreboard checks | **172,004** across the regression (data, full, empty, count every cycle) |
| Functional coverage | **100%** of 17 bins on every seed |
| Bug detection | Injected count bug (`make bug`) caught by the scoreboard in directed test D8 (first mid-level simultaneous read+write) |

## Architecture

```
            +-----------+       +---------+       +-----------+
 txn  --->  |  driver   | --->  |   DUT   | --->  |  monitor  |
(random /   | (negedge) |  vif  |sync_fifo|  vif  | (posedge) |
 directed)  +-----------+       +---------+       +-----+-----+
                                     |                  |
                              SVA assertions     +------+-------+
                                                 |              |
                                           scoreboard       coverage
                                          (queue model)    collector
```

| File | Role |
|---|---|
| `rtl/sync_fifo.sv` | Design under test: parameterized width/depth, registered read, full/empty/count |
| `tb/fifo_if.sv` | Interface bundling DUT signals for the class-based testbench |
| `tb/fifo_tb_pkg.sv` | Transaction, driver, monitor, scoreboard, and coverage classes |
| `tb/tb_top.sv` | Top level: DUT, SVA checkers, directed and constrained-random tests |
| `scripts/regress.py` | Runs N seeds, parses results, reports pass rate and coverage |

## Test plan

| ID | Feature | Stimulus | Check |
|---|---|---|---|
| D1 | Reset | Assert reset | empty=1, full=0, count=0 |
| D2 | Fill | Write DEPTH entries | count increments, full asserts at DEPTH |
| D3 | Overflow | Write while full | Write ignored, count unchanged (SVA `a_no_overflow`) |
| D4 | Simultaneous R/W at full | wr_en + rd_en while full | Read succeeds, write blocked, data order kept |
| D5 | Drain | Read DEPTH entries | Data matches write order (FIFO ordering) |
| D6 | Underflow | Read while empty | Read ignored, count unchanged (SVA `a_no_underflow`) |
| D7 | Simultaneous R/W at empty | wr_en + rd_en while empty | Write succeeds, read blocked |
| D8 | Streaming | Simultaneous R/W at mid-level | Count holds, data passes through in order |
| D9 | Reset mid-operation | Reset with data inside | FIFO and model return to empty |
| R1 | Constrained random | 1,000 txns in write-heavy / read-heavy / balanced phases | Scoreboard + SVA every cycle |

**Always-on checks:** scoreboard compares read data, full, empty, and count against a queue model every cycle;
SVA checks that full and empty are never both high and that count stays in range.

### Coverage bins (17)
- Occupancy levels 0 through 8 (9 bins)
- Full, empty, write-while-full, read-while-empty
- Simultaneous read+write: anywhere, at full, at empty
- Full-to-empty drain sequence

## How to run

**Locally (Verilator 5.x + z3 solver):**
```bash
make run                 # all tests, seed 1
make run SEED=7 TEST=random NUM_TXNS=5000
make regress             # 50-seed regression via Python
make waves               # dump waves.vcd (open in GTKWave)
make bug                 # inject a design bug and watch the testbench catch it
```

**On EDA Playground (free, in the browser):** put `rtl/sync_fifo.sv` in the design pane and the three
`tb/` files in the testbench pane (interface, package, then `tb_top`). Choose a commercial
SystemVerilog simulator such as Aldec Riviera-PRO or Synopsys VCS, and tick "Open EPWave after run" to view waveforms.

## Debugging exercise

`make bug` compiles the FIFO with `INJECT_BUG`, where the count register ignores simultaneous
read+write. The scoreboard flags a `count` mismatch during directed test D8 (at full or empty only one operation succeeds, so D4 and D7 cannot expose it). Opening the waveform
(`make waves` with the bug define) shows `count` incrementing on a cycle where both `wr_en` and `rd_en` are high.

## Next steps
- Port components to full UVM (`uvm_driver`, `uvm_monitor`, `uvm_scoreboard`, sequences)
- Replace the coverage class with native covergroups and cross coverage
- Add an asynchronous (dual-clock) FIFO variant with CDC checks
