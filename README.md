```markdown
# RV32I Processor Design (Logisim & Verilog)

A complete, working single-cycle 32-bit RISC-V (**RV32I**) processor built to the specifications in `processor_design_RV32.pdf`, implemented in both **Logisim (2.7.1)** and **Verilog**.

## Project Status & Branching Workflow

* **`main` branch (MVP — Complete & Working):** Hosts the verified single-cycle RV32I implementations in both Logisim and Verilog, supporting the full base integer instruction set (R-type, I-type ALU, loads/stores across byte/halfword/word widths, all six conditional branches, `LUI`, `AUIPC`, `JAL`, and `JALR`).
* **Feature branches:** Architectural extensions—such as multi-stage pipelining, data forwarding, and hazard detection—are developed on dedicated branches and merged into `main` only after full functional verification.

---

## Implementations

### 1. Verilog (RTL)
The single-cycle RV32I Verilog implementation is complete and verified. For module hierarchy, RTL details, and simulation/testbench instructions, see the dedicated `README.md` inside the Verilog directory.

### 2. Logisim (`RISCV-Logisim/`)
The single-cycle Logisim datapath (`datapath.circ`) is complete and verified end-to-end across all base RV32I instructions.

#### High-Level Datapath & Control Flow

```text
                    +---------------------------------------------------------+
                    |                   datapath.circ                         |
                    |                                                         |
  +--------+   PC   |  +------------------+   Inst[31:0]                      |
  |  PC    |--------+->| instruction_mem  |-------+-----------------------+   |
  | (PC+4, |        |  +------------------+       |                       |   |
  | & ~1)  |<--+    |                             v                       v   |
  +--------+   |    |  +---------------+    +-----------+          +--------+ |
      ^        |    |  | register_file |    |  control  |--BrUn--->|brancher| |
      | PCSel  |    |  +---------------+    +-----------+<-BrEQ/LT-+--------+ |
      |        |    |     | RS1    | RS2       |    |                         |
      |        |    |     v        v           |    | ALU_op[2:0]             |
      |        |    |  [A_sel]  [B_sel]        |    v                         |
      |        |    |     |        |           |  +-------------+             |
      |        |    |     |   (Imm_Gen)        |  | alu_control |<--f3,f7[30] |
      |        |    |     v        v           |  +-------------+             |
      |        |    |  +--------------+        |         | ALU_sel[3:0]       |
      |        |    |  |     ALU      |<-------+---------+                    |
      |        |    |  +--------------+        |                              |
      |        |    |         | alu_result     |                              |
      |        +----+---------+-------+--------+---------> [data_mem]         |
      |                               |                         |             |
      +--- (from control)             +-----> [WBSel MUX] <-----+             |
                                                   |  (00=MEM, 01=ALU, 10=PC+4)
                                                   +--> back to register_file

```

#### Core Subcircuits

* **`program_counter.circ`**: 32-bit `PC` register with async `RESET`, `PC + 4` adder, 1-bit `PCSel` MUX (`0 = PC + 4`, `1 = alu`), and a built-in `& 0xFFFFFFFE` LSB mask so `JALR` target alignment is handled directly without needing a separate target-adder block.
* **`instruction_mem.circ`**: Word-indexed ROM (`Addr[11:2]`) holding the RV32I program image.
* **`register_file.circ`**: 32 x 32-bit register bank (`x0` hardwired to `0`) with two asynchronous read ports (`RS1`, `RS2`) and a synchronous write port (`CLK`, `W_E`, `RESET`).
* **`imm_generator.circ`**: Extracts and sign-extends `I`, `S`, `B`, `U`, and `J` immediates selected by 3-bit `Imm_Sel` (`000=I`, `001=S`, `010=B`, `011=U`, `100=J`).
* **`brancher.circ`**: Compares `RS1` and `RS2` in signed (`BrUn = 0`) or unsigned (`BrUn = 1`) mode and outputs `Br_EQ` and `Br_LT`.
* **`data_mem.circ`**: Four 8-bit byte-lane RAM banks supporting `LB`, `LBU`, `LH`, `LHU`, `LW`, `SB`, `SH`, and `SW` with proper lane enables and sign/zero extension.
* **`alu.circ`**: Built on a hierarchical ripple-carry adder (`HalfAdder` -> `FullAdder` -> `8-bit Adder` -> `32-bit Adder`) with shared two's-complement subtraction (`sub_en` asserted for `SUB`, `SLT`, and `SLTU`), bitwise logic, barrel shifters (`SLL`, `SRL`, `SRA`), and `BSEL` pass-through for `LUI`.

#### Control & ALU Control Logic

**Main Control (`control.circ`)** decodes the 7-bit opcode (`Instruction[6:0]`) into one-hot instruction-class signals and resolves branch outcomes internally using `func3`, `Br_EQ`, and `Br_LT`:

* **`BrUn`**: Driven by `Instruction[13]` (`func3[1]`) to distinguish signed (`BLT`/`BGE`) from unsigned (`BLTU`/`BGEU`) comparisons.
* **`PCSel` (1-bit)**: `branch_taken | JAL | JALR`. Since the branch comparator operates in parallel, the ALU computes all branch, `JAL`, and `JALR` targets directly.
* **`WBSel` / `Mem_to_Reg` (2-bit)**: `00 = MEM` (Loads), `01 = ALU` (R/I/U-type), `10 = PC + 4` (`JAL`/`JALR`).
* **`ALU_op` (3-bit)**: Groups instructions by how the ALU operation is selected:

| `ALU_op` | Instruction Class | Behavior in `alu_control.circ` |
| --- | --- | --- |
| `000` | Load, Store, Branch, `AUIPC`, `JAL`, `JALR` | Forces `ADD` (`0000`), ignoring `func3`/`func7` |
| `001` | R-type (`0x33`) | Decodes `func3` and `func7` (`Instruction[30]`) — enables `SUB` and `SRA` |
| `010` | I-type ALU (`0x13`) | Decodes `func3` and `func7` for `SRAI`, while gating `SUB` off so negative `ADDI` immediates (`Instruction[30] = 1`) never subtract |
| `011` | `LUI` (`0x37`) | Forces `BSEL` (`1010`) to pass the U-immediate straight through the ALU |

**ALU Control (`alu_control.circ`)** combines `ALU_op[2:0]`, `func3` (`Instruction[14:12]`), and `func7` (`Instruction[30]`) via a two-stage MUX tree (`is_sub = ALU_op[0] & func7`) to drive the 4-bit `ALU_sel` bus into `alu.circ`:

| `ALU_sel` | Operation | `ALU_sel` | Operation |
| --- | --- | --- | --- |
| `0000` | `ADD` | `0110` | `SRL` |
| `0001` | `SUB` | `0111` | `SRA` |
| `0010` | `SLL` | `1000` | `OR` |
| `0011` | `SLT` (signed) | `1001` | `AND` |
| `0100` | `SLTU` (unsigned) | `1010` | `BSEL` (`LUI` pass-through) |
| `0101` | `XOR` | `1011`–`1111` | Default `0` |