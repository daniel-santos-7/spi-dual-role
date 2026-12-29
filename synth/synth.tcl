# --------------------------------------------------------------------
# Leaf project
# developed by: Daniel Santos
# script: Yosys synthesis of TOP (run by make synth)
# 2026
# --------------------------------------------------------------------

yosys -import

set top $::env(TOP)
set dir [file dirname [info script]]

yosys ghdl {*}$::env(GHDLFLAGS) $top
synth -top $top
write_verilog -noattr $dir/$top.v
tee -q -o $dir/$top.stat stat
