# RV32I Logisim Manual Verification Checklist

This checklist provides comprehensive input vectors and expected outputs for manually verifying each circuit in `RISCV-Logisim/` using Logisim's **Poke Tool** (radix set to Hexadecimal or Binary as appropriate).

> **Pre-Verification Fixes Reminder (from Circuit Audit):**
> Before running the tests on the affected units below, ensure the following circuit fixes are applied:
> 1. **`alu.circ`:** Set the three 4-bit `sub_en_t` comparator constants to `0x1` (`SUB`), `0x3` (`SLT`), and `0x4` (`SLTU`).
> 2. **`imm_generator.circ`:** Set Extension Type = `Sign` on the `I`, `S`, `B`, and `J` Bit Extenders, and shift `U`-type `Instruction[31:12]` into `Immediate[31:12]` with `Immediate[11:0] = 0x000`.
> 3. **`register_file.circ`:** Replace the internal `Clock` component with a 1-bit input `Pin` labeled `CLK` (and label the reset pin `RESET`).
> 4. **`control.circ` & `alu_control.circ`:** Connect the `Mem_to_Reg` (`WBSel`) wire, wire `Store` to `Imm_Sel = 001`, add `BrUn`, align `PCSel`/`Asel`/`Bsel` to PDF Table 6.7, and use the 2-bit `ALU_op` → 4-bit `ALU_sel` mapping below.

---

## 1. `HalfAdder.circ`
**Pins:** Inputs `A` (1b), `B` (1b) | Outputs `Sum` (1b), `Carry` (1b)

| # | `A` | `B` | Expected `Sum` | Expected `Carry` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `0` | `0` | `0` | `0` | Zero + Zero |
| 2 | `0` | `1` | `1` | `0` | Single high input (`B`) |
| 3 | `1` | `0` | `1` | `0` | Single high input (`A`) |
| 4 | `1` | `1` | `0` | `1` | Carry generation |

---

## 2. `FullAdder.circ`
**Pins:** Inputs `A` (1b), `B` (1b), `C_in` (1b) | Outputs `Sum` (1b), `C_out` (1b)

| # | `A` | `B` | `C_in` | Expected `Sum` | Expected `C_out` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `0` | `0` | `0` | `0` | `0` | All zeros |
| 2 | `0` | `0` | `1` | `1` | `0` | Carry-in only |
| 3 | `0` | `1` | `0` | `1` | `0` | `B` only |
| 4 | `0` | `1` | `1` | `0` | `1` | Propagate carry via `HA2` |
| 5 | `1` | `0` | `0` | `1` | `0` | `A` only |
| 6 | `1` | `0` | `1` | `0` | `1` | Propagate carry via `HA2` |
| 7 | `1` | `1` | `0` | `0` | `1` | Generate carry via `HA1` |
| 8 | `1` | `1` | `1` | `1` | `1` | All ones (`1 + 1 + 1 = 3`) |

---

## 3. `8-bit Adder.circ`
**Pins:** Inputs `A[7:0]`, `B[7:0]`, `C_in` (1b) | Outputs `Result[7:0]`, `C_out` (1b)

| # | `A` (Hex) | `B` (Hex) | `C_in` | Expected `Result` | Expected `C_out` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `0x00` | `0x00` | `0` | `0x00` | `0` | Zero baseline |
| 2 | `0x00` | `0x00` | `1` | `0x01` | `0` | `C_in` LSB injection |
| 3 | `0x0F` | `0x01` | `0` | `0x10` | `0` | Nibble carry (`bit 3 -> bit 4`) |
| 4 | `0xAA` | `0x55` | `0` | `0xFF` | `0` | Alternating bits, no carry |
| 5 | `0xAA` | `0x55` | `1` | `0x00` | `1` | Full 8-stage carry ripple from `C_in` |
| 6 | `0x7F` | `0x01` | `0` | `0x80` | `0` | Signed 8-bit positive overflow (`127 + 1`) |
| 7 | `0xFF` | `0x01` | `0` | `0x00` | `1` | Unsigned wrap-around |
| 8 | `0xFF` | `0xFF` | `1` | `0xFF` | `1` | Maximum input sum (`255 + 255 + 1 = 511`) |

---

## 4. `32-bit Adder.circ`
**Pins:** Inputs `A[31:0]`, `B[31:0]`, `C_in` (1b) | Outputs `Result[31:0]`, `C_out` (1b)

| # | `A` (Hex) | `B` (Hex) | `C_in` | Expected `Result` | Expected `C_out` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `0x00000000` | `0x00000000` | `0` | `0x00000000` | `0` | Zero baseline |
| 2 | `0x000000FF` | `0x00000001` | `0` | `0x00000100` | `0` | Byte 0 → Byte 1 carry (`ADD0 -> ADD1`) |
| 3 | `0x0000FFFF` | `0x00000001` | `0` | `0x00010000` | `0` | Byte 1 → Byte 2 carry (`ADD1 -> ADD2`) |
| 4 | `0x00FFFFFF` | `0x00000001` | `0` | `0x01000000` | `0` | Byte 2 → Byte 3 carry (`ADD2 -> ADD3`) |
| 5 | `0xFFFFFFFF` | `0x00000000` | `1` | `0x00000000` | `1` | Full 32-bit ripple from `C_in = 1` |
| 6 | `0xFFFFFFFD` | `0x00000007` | `0` | `0x00000004` | `1` | Signed negative + positive (`-3 + 7 = 4`) |
| 7 | `0x7FFFFFFF` | `0x00000001` | `0` | `0x80000000` | `0` | Signed 32-bit overflow (`+2^31 - 1 + 1`) |
| 8 | `0x00000007` | `0xFFFFFFF8` | `1` | `0x00000000` | `1` | Two's-complement `SUB` (`7 + ~7 + 1 = 0`) |
| 9 | `0x00000001` | `0xFFFFFFFD` | `1` | `0xFFFFFFFF` | `0` | Two's-complement `SUB` borrow (`1 - 2 = -1`) |

---

## 5. `alu.circ`
**Pins:** Inputs `A[31:0]`, `B[31:0]`, `ALU_sel[3:0]` | Output `alu_result[31:0]`
*(Includes all PDF Table 6-1 vectors plus overflow, shift-amount masking, and boundary checks.)*

| # | Op | `ALU_sel` | `A` (Hex) | `B` (Hex) | Expected `alu_result` | Case Tested |
| :-: | :--- | :-: | :-: | :-: | :-: | :--- |
| 1 | `ADD` | `0000` | `0x00000003` | `0x00000003` | `0x00000006` | PDF Table 6-1 (`3 + 3`) |
| 2 | `ADD` | `0000` | `0xFFFFFFFD` | `0x00000007` | `0x00000004` | PDF Table 6-1 (`-3 + 7`) |
| 3 | `SUB` | `0001` | `0xFFFFFFFC` | `0x00000001` | `0xFFFFFFFB` | PDF Table 6-1 (`-4 - 1 = -5`) |
| 4 | `SUB` | `0001` | `0x00000007` | `0x00000007` | `0x00000000` | PDF Table 6-1 (`7 - 7 = 0`) |
| 5 | `SUB` | `0001` | `0x00000000` | `0x00000001` | `0xFFFFFFFF` | Borrow from zero (`0 - 1 = -1`) |
| 6 | `SLL` | `0010` | `0x00000001` | `0x00000004` | `0x00000010` | PDF Table 6-1 (`1 << 4`) |
| 7 | `SLL` | `0010` | `0x00000001` | `0x0000001F` | `0x80000000` | Max shift amount (`1 << 31`) |
| 8 | `SLL` | `0010` | `0x00000001` | `0xFFFFFF24` | `0x00000010` | `B[31:5]` ignored (`B[4:0] = 4`) |
| 9 | `SLT` | `0011` | `0xFFFFFFFF` | `0x00000001` | `0x00000001` | PDF Table 6-1 (`-1 < 1`) |
| 10 | `SLT` | `0011` | `0x80000000` | `0x00000001` | `0x00000001` | Signed subtraction overflow (`-2^31 < 1`) |
| 11 | `SLT` | `0011` | `0x7FFFFFFF` | `0x80000000` | `0x00000000` | Signed subtraction overflow (`+Max < -Min` false) |
| 12 | `SLT` | `0011` | `0x00000005` | `0x00000005` | `0x00000000` | Equal operands (`5 < 5` false) |
| 13 | `SLTU` | `0100` | `0xFFFFFFFF` | `0x00000001` | `0x00000000` | PDF Table 6-1 (`4294967295 < 1` false) |
| 14 | `SLTU` | `0100` | `0x00000001` | `0xFFFFFFFF` | `0x00000001` | Unsigned `<` true (`1 < 4294967295`) |
| 15 | `SLTU` | `0100` | `0x00000000` | `0x00000000` | `0x00000000` | Equal zero unsigned (`0 < 0` false) |
| 16 | `XOR` | `0101` | `0xAAAAAAAA` | `0xFFFF0000` | `0x5555AAAA` | PDF Table 6-1 bitwise XOR |
| 17 | `SRL` | `0110` | `0x80000000` | `0x00000004` | `0x08000000` | PDF Table 6-1 zero-fill right shift |
| 18 | `SRL` | `0110` | `0xFFFFFFFF` | `0x0000001F` | `0x00000001` | Max logical right shift (`>> 31`) |
| 19 | `SRA` | `0111` | `0x80000000` | `0x00000004` | `0xF8000000` | PDF Table 6-1 sign-fill right shift (negative) |
| 20 | `SRA` | `0111` | `0x7FFFFFFF` | `0x00000004` | `0x07FFFFFF` | Arithmetic right shift on positive (`MSB = 0`) |
| 21 | `OR` | `1000` | `0x0000F0F0` | `0x00000F0F` | `0x0000FFFF` | PDF Table 6-1 bitwise OR |
| 22 | `AND` | `1001` | `0xFFFF00FF` | `0x0F0F0F0F` | `0x0F0F000F` | PDF Table 6-1 bitwise AND |
| 23 | `BSEL` | `1010` | `0x12345678` | `0xABCDE000` | `0xABCDE000` | PDF Table 6-1 pass-through `B` for `LUI` |

---

## 6. `alu_control.circ`
**Pins (Aligned Mapping):** Inputs `ALU_op[1:0]`, `func3[2:0]`, `func7` (`Instruction[30]`, 1b) | Output `ALU_sel[3:0]`

| # | `ALU_op` | `func3` | `func7` | Expected `ALU_sel` | Decoded Operation |
| :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `00` | `000` | `0` | `0000` | Force `ADD` (Load/Store/AUIPC/JAL/JALR/BEQ) |
| 2 | `00` | `101` | `1` | `0000` | Force `ADD` ignores non-zero `func3`/`func7` (e.g., `BGE` / `LHU`) |
| 3 | `01` | `000` | `0` | `1010` | Force `BSEL` (`LUI` with `func3=000`) |
| 4 | `01` | `111` | `1` | `1010` | Force `BSEL` ignores `func3`/`func7` (U-immediate bits in `[30,14:12]`) |
| 5 | `10` | `000` | `0` | `0000` | R-type `ADD` |
| 6 | `10` | `000` | `1` | `0001` | R-type `SUB` |
| 7 | `10` | `001` | `0` | `0010` | R-type `SLL` |
| 8 | `10` | `010` | `0` | `0011` | R-type `SLT` |
| 9 | `10` | `011` | `0` | `0100` | R-type `SLTU` |
| 10 | `10` | `100` | `0` | `0101` | R-type `XOR` |
| 11 | `10` | `101` | `0` | `0110` | R-type `SRL` |
| 12 | `10` | `101` | `1` | `0111` | R-type `SRA` |
| 13 | `10` | `110` | `0` | `1000` | R-type `OR` |
| 14 | `10` | `111` | `0` | `1001` | R-type `AND` |
| 15 | `11` | `000` | `0` | `0000` | I-type `ADDI` (`imm[10] = 0`) |
| 16 | `11` | `000` | `1` | `0000` | I-type `ADDI` (`imm[10] = 1`, e.g., `-1` — **must NOT subtract!**) |
| 17 | `11` | `001` | `0` | `0010` | I-type `SLLI` |
| 18 | `11` | `010` | `1` | `0011` | I-type `SLTI` (`imm[10]` ignored) |
| 19 | `11` | `011` | `1` | `0100` | I-type `SLTIU` (`imm[10]` ignored) |
| 20 | `11` | `100` | `1` | `0101` | I-type `XORI` |
| 21 | `11` | `101` | `0` | `0110` | I-type `SRLI` |
| 22 | `11` | `101` | `1` | `0111` | I-type `SRAI` |
| 23 | `11` | `110` | `1` | `1000` | I-type `ORI` |
| 24 | `11` | `111` | `1` | `1001` | I-type `ANDI` |

---

## 7. `control.circ`
**Pins (Aligned to PDF Table 6.7):**
Inputs: `Instruction[31:0]` (Hex), `Br_EQ` (1b), `Br_LT` (1b)
Outputs: `PCSel` (1b), `Imm_Sel[2:0]`, `Reg_Write` (1b), `BrUn` (1b), `Asel` (1b: `0=rs1, 1=PC`), `Bsel` (1b: `0=rs2, 1=Imm`), `ALU_op[1:0]`, `Mem_Write` (1b), `WBSel[1:0]` (`Mem_to_Reg`: `00=mem, 01=alu, 10=pc+4`)
*(`*` indicates a don't-care output for that instruction.)*

| # | Assembly / Case | `Instruction` | `Br_EQ` | `Br_LT` | `PCSel` | `Imm_Sel` | `Reg_Write` | `BrUn` | `Asel` | `Bsel` | `ALU_op` | `Mem_Write` | `WBSel` |
| :-: | :--- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| 1 | `add x3, x1, x2` | `0x002081B3` | `0` | `0` | `0` | `*` | `1` | `*` | `0` | `0` | `10` | `0` | `01` |
| 2 | `sub x7, x1, x2` | `0x402083B3` | `0` | `0` | `0` | `*` | `1` | `*` | `0` | `0` | `10` | `0` | `01` |
| 3 | `addi x1, x0, 10` | `0x00A00093` | `0` | `0` | `0` | `000` | `1` | `*` | `0` | `1` | `11` | `0` | `01` |
| 4 | `addi x11, x0, -1` | `0xFFF00593` | `0` | `0` | `0` | `000` | `1` | `*` | `0` | `1` | `11` | `0` | `01` |
| 5 | `lw x4, 0(x0)` | `0x00002203` | `0` | `0` | `0` | `000` | `1` | `*` | `0` | `1` | `00` | `0` | `00` |
| 6 | `lbu x7, 8(x0)` | `0x00804383` | `0` | `0` | `0` | `000` | `1` | `*` | `0` | `1` | `00` | `0` | `00` |
| 7 | `sw x3, 0(x0)` | `0x00302023` | `0` | `0` | `0` | `001` | `0` | `*` | `0` | `1` | `00` | `1` | `*` |
| 8 | `beq` (not taken) | `0x00418463` | `0` | `0` | `0` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 9 | `beq` (taken) | `0x00418463` | `1` | `0` | `1` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 10 | `bne` (taken) | `0x00209463` | `0` | `0` | `1` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 11 | `bne` (not taken) | `0x00209463` | `1` | `0` | `0` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 12 | `blt` (not taken) | `0x0020C463` | `0` | `0` | `0` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 13 | `blt` (taken) | `0x0020C463` | `0` | `1` | `1` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 14 | `bge` (taken) | `0x0020D463` | `0` | `0` | `1` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 15 | `bge` (not taken) | `0x0020D463` | `0` | `1` | `0` | `010` | `0` | `0` | `1` | `1` | `00` | `0` | `*` |
| 16 | `bltu` (taken) | `0x0020E463` | `0` | `1` | `1` | `010` | `0` | `1` | `1` | `1` | `00` | `0` | `*` |
| 17 | `bgeu` (taken) | `0x0020F463` | `0` | `0` | `1` | `010` | `0` | `1` | `1` | `1` | `00` | `0` | `*` |
| 18 | `bgeu` (not taken) | `0x0020F463` | `0` | `1` | `0` | `010` | `0` | `1` | `1` | `1` | `00` | `0` | `*` |
| 19 | `jal x6, +8` | `0x0080036F` | `0` | `0` | `1` | `100` | `1` | `*` | `1` | `1` | `00` | `0` | `10` |
| 20 | `jalr x8, 0(x9)` | `0x00048467` | `0` | `0` | `1` | `000` | `1` | `*` | `0` | `1` | `00` | `0` | `10` |
| 21 | `lui x25, 0xDEADC` | `0xDEADCCB7` | `0` | `0` | `0` | `011` | `1` | `*` | `*` | `1` | `01` | `0` | `01` |
| 22 | `auipc x5, 0x00001`| `0x00001297` | `0` | `0` | `0` | `011` | `1` | `*` | `1` | `1` | `00` | `0` | `01` |

---

## 8. `imm_generator.circ`
**Pins:** Inputs `Instruction[31:0]`, `Imm_Sel[2:0]` (`000=I, 001=S, 010=B, 011=U, 100=J`) | Output `Immediate[31:0]`

| # | Format | `Imm_Sel` | `Instruction` (Hex) | Expected `Immediate` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `I` | `000` | `0x00A00093` | `0x0000000A` | Positive I-immediate (`+10`) |
| 2 | `I` | `000` | `0xFFF00093` | `0xFFFFFFFF` | Negative I-immediate sign-extension (`-1`) |
| 3 | `I` | `000` | `0x7FF00093` | `0x000007FF` | Max positive 12-bit signed (`+2047`) |
| 4 | `I` | `000` | `0x80000093` | `0xFFFFF800` | Min negative 12-bit signed (`-2048`) |
| 5 | `S` | `001` | `0x00302623` | `0x0000000C` | Positive S-immediate (`+12`, split `[31:25 \| 11:7]`) |
| 6 | `S` | `001` | `0xFE302E23` | `0xFFFFFFFC` | Negative S-immediate sign-extension (`-4`) |
| 7 | `B` | `010` | `0x00418463` | `0x00000008` | Positive B-immediate (`+8`) |
| 8 | `B` | `010` | `0xFE019CE3` | `0xFFFFFFF8` | Negative B-immediate sign-extension (`-8`) |
| 9 | `B` | `010` | `0x00000080` | `0x00000800` | Scrambled bit check: `Instruction[7] -> Immediate[11]` (`+2048`) |
| 10 | `U` | `011` | `0xDEADCCB7` | `0xDEADC000` | Upper 20 bits placed in `[31:12]`, low 12 bits zeroed |
| 11 | `U` | `011` | `0x00001297` | `0x00001000` | `AUIPC` `+4096` offset (`1 << 12`) |
| 12 | `J` | `100` | `0x0080036F` | `0x00000008` | Positive J-immediate (`+8`) |
| 13 | `J` | `100` | `0xFF5FF06F` | `0xFFFFFFF4` | Negative J-immediate sign-extension (`-12`) |
| 14 | `J` | `100` | `0x0010006F` | `0x00000800` | Scrambled bit check: `Instruction[20] -> Immediate[11]` (`+2048`) |

---

## 9. `brancher.circ`
**Pins:** Inputs `dataA[31:0]`, `dataB[31:0]`, `brUn` (`0` = signed, `1` = unsigned) | Outputs `brEq` (1b), `brLt` (1b)

| # | `dataA` (Hex) | `dataB` (Hex) | `brUn` | Expected `brEq` | Expected `brLt` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `0x00000005` | `0x00000005` | `0` | `1` | `0` | PDF Table 6.5 equal positive (signed) |
| 2 | `0x00000005` | `0x00000005` | `1` | `1` | `0` | Equal positive (unsigned) |
| 3 | `0xFFFFFFFF` | `0xFFFFFFFF` | `0` | `1` | `0` | Equal negative (`-1 == -1`) |
| 4 | `0xFFFFFFFF` | `0x00000001` | `0` | `0` | `1` | PDF Table 6.5 signed (`-1 < 1`) |
| 5 | `0xFFFFFFFF` | `0x00000001` | `1` | `0` | `0` | PDF Table 6.5 unsigned (`4294967295 > 1`) |
| 6 | `0x00000002` | `0x00000009` | `0` | `0` | `1` | PDF Table 6.5 (`2 < 9` signed) |
| 7 | `0x00000002` | `0x00000009` | `1` | `0` | `1` | `2 < 9` unsigned |
| 8 | `0x80000000` | `0x7FFFFFFF` | `0` | `0` | `1` | Signed extremes (`-2^31 < +2^31 - 1`) |
| 9 | `0x80000000` | `0x7FFFFFFF` | `1` | `0` | `0` | Unsigned extremes (`2^31 > 2^31 - 1`) |
| 10 | `0x00000000` | `0xFFFFFFFF` | `1` | `0` | `1` | Unsigned zero vs max (`0 < 4294967295`) |

---

## 10. `JALRtarget.circ`
**Pins:** Inputs `inA[31:0]` (`@(280,200)`), `inB[31:0]` (`@(280,290)`) | Output `target[31:0]` (`@(580,230)`)

| # | `inA` (`rs1`) | `inB` (`imm`) | Expected `target` | Case Tested |
| :-: | :-: | :-: | :-: | :--- |
| 1 | `0x00000000` | `0x00000000` | `0x00000000` | Zero baseline |
| 2 | `0x00000030` | `0x00000004` | `0x00000034` | Even sum preserved |
| 3 | `0x00000030` | `0x00000005` | `0x00000034` | Odd sum (`0x35`) clears bit 0 (`& 0xFFFFFFFE`) |
| 4 | `0x00000020` | `0xFFFFFFFD` | `0x0000001C` | Negative odd offset (`32 + (-3) = 29 -> 28`) |
| 5 | `0xFFFFFFFF` | `0x00000002` | `0x00000000` | Wrap-around + LSB clear (`0x00000001 -> 0x00000000`) |

---

## 11. `program_counter.circ`
**Pins:** Inputs `CLK` (1b), `RESET` (1b), `PCSel` (1b), `alu[31:0]` | Outputs `pc[31:0]`, `pc4[31:0]`
*(Execute rows sequentially in order.)*

| Step | `RESET` | `PCSel` | `alu` (Hex) | `CLK` Action | Expected `pc` | Expected `pc4` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `1` | `0` | `0x00000000` | `0` (async) | `0x00000000` | `0x00000004` | Asynchronous reset clears `PC` |
| 2 | `0` | `0` | `0x00000040` | `0 -> 1` (↑) | `0x00000004` | `0x00000008` | Sequential `PC + 4` step 1 |
| 3 | `0` | `0` | `0x00000040` | `1 -> 0 -> 1` (↑) | `0x00000008` | `0x0000000C` | Sequential `PC + 4` step 2 |
| 4 | `0` | `1` | `0x00000040` | `1 -> 0 -> 1` (↑) | `0x00000040` | `0x00000044` | Branch / `JAL` target load (`PCSel = 1`) |
| 5 | `0` | `0` | `0x00000000` | `1 -> 0 -> 1` (↑) | `0x00000044` | `0x00000048` | Resume sequential execution from `0x40` |
| 6 | `0` | `1` | `0x00000061` | `1 -> 0 -> 1` (↑) | `0x00000060` | `0x00000064` | Odd `JALR` target clears bit 0 (`0x61 -> 0x60`) |
| 7 | `1` | `1` | `0x00000080` | `x` | `0x00000000` | `0x00000004` | `RESET = 1` overrides `PCSel = 1` |

---

## 12. `instruction_mem.circ`
**Pins:** Input `Addr[31:0]` | Output `Instruction[31:0]`
*(Verified against the 71-instruction ROM image currently stored inside `instruction_mem.circ`.)*

| # | `Addr` (Hex) | Word Index (`Addr[11:2]`) | Expected `Instruction` | Stored Assembly / Case Tested |
| :-: | :-: | :-: | :-: | :--- |
| 1 | `0x00000000` | `0` | `0x00A00093` | `addi x1, x0, 10` (Word 0) |
| 2 | `0x00000001` | `0` | `0x00A00093` | Low bits `Addr[1:0] = 01` ignored (still Word 0) |
| 3 | `0x00000003` | `0` | `0x00A00093` | Low bits `Addr[1:0] = 11` ignored (still Word 0) |
| 4 | `0x00000004` | `1` | `0x01400113` | `addi x2, x0, 20` (Word 1) |
| 5 | `0x00000008` | `2` | `0x002081B3` | `add x3, x1, x2` (Word 2) |
| 6 | `0x0000000C` | `3` | `0x00302023` | `sw x3, 0(x0)` (Word 3) |
| 7 | `0x00000010` | `4` | `0x00002203` | `lw x4, 0(x0)` (Word 4) |
| 8 | `0x00000070` | `28` (`0x1C`) | `0xDEADCCB7` | `lui x25, 0xDEADC` (Word 28) |
| 9 | `0x00000110` | `68` (`0x44`) | `0x0000006F` | `jal x0, 0` (Word 68) |
| 10 | `0x00000200` | `128` (`0x80`) | `0x00000000` | Unpopulated ROM word reads `0` |

---

## 13. `register_file.circ`
**Pins:** Inputs `CLK` (1b), `RESET` (`@(80,160)`, 1b), `W_E` (1b), `RSI_1[4:0]`, `RSI_2[4:0]`, `RDI[4:0]`, `RD[31:0]` | Outputs `RS1[31:0]`, `RS2[31:0]`
*(Execute rows sequentially in order; covers PDF Table 6.2 plus dual-read, overwrite, and reset checks.)*

| Step | `RESET` | `W_E` | `RDI` | `RD` (Hex) | `RSI_1` | `RSI_2` | `CLK` Action | Expected `RS1` | Expected `RS2` | Case Tested |
| :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `1` | `0` | `00000` | `0x00000000` | `00001` | `11111` | `0` | `0x00000000` | `0x00000000` | Reset clears `x1..x31` |
| 2 | `0` | `1` | `00001` | `0x0000000A` | `00001` | `00000` | `0 -> 1` (↑) | `0x0000000A` | `0x00000000` | PDF Table 6.2: Write `x1 = 0xA` |
| 3 | `0` | `1` | `11111` | `0xFFFFFFFF` | `00001` | `11111` | `1 -> 0 -> 1` (↑) | `0x0000000A` | `0xFFFFFFFF` | PDF Table 6.2: Write `x31 = -1` |
| 4 | `0` | `1` | `00000` | `0x12345678` | `00000` | `00001` | `1 -> 0 -> 1` (↑) | `0x00000000` | `0x0000000A` | PDF Table 6.2: Write to `x0` ignored (`x0 == 0`) |
| 5 | `0` | `0` | `00010` | `0x0000000B` | `00000` | `00010` | `1 -> 0 -> 1` (↑) | `0x00000000` | `0x00000000` | PDF Table 6.2: `W_E = 0` prevents write to `x2` |
| 6 | `0` | `0` | `00000` | `0x00000000` | `00001` | `11111` | `0` (async) | `0x0000000A` | `0xFFFFFFFF` | Asynchronous dual read (`x1`, `x31`) |
| 7 | `0` | `0` | `00000` | `0x00000000` | `00001` | `00001` | `0` (async) | `0x0000000A` | `0x0000000A` | Simultaneous read of same register (`RS1 == RS2`) |
| 8 | `0` | `1` | `00001` | `0xCAFEBABE` | `00001` | `11111` | `0 -> 1` (↑) | `0xCAFEBABE` | `0xFFFFFFFF` | Overwrite existing register `x1` |
| 9 | `1` | `0` | `00000` | `0x00000000` | `00001` | `11111` | `x` | `0x00000000` | `0x00000000` | Reset clears both `x1` and `x31` back to `0` |

---

## 14. `data_mem.circ`
**Pins:** Inputs `CLK` (1b), `MemWrite` (1b: `0=read, 1=write`), `Addr[31:0]` (`@(120,260)`), `func3[2:0]`, `DataWrite[31:0]` | Output `mem_result[31:0]`
*(Execute rows sequentially in order; covers PDF Table 6.3 plus all 4 byte-lane offsets and both half-word offsets.)*

| Step | Op | `Addr` (Hex) | `DataWrite` | `MemWrite` | `func3` | `CLK` Action | Expected `mem_result` | Case Tested |
| :-: | :--- | :-: | :-: | :-: | :-: | :-: | :-: | :--- |
| 1 | `SW` | `0x00000014` | `0xDEADBEEF` | `1` | `010` | `0 -> 1` (↑) | `*` | PDF Table 6.3: Store word at `0x14..0x17` |
| 2 | `LW` | `0x00000014` | `0x00000000` | `0` | `010` | `0` | `0xDEADBEEF` | PDF Table 6.3: Load full word |
| 3 | `LB` | `0x00000014` | `0x00000000` | `0` | `000` | `0` | `0xFFFFFFEF` | PDF Table 6.3: Signed byte lane 0 (`0xEF`) |
| 4 | `LBU` | `0x00000014` | `0x00000000` | `0` | `100` | `0` | `0x000000EF` | PDF Table 6.3: Unsigned byte lane 0 (`0xEF`) |
| 5 | `LB` | `0x00000015` | `0x00000000` | `0` | `000` | `0` | `0xFFFFFFBE` | Signed byte lane 1 (`0xBE`) |
| 6 | `LB` | `0x00000016` | `0x00000000` | `0` | `000` | `0` | `0xFFFFFFAD` | Signed byte lane 2 (`0xAD`) |
| 7 | `LBU` | `0x00000017` | `0x00000000` | `0` | `100` | `0` | `0x000000DE` | Unsigned byte lane 3 (`0xDE`) |
| 8 | `LH` | `0x00000014` | `0x00000000` | `0` | `001` | `0` | `0xFFFFBEEF` | PDF Table 6.3: Signed lower half-word (`0xBEEF`) |
| 9 | `LHU` | `0x00000014` | `0x00000000` | `0` | `101` | `0` | `0x0000BEEF` | Unsigned lower half-word (`0xBEEF`) |
| 10 | `LH` | `0x00000016` | `0x00000000` | `0` | `001` | `0` | `0xFFFFDEAD` | Signed upper half-word (`0xDEAD`) |
| 11 | `LHU` | `0x00000016` | `0x00000000` | `0` | `101` | `0` | `0x0000DEAD` | Unsigned upper half-word (`0xDEAD`) |
| 12 | `SB` | `0x00000015` | `0x000000AA` | `1` | `000` | `0 -> 1` (↑) | `*` | PDF Table 6.3: Partial byte store to lane 1 |
| 13 | `LW` | `0x00000014` | `0x00000000` | `0` | `010` | `0` | `0xDEADAAEF` | PDF Table 6.3: Verify only byte lane 1 changed |
| 14 | `SH` | `0x00000016` | `0x00007F01` | `1` | `001` | `0 -> 1` (↑) | `*` | Store positive half-word to upper lanes 2 & 3 |
| 15 | `LH` | `0x00000016` | `0x00000000` | `0` | `001` | `0` | `0x00007F01` | Positive `LH` sign-extends with `0` (`MSB = 0`) |
| 16 | `LW` | `0x00000014` | `0x11223344` | `0` | `010` | `0 -> 1` (↑) | `0x7F01AAEF` | `MemWrite = 0` blocks write on rising clock edge |

---

## 15. `datapath.circ` (Top-Level Single-Cycle Smoke Check)
Once `datapath.circ` is wired with the pre-loaded `instruction_mem.circ` ROM (which begins with the PDF page 14 test program), pulse `RESET = 1 -> 0` and step `CLK` cycle-by-cycle to verify end-to-end integration:

| Cycle (Before ↑ `CLK`) | `PC` (Hex) | `Instruction` | Assembly Executed | State Committed After ↑ `CLK` |
| :-: | :-: | :-: | :--- | :--- |
| Reset | `0x00000000` | `0x00A00093` | *(Reset released)* | `PC = 0x00`, all `x1..x31 = 0` |
| 1 | `0x00000000` | `0x00A00093` | `addi x1, x0, 10` | `x1 = 0x0000000A` (`10`), `PC = 0x04` |
| 2 | `0x00000004` | `0x01400113` | `addi x2, x0, 20` | `x2 = 0x00000014` (`20`), `PC = 0x08` |
| 3 | `0x00000008` | `0x002081B3` | `add  x3, x1, x2` | `x3 = 0x0000001E` (`30`), `PC = 0x0C` |
| 4 | `0x0000000C` | `0x00302023` | `sw   x3, 0(x0)` | `DMEM[0x00] = 0x0000001E` (`30`), `PC = 0x10` |
| 5 | `0x00000010` | `0x00002203` | `lw   x4, 0(x0)` | `x4 = 0x0000001E` (`30`), `PC = 0x14` |
| 6 | `0x00000014` | `0x00418463` | `beq  x3, x4, +8` | Branch taken (`0x18` skipped!), `PC = 0x1C` |
| 7 | `0x0000001C` | `0x0080036F` | `jal  x6, +8` | `x6 = 0x00000020` (`PC + 4`), `PC = 0x24` (`0x20` skipped!) |
