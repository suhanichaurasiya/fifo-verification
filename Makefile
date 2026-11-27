# Local build with Verilator 5.x (EDA Playground: paste files, any SV simulator)
VERILATOR ?= verilator
SRCS = rtl/sync_fifo.sv tb/fifo_if.sv tb/fifo_tb_pkg.sv tb/tb_top.sv
FLAGS = --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style --top-module tb_top \
        -CFLAGS "-std=c++20 -fcoroutines" -o sim
TEST ?= all
SEED ?= 1
NUM_TXNS ?= 1000

build: obj_dir/sim
obj_dir/sim: $(SRCS)
	$(VERILATOR) $(FLAGS) $(DEFS) $(SRCS) > build.log 2>&1 || (cat build.log; exit 1)

run: build
	./obj_dir/sim +TEST=$(TEST) +NUM_TXNS=$(NUM_TXNS) +verilator+seed+$(SEED)

waves:
	$(MAKE) clean && $(MAKE) run DEFS="+define+WAVES --trace"

bug:
	$(MAKE) clean && $(MAKE) run DEFS="+define+INJECT_BUG"

regress: build
	python3 scripts/regress.py --seeds 50

clean:
	rm -rf obj_dir build.log waves.vcd
.PHONY: build run waves bug regress clean
