IVERILOG ?= iverilog
VVP ?= vvp
.PHONY: check measure formal clean
check: measure
	IVERILOG="$(IVERILOG)" VVP="$(VVP)" bash tb/invalid.sh
	diff -u reports/results.txt build/results.txt
	diff -u reports/samples.csv build/samples.csv
	diff -u reports/wave.svg build/wave.svg

measure:
	@mkdir -p build
	@: >build/results.txt
	@set -eu; for pair in 1:1 3:2 8:3 16:3 32:3 32:8; do \
	  n=$${pair%:*}; p=$${pair#*:}; \
	  python3 tb/model.py $$n $$p; \
	  $(IVERILOG) -g2012 -s test -Ptest.N=$$n -Ptest.P=$$p -o build/run rtl/irq_ctrl.sv tb/test.sv; \
	  trace=; if [ "$$pair" = "8:3" ]; then trace=+trace; fi; \
	  $(VVP) build/run $$trace >build/sim-$$n-$$p.log || { cat build/sim-$$n-$$p.log; exit 1; }; \
	  grep '^PASS' build/sim-$$n-$$p.log >>build/results.txt; \
	  yosys -ql build/synth-$$n-$$p.log -p "read_verilog -sv rtl/irq_ctrl.sv; chparam -set N $$n -set P $$p irq_ctrl; synth -noabc -top irq_ctrl; check -assert; stat"; \
	  awk '/Number of cells:/ {n=$$NF} END {if(!n)exit 1; print "generic_cells=" n}' build/synth-$$n-$$p.log >>build/results.txt; \
	done
	@bash tb/prove.sh >>build/results.txt
	@cat build/results.txt
	python3 tb/wave.py

formal:
	bash tb/prove.sh
clean:
	rm -rf build
