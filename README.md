# asa_dll_ctrl
dll_ctrl: mode controller (CFG/ARMED/NORMAL/SLEEP), PTB time, Light Sleep timers.

Part of the ASA Data Link Layer (spec v2.0, chapter 5), SystemVerilog-2012.

- Files: dll_ctrl.sv 
- Compile order: asa_dll_pkg/rtl/dll_pkg.sv first, then this repo's rtl/*.sv (top module: dll_ctrl)
- Lint: `verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-UNUSEDPARAM --top-module dll_ctrl dll_pkg.sv rtl/*.sv` (0 warnings)
- Interfaces: see section 10 of the micro-architecture doc; internals: section 11.
- Assumptions: spec gaps are marked in comments in the RTL; register addresses are placeholders.
