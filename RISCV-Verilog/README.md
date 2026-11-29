# RV32I Single-Cycle & 5-Stage Pipelined Processor (Verilog)

This directory contains a modular, educational 32-bit RISC-V (RV32I) processor implemented in Verilog with **two side-by-side top-level cores** built from the same primary and helper units:

1. **`riscv_single_cycle`** (`primary_units/riscv_single_cycle.v`): completes one instruction per clock cycle through a combinational datapath.
2. **`riscv_pipelined`** (`primary_units/riscv_pipelined.v`): overlays a 5-stage pipeline (`IF -> ID -> EX -> MEM -> WB`) directly over the same functional blocks using modular forwarding and hazard-control units.

## Architecture

- **Program counter and instruction memory:** byte-addressed PC, word-wide instructions, asynchronous instruction reads, optional `$readmemh` initialization, and NOP (`ADDI x0,x0,0`) reads for uninitialized or out-of-range locations.
- **Control and immediate generation:** opcode/funct-based control for the supported instruction families and I, S, B, U, and J immediates.
- **Register file:** 32 x 32-bit registers, two asynchronous read ports, one synchronous write port, synchronous reset, and hardwired `x0` reads/writes.
- **Execution:** 32-bit ALU with a shared ripple-carry adder (built from 8-bit adders and full/half adders), logical operations, signed/unsigned comparisons, a mux-based barrel shifter, and a combinational `ALUSel` output multiplexer.
- **Branching and jumps:** dedicated `branch_unit` comparator (`BrEq`, `BrLT`) for conditional branches, plus `JAL` and `JALR` (`& ~1` target LSB clearing and `PC+4` link writeback).
- **Data memory:** parameterized byte array, little-endian byte/halfword/word stores and signed/unsigned loads. Reads are combinational; writes occur on the rising clock edge.
- **5-stage pipeline overlay (`riscv_pipelined`):**
  - Stage registers: `IF/ID`, `ID/EX`, `EX/MEM`, and `MEM/WB`.
  - `forwarding_unit`: resolves `EX/MEM -> EX` (including `PC+4` link forwarding for `JAL`/`JALR`) and `MEM/WB -> EX` data hazards for ALU inputs, branch comparisons, and store data, paired with same-cycle `WB -> ID` bypass in Decode.
  - `hazard_unit`: inserts a 1-cycle load-use stall (`PC` + `IF/ID` hold, `ID/EX` bubble) gated by actual source-register usage, and flushes `IF/ID` + `ID/EX` on taken EX branches and jumps (static predict-not-taken).

## Instruction coverage

Both `riscv_single_cycle` and `riscv_pipelined` execute the 37 RV32I instructions below:

- R-type: `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND`.
- Immediate ALU: `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI`.
- Loads: `LB`, `LH`, `LW`, `LBU`, `LHU`.
- Stores: `SB`, `SH`, `SW`.
- Control flow: `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`, `JAL`, `JALR`.
- Upper immediates: `LUI`, `AUIPC`.

The top-level defaults are 256 instruction words and 4096 data-memory bytes, configurable via `IMEM_WORDS`, `DMEM_BYTES`, and `IMEM_INIT_FILE`.

## Limits and assumptions

- Educational simulation-oriented cores without caches, bus protocols, privilege modes, CSRs, interrupts, traps, or M/C/F extensions.
- Illegal encodings do not trap and follow safe decoder defaults.
- Misaligned and out-of-range data accesses do not raise exceptions; out-of-range writes are ignored and out-of-range reads return zero.
- Instruction memory is word indexed using `PC[31:2]`. Reset is synchronous and active high.

## Source layout

- `primary_units/`: `riscv_single_cycle.v`, `riscv_pipelined.v`, `forwarding_unit.v`, `hazard_unit.v`, `control_unit.v`, `alu.v`, `branch_unit.v`, `data_mem.v`, `imm_generator.v`, `instruction_mem.v`, and `reg_file.v`.
- `helper_units/`: `2to1_mux.v`, `32-bit_mux.v`, `32-bit_adder.v`, `8-bit_adder.v`, `barrel_shifter.v`, `full_adder.v`, and `half_adder.v`.
- `testbench/`: unit benches plus top-level integration benches `tb_riscv_single_cycle.v` and `tb_riscv_pipelined.v`.
