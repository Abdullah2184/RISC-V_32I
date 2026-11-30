# RV32I Full Instruction Memory Test Program

This program exercises all **37 RV32I base instructions**—including negative immediates, sign/zero-extended loads, partial stores, all 6 branches (taken and not-taken), a backward loop, `JAL`, and an odd-target `JALR`. It halts cleanly at `PC = 0x000000D0` after **54 clock cycles**.

## How to Load into Logisim

1. Copy the `v2.0 raw` block below into a plain text file (for example, `rv32i_full_test.hex`).
2. Open `instruction_mem.circ`, right-click the **ROM** component, and select **Load Image...**.
3. Select your `.hex` file, save `instruction_mem.circ`, and reload `datapath.circ`.

```text
v2.0 raw
00f00093 ffc00113 06308013 0ff0c193 0051e213 03f27293 00409313 01c15393
40115413 00012493 00113513 002085b3 40208633 001126b3 00113733 009597b3
40915833 009158b3 00534933 005369b3 00537a33 abcd5ab7 789aea93 00001b17
01502823 01000b83 01004c03 01201c83 01205d03 001008a3 00601923 01002d83
00208463 00708463 001f8f93 00709463 00209463 001f8f93 0020c463 00114463
001f8f93 00115463 0070d463 001f8f93 00116463 0020e463 001f8f93 0020f463
00117463 001f8f93 00c00e6f 055f0f13 0000006f 00300f13 ffff0f13 fe0f1ee3
001e0ee7
```

---

## Instruction Breakdown & Expected Results

### 1. I-Type ALU & `x0` Immutability (`0x00`–`0x28`)

| PC | Hex | Assembly | Expected Result | What It Catches |
| :-: | :-: | :--- | :--- | :--- |
| `0x00` | `00f00093` | `addi x1, x0, 15` | `x1 = 0x0000000F` | Basic positive I-imm |
| `0x04` | `ffc00113` | `addi x2, x0, -4` | `x2 = 0xFFFFFFFC` | Negative I-imm sign-ext & `inst[30]=1` must not trigger `SUB` |
| `0x08` | `06308013` | `addi x0, x1, 99` | `x0 = 0x00000000` | `x0` stays hardwired to zero |
| `0x0C` | `0ff0c193` | `xori x3, x1, 0xFF` | `x3 = 0x000000F0` | Bitwise `XORI` |
| `0x10` | `0051e213` | `ori x4, x3, 0x5` | `x4 = 0x000000F5` | Bitwise `ORI` |
| `0x14` | `03f27293` | `andi x5, x4, 0x3F` | `x5 = 0x00000035` | Bitwise `ANDI` |
| `0x18` | `00409313` | `slli x6, x1, 4` | `x6 = 0x000000F0` | Logical left shift immediate |
| `0x1C` | `01c15393` | `srli x7, x2, 28` | `x7 = 0x0000000F` | Zero-fill logical right shift (`0xFFFFFFFC >> 28`) |
| `0x20` | `40115413` | `srai x8, x2, 1` | `x8 = 0xFFFFFFFE` | Sign-fill arithmetic right shift (`-4 >> 1 = -2`; needs `inst[30]`) |
| `0x24` | `00012493` | `slti x9, x2, 0` | `x9 = 0x00000001` | Signed less-than immediate (`-4 < 0`) |
| `0x28` | `00113513` | `sltiu x10, x2, 1` | `x10 = 0x00000000` | Unsigned less-than immediate (`0xFFFFFFFC < 1` is false) |

### 2. R-Type ALU (`0x2C`–`0x50`)

| PC | Hex | Assembly | Expected Result | What It Catches |
| :-: | :-: | :--- | :--- | :--- |
| `0x2C` | `002085b3` | `add x11, x1, x2` | `x11 = 0x0000000B` | Signed `15 + (-4) = 11` |
| `0x30` | `40208633` | `sub x12, x1, x2` | `x12 = 0x00000013` | `15 - (-4) = 19` (verifies `sub_en` and `inst[30]`) |
| `0x34` | `001126b3` | `slt x13, x2, x1` | `x13 = 0x00000001` | Signed `-4 < 15` |
| `0x38` | `00113733` | `sltu x14, x2, x1` | `x14 = 0x00000000` | Unsigned `0xFFFFFFFC < 15` is false |
| `0x3C` | `009597b3` | `sll x15, x11, x9` | `x15 = 0x00000016` | `11 << 1 = 22` |
| `0x40` | `40915833` | `sra x16, x2, x9` | `x16 = 0xFFFFFFFE` | Signed `-4 >> 1 = -2` |
| `0x44` | `009158b3` | `srl x17, x2, x9` | `x17 = 0x7FFFFFFE` | Unsigned `0xFFFFFFFC >> 1` (MSB becomes `0`) |
| `0x48` | `00534933` | `xor x18, x6, x5` | `x18 = 0x000000C5` | `0xF0 ^ 0x35` |
| `0x4C` | `005369b3` | `or x19, x6, x5` | `x19 = 0x000000F5` | `0xF0 \| 0x35` |
| `0x50` | `00537a33` | `and x20, x6, x5` | `x20 = 0x00000030` | `0xF0 & 0x35` |

### 3. U-Type & Data Memory (`0x54`–`0x7C`)

| PC | Hex | Assembly | Expected Result | What It Catches |
| :-: | :-: | :--- | :--- | :--- |
| `0x54` | `abcd5ab7` | `lui x21, 0xABCD5` | `x21 = 0xABCD5000` | U-imm upper 20-bit shift & ALU `BSEL` |
| `0x58` | `789aea93` | `ori x21, x21, 0x789` | `x21 = 0xABCD5789` | Builds mixed-sign test word |
| `0x5C` | `00001b17` | `auipc x22, 0x1` | `x22 = 0x0000105C` | `PC (0x5C) + 0x1000` (`Asel = PC`) |
| `0x60` | `01502823` | `sw x21, 16(x0)` | `DMEM[0x10..0x13] = 0xABCD5789` | Full 4-lane word store |
| `0x64` | `01000b83` | `lb x23, 16(x0)` | `x23 = 0xFFFFFF89` | Signed byte lane 0 (`0x89` sign-extended) |
| `0x68` | `01004c03` | `lbu x24, 16(x0)` | `x24 = 0x00000089` | Unsigned byte lane 0 (zero-extended) |
| `0x6C` | `01201c83` | `lh x25, 18(x0)` | `x25 = 0xFFFFABCD` | Signed upper halfword (`offset_t[1] = 1`) |
| `0x70` | `01205d03` | `lhu x26, 18(x0)` | `x26 = 0x0000ABCD` | Unsigned upper halfword |
| `0x74` | `001008a3` | `sb x1, 17(x0)` | `DMEM[0x11] = 0x0F` | Partial byte store to lane 1 only |
| `0x78` | `00601923` | `sh x6, 18(x0)` | `DMEM[0x12..0x13] = 0x00F0` | Partial halfword store to lanes 2–3 |
| `0x7C` | `01002d83` | `lw x27, 16(x0)` | `x27 = 0x00F00F89` | Confirms `SW` + `SB` + `SH` + `LW` intact |

### 4. All 6 Branches, Backward Loop, `JAL` & `JALR` (`0x80`–`0xE0`)

Each branch pair tests **not-taken** followed by **taken**, with a trap (`addi x31, x31, 1`) directly after the pair. If a not-taken branch wrongly jumps, or a taken branch fails to jump, `x31` increments.

| PC | Hex | Assembly | Expected Flow / Result |
| :-: | :-: | :--- | :--- |
| `0x80` | `00208463` | `beq x1, x2, +8` | Not taken (`15 != -4`) $\rightarrow$ `0x84` |
| `0x84` | `00708463` | `beq x1, x7, +8` | Taken (`15 == 15`) $\rightarrow$ `0x8C` (skips trap `0x88`) |
| `0x88` | `001f8f93` | `addi x31, x31, 1` | Trap (skipped) |
| `0x8C` | `00709463` | `bne x1, x7, +8` | Not taken (`15 == 15`) $\rightarrow$ `0x90` |
| `0x90` | `00209463` | `bne x1, x2, +8` | Taken (`15 != -4`) $\rightarrow$ `0x98` (skips trap `0x94`) |
| `0x94` | `001f8f93` | `addi x31, x31, 1` | Trap (skipped) |
| `0x98` | `0020c463` | `blt x1, x2, +8` | Not taken (`15 < -4` false) $\rightarrow$ `0x9C` |
| `0x9C` | `00114463` | `blt x2, x1, +8` | Taken (`-4 < 15` signed) $\rightarrow$ `0xA4` (skips trap `0xA0`) |
| `0xA0` | `001f8f93` | `addi x31, x31, 1` | Trap (skipped) |
| `0xA4` | `00115463` | `bge x2, x1, +8` | Not taken (`-4 >= 15` false) $\rightarrow$ `0xA8` |
| `0xA8` | `0070d463` | `bge x1, x7, +8` | Taken (`15 >= 15`) $\rightarrow$ `0xB0` (skips trap `0xAC`) |
| `0xAC` | `001f8f93` | `addi x31, x31, 1` | Trap (skipped) |
| `0xB0` | `00116463` | `bltu x2, x1, +8` | Not taken (`0xFFFFFFFC <_u 15` false; tests `BrUn`) $\rightarrow$ `0xB4` |
| `0xB4` | `0020e463` | `bltu x1, x2, +8` | Taken (`15 <_u 0xFFFFFFFC`) $\rightarrow$ `0xBC` (skips trap `0xB8`) |
| `0xB8` | `001f8f93` | `addi x31, x31, 1` | Trap (skipped) |
| `0xBC` | `0020f463` | `bgeu x1, x2, +8` | Not taken (`15 >=_u 0xFFFFFFFC` false) $\rightarrow$ `0xC0` |
| `0xC0` | `00117463` | `bgeu x2, x1, +8` | Taken (`0xFFFFFFFC >=_u 15`) $\rightarrow$ `0xC8` (skips trap `0xC4`) |
| `0xC4` | `001f8f93` | `addi x31, x31, 1` | Trap (skipped) |
| `0xC8` | `00c00e6f` | `jal x28, +12` | `x28 = 0x000000CC`, jumps to `0xD4` |
| `0xCC` | `055f0f13` | `addi x30, x30, 0x55` | Runs after `JALR` returns: `x30 = 0 + 0x55 = 0x00000055` |
| `0xD0` | `0000006f` | `jal x0, 0` | Halt loop (`PC` stays at `0x000000D0`) |
| `0xD4` | `00300f13` | `addi x30, x0, 3` | Subroutine start: `x30 = 3` |
| `0xD8` | `ffff0f13` | `addi x30, x30, -1` | Loop body: decrements `x30` (`3 -> 2 -> 1 -> 0`) |
| `0xDC` | `fe0f1ee3` | `bne x30, x0, -4` | Backward branch (`-4` B-imm) to `0xD8` until `x30 == 0` |
| `0xE0` | `001e0ee7` | `jalr x29, 1(x28)` | `x29 = 0x000000E4`, jumps to `(0xCC + 1) & ~1 = 0xCC` |

---

## Final Register Verification (at `PC = 0x000000D0`)

Once `PC` stops advancing at `0x000000D0`, open `register_file` via **View main** and confirm these sentinel registers:

* **`x31 = 0x00000000`**: All 12 branch checks passed (zero traps hit).
* **`x30 = 0x00000055`**: Backward loop counted down to `0` and `JALR` returned cleanly to `0xCC`.
* **`x28 = 0x000000CC`** & **`x29 = 0x000000E4`**: `JAL` and `JALR` link addresses (`PC + 4`) wrote back properly.
* **`x27 = 0x00F00F89`**: `SW`, `SB`, `SH`, and `LW` all hit the right byte lanes.
* **`x22 = 0x0000105C`**: `AUIPC` added `PC` and U-immediate properly.
* **`x12 = 0x00000013`**, **`x8 = 0xFFFFFFFE`**, **`x16 = 0xFFFFFFFE`**: `SUB`, `SRAI`, and `SRA` decoded `inst[30]` cleanly.