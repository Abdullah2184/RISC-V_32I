`timescale 1ns/1ps

module tb_riscv_pipelined;
    reg clk, reset;
    wire [31:0] pc_out, instruction_out;

    riscv_pipelined #(.IMEM_WORDS(128), .DMEM_BYTES(256)) dut(
        .clk(clk), .reset(reset), .pc_out(pc_out), .instruction_out(instruction_out)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    integer cycle;
    integer idx;
    integer stall_count;
    integer flush_count;
    reg saw_phase1_checkpoint;
    reg saw_auipc_checkpoint;
    reg saw_no_false_stall_itype;
    reg saw_no_false_stall_utype;

    function [31:0] enc_i;
        input [11:0] imm;
        input [4:0] rs1;
        input [2:0] funct3;
        input [4:0] rd;
        input [6:0] opcode;
        begin enc_i = {imm, rs1, funct3, rd, opcode}; end
    endfunction

    function [31:0] enc_r;
        input [6:0] funct7;
        input [4:0] rs2, rs1;
        input [2:0] funct3;
        input [4:0] rd;
        begin enc_r = {funct7, rs2, rs1, funct3, rd, 7'b0110011}; end
    endfunction

    function [31:0] enc_s;
        input [11:0] imm;
        input [4:0] rs2, rs1;
        input [2:0] funct3;
        begin enc_s = {imm[11:5], rs2, rs1, funct3, imm[4:0], 7'b0100011}; end
    endfunction

    function [31:0] enc_b;
        input [12:0] imm;
        input [4:0] rs2, rs1;
        input [2:0] funct3;
        begin enc_b = {imm[12], imm[10:5], rs2, rs1, funct3, imm[4:1], imm[11], 7'b1100011}; end
    endfunction

    function [31:0] enc_u;
        input [19:0] imm;
        input [4:0] rd;
        input [6:0] opcode;
        begin enc_u = {imm, rd, opcode}; end
    endfunction

    function [31:0] enc_j;
        input [20:0] imm;
        input [4:0] rd;
        begin enc_j = {imm[20], imm[10:1], imm[11], imm[19:12], rd, 7'b1101111}; end
    endfunction

    task check_reg;
        input [4:0] index;
        input [31:0] expected;
        begin
            if (dut.rf.regs[index] !== expected)
                $fatal(1, "x%0d expected %h, got %h", index, expected, dut.rf.regs[index]);
        end
    endtask

    task clear_memories;
        begin
            for (idx = 0; idx < 128; idx = idx + 1)
                dut.imem.mem[idx] = 32'h00000013; // NOP
            for (idx = 0; idx < 256; idx = idx + 1)
                dut.dmem.mem[idx] = 8'd0;
        end
    endtask

    initial begin
        #1; // Allow instruction_mem initialisation to finish before loading test programs.

        // =====================================================================
        // SUITE 1: Unmodified Single-Cycle Full-ISA Regression (All 37 RV32I Ops)
        // Verifies arbitrary RV32I code (without manual NOPs) retires with
        // identical register and memory state on the 5-stage pipeline.
        // =====================================================================
        clear_memories();

        dut.imem.mem[0]  = 32'h00500093; // addi x1,x0,5
        dut.imem.mem[1]  = 32'h00700113; // addi x2,x0,7
        dut.imem.mem[2]  = 32'h002081B3; // add  x3,x1,x2
        dut.imem.mem[3]  = 32'h00302023; // sw   x3,0(x0)
        dut.imem.mem[4]  = 32'h00002203; // lw   x4,0(x0)
        dut.imem.mem[5]  = 32'h00418463; // beq  x3,x4,+8
        dut.imem.mem[6]  = 32'h06300293; // addi x5,x0,99 (flushed)
        dut.imem.mem[7]  = 32'h02A00293; // addi x5,x0,42
        dut.imem.mem[8]  = 32'h0080036F; // jal  x6,+8
        dut.imem.mem[9]  = 32'h06300393; // addi x7,x0,99 (flushed)
        dut.imem.mem[10] = 32'h00B00393; // addi x7,x0,11
        dut.imem.mem[11] = 32'h03400493; // addi x9,x0,52
        dut.imem.mem[12] = 32'h00048467; // jalr x8,0(x9)
        dut.imem.mem[13] = 32'h04D00513; // addi x10,x0,77
        dut.imem.mem[14] = 32'h00000013; // nop

        dut.imem.mem[15] = enc_i(12'hFFF, 0, 3'b000, 11, 7'b0010011); // addi x11,x0,-1
        dut.imem.mem[16] = enc_i(12'h001, 0, 3'b000, 12, 7'b0010011); // addi x12,x0,1
        dut.imem.mem[17] = enc_r(7'b0000000, 12, 11, 3'b010, 13);     // slt
        dut.imem.mem[18] = enc_r(7'b0000000, 12, 11, 3'b011, 14);     // sltu
        dut.imem.mem[19] = enc_r(7'b0000000, 12, 12, 3'b001, 15);     // sll
        dut.imem.mem[20] = enc_r(7'b0000000, 12, 11, 3'b101, 16);     // srl
        dut.imem.mem[21] = enc_r(7'b0100000, 12, 11, 3'b101, 17);     // sra
        dut.imem.mem[22] = enc_r(7'b0000000, 12, 11, 3'b100, 18);     // xor
        dut.imem.mem[23] = enc_r(7'b0000000, 12, 11, 3'b110, 19);     // or
        dut.imem.mem[24] = enc_r(7'b0000000, 12, 11, 3'b111, 20);     // and
        dut.imem.mem[25] = enc_r(7'b0100000, 11, 12, 3'b000, 21);     // sub
        dut.imem.mem[26] = enc_i(12'h000, 11, 3'b010, 22, 7'b0010011); // slti
        dut.imem.mem[27] = enc_i(12'h001, 11, 3'b011, 23, 7'b0010011); // sltiu
        dut.imem.mem[28] = enc_i(12'h01F, 12, 3'b001, 24, 7'b0010011); // slli
        dut.imem.mem[29] = enc_i(12'h01F, 11, 3'b101, 25, 7'b0010011); // srli
        dut.imem.mem[30] = enc_i(12'h401, 11, 3'b101, 26, 7'b0010011); // srai
        dut.imem.mem[31] = enc_b(13'd8, 12, 11, 3'b001);              // bne taken
        dut.imem.mem[32] = enc_i(12'd99, 0, 3'b000, 27, 7'b0010011);  // flushed
        dut.imem.mem[33] = enc_i(12'd42, 0, 3'b000, 27, 7'b0010011);
        dut.imem.mem[34] = enc_b(13'd8, 12, 11, 3'b100);              // blt taken
        dut.imem.mem[35] = enc_i(12'd99, 0, 3'b000, 28, 7'b0010011);  // flushed
        dut.imem.mem[36] = enc_b(13'd8, 12, 11, 3'b110);              // bltu not taken
        dut.imem.mem[37] = enc_i(12'd77, 0, 3'b000, 29, 7'b0010011);
        dut.imem.mem[38] = enc_b(13'd8, 12, 11, 3'b101);              // bge not taken
        dut.imem.mem[39] = enc_i(12'd88, 0, 3'b000, 30, 7'b0010011);
        dut.imem.mem[40] = enc_b(13'd8, 12, 11, 3'b111);              // bgeu taken
        dut.imem.mem[41] = enc_i(12'd99, 0, 3'b000, 30, 7'b0010011);  // flushed
        dut.imem.mem[42] = enc_u(20'h80000, 31, 7'b0110111);          // lui
        dut.imem.mem[43] = enc_u(20'h00000, 5, 7'b0010111);           // auipc
        dut.imem.mem[44] = enc_s(12'd8, 11, 0, 3'b000);               // sb
        dut.imem.mem[45] = enc_s(12'd10, 11, 0, 3'b001);              // sh
        dut.imem.mem[46] = enc_i(12'd8, 0, 3'b000, 6, 7'b0000011);    // lb
        dut.imem.mem[47] = enc_i(12'd8, 0, 3'b100, 7, 7'b0000011);    // lbu
        dut.imem.mem[48] = enc_i(12'd10, 0, 3'b001, 8, 7'b0000011);   // lh
        dut.imem.mem[49] = enc_i(12'd10, 0, 3'b101, 9, 7'b0000011);   // lhu
        dut.imem.mem[50] = enc_s(12'd13, 3, 0, 3'b010);               // misaligned sw
        dut.imem.mem[51] = enc_i(12'd13, 0, 3'b010, 10, 7'b0000011);  // misaligned lw
        dut.imem.mem[52] = enc_i(12'hFFE, 0, 3'b000, 28, 7'b0010011); // x28 = -2
        dut.imem.mem[53] = enc_s(12'd0, 3, 28, 3'b010);               // out-of-range sw
        dut.imem.mem[54] = enc_i(12'd0, 28, 3'b010, 6, 7'b0000011);   // out-of-range lw
        dut.imem.mem[55] = enc_i(12'h0F0, 11, 3'b100, 1, 7'b0010011); // xori
        dut.imem.mem[56] = enc_i(12'h155, 0, 3'b110, 2, 7'b0010011);  // ori
        dut.imem.mem[57] = enc_i(12'h055, 2, 3'b111, 3, 7'b0010011);  // andi
        dut.imem.mem[58] = enc_i(12'h7FF, 0, 3'b000, 4, 7'b0010011);  // max +ve I imm
        dut.imem.mem[59] = enc_i(12'h800, 0, 3'b000, 5, 7'b0010011);  // min -ve I imm
        dut.imem.mem[60] = 32'h0000006F;                              // jal x0,0

        saw_phase1_checkpoint = 1'b0;
        saw_auipc_checkpoint  = 1'b0;

        reset = 1;
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 0;

        for (cycle = 0; cycle < 95; cycle = cycle + 1) begin
            @(posedge clk);
            #1;
            if (!saw_phase1_checkpoint && (dut.rf.regs[10] === 32'd77)) begin
                saw_phase1_checkpoint = 1'b1;
                check_reg(1, 32'd5);
                check_reg(2, 32'd7);
                check_reg(3, 32'd12);
                check_reg(4, 32'd12);
                check_reg(5, 32'd42);
                check_reg(6, 32'd36);
                check_reg(7, 32'd11);
                check_reg(8, 32'd52);
                check_reg(10, 32'd77);
            end
            if (!saw_auipc_checkpoint && (dut.rf.regs[5] === 32'd172)) begin
                saw_auipc_checkpoint = 1'b1;
                check_reg(5, 32'd172);
            end
        end

        if (!saw_phase1_checkpoint)
            $fatal(1, "Suite 1 failed: Phase 1 checkpoint never retired");
        if (!saw_auipc_checkpoint)
            $fatal(1, "Suite 1 failed: AUIPC x5=172 checkpoint never retired");
        if (dut.dmem.mem[0] !== 8'h0C)
            $fatal(1, "Suite 1 failed: Memory byte 0 expected 0C, got %h", dut.dmem.mem[0]);
        if ((pc_out !== 32'h000000F0) || (instruction_out !== 32'h0000006F))
            $fatal(1, "Suite 1 failed: top-level pc_out/instruction_out mismatch at halt (%h / %h)",
                   pc_out, instruction_out);

        check_reg(13, 32'd1);
        check_reg(14, 32'd0);
        check_reg(15, 32'd2);
        check_reg(16, 32'h7FFFFFFF);
        check_reg(17, 32'hFFFFFFFF);
        check_reg(18, 32'hFFFFFFFE);
        check_reg(19, 32'hFFFFFFFF);
        check_reg(20, 32'd1);
        check_reg(21, 32'd2);
        check_reg(22, 32'd1);
        check_reg(23, 32'd0);
        check_reg(24, 32'h80000000);
        check_reg(25, 32'd1);
        check_reg(26, 32'hFFFFFFFF);
        check_reg(27, 32'd42);
        check_reg(29, 32'd77);
        check_reg(30, 32'd88);
        check_reg(31, 32'h80000000);
        check_reg(28, 32'hFFFFFFFE);
        check_reg(6,  32'd0);
        check_reg(7,  32'd255);
        check_reg(8,  32'hFFFFFFFF);
        check_reg(9,  32'h0000FFFF);
        check_reg(10, 32'd12);
        check_reg(1,  32'hFFFFFF0F);
        check_reg(2,  32'h00000155);
        check_reg(3,  32'h00000055);
        check_reg(4,  32'h000007FF);
        check_reg(5,  32'hFFFFF800);
        if ({dut.dmem.mem[16], dut.dmem.mem[15], dut.dmem.mem[14], dut.dmem.mem[13]} !== 32'd12)
            $fatal(1, "Suite 1 unaligned SW/LW bytes incorrect");

        $display("PASS Suite 1: Full RV32I ISA regression (all 37 ops + top-level ports)");

        // =====================================================================
        // SUITE 2: Data Forwarding, Load-Use Matrix & Exact Stall-Cycle Audit
        // Covers EX/MEM->EX, MEM/WB->EX, WB->ID (rs1 & rs2), double-write
        // priority, x0 immunity, dual-operand store forwarding, load-use into
        // ALU rs1/rs2, store rs2, and pointer-chase load rs1, plus false-stall
        // immunity on I-type [24:20] and U-type [19:15] with exact stall count.
        // =====================================================================
        clear_memories();

        dut.imem.mem[0]  = enc_i(12'd10, 0,  3'b000, 1,  7'b0010011); // addi x1, x0, 10
        dut.imem.mem[1]  = enc_i(12'd20, 1,  3'b000, 1,  7'b0010011); // addi x1, x1, 20   -> 30 (EX/MEM->EX rs1)
        dut.imem.mem[2]  = enc_i(12'd5,  0,  3'b000, 2,  7'b0010011); // addi x2, x0, 5    -> 5
        dut.imem.mem[3]  = enc_r(7'b0000000, 2, 1, 3'b000, 3);        // add  x3, x1, x2   -> 35 (MEM/WB rs1, EX/MEM rs2)
        dut.imem.mem[4]  = 32'h00000013;                              // nop
        dut.imem.mem[5]  = enc_r(7'b0000000, 3, 1, 3'b000, 4);        // add  x4, x1, x3   -> 65 (MEM/WB rs2)
        dut.imem.mem[6]  = enc_r(7'b0000000, 3, 0, 3'b000, 5);        // add  x5, x0, x3   -> 35 (WB->ID bypass rs2)
        dut.imem.mem[7]  = 32'h00000013;                              // nop
        dut.imem.mem[8]  = enc_r(7'b0000000, 0, 4, 3'b000, 19);       // add  x19, x4, x0  -> 65 (WB->ID bypass rs1)
        // Double-write priority (EX/MEM must beat MEM/WB on both rs1 & rs2):
        dut.imem.mem[9]  = enc_i(12'd11, 0,  3'b000, 6,  7'b0010011); // addi x6, x0, 11
        dut.imem.mem[10] = enc_i(12'd22, 0,  3'b000, 6,  7'b0010011); // addi x6, x0, 22
        dut.imem.mem[11] = enc_r(7'b0000000, 6, 6, 3'b000, 7);        // add  x7, x6, x6   -> 44
        // x0 hazard immunity (EX/MEM and MEM/WB writes to x0 must never forward):
        dut.imem.mem[12] = enc_i(12'd99, 0,  3'b000, 0,  7'b0010011); // addi x0, x0, 99
        dut.imem.mem[13] = enc_r(7'b0000000, 1, 0, 3'b000, 8);        // add  x8, x0, x1   -> 30 (EX/MEM x0 rs1)
        dut.imem.mem[14] = enc_r(7'b0000000, 0, 1, 3'b000, 20);       // add  x20, x1, x0  -> 30 (MEM/WB x0 rs2)
        // Dual-forwarded in-bounds Store (rs1 base from MEM/WB, rs2 data from EX/MEM):
        dut.imem.mem[15] = enc_i(12'd28, 0,  3'b000, 21, 7'b0010011); // addi x21, x0, 28
        dut.imem.mem[16] = enc_i(12'd44, 0,  3'b000, 22, 7'b0010011); // addi x22, x0, 44
        dut.imem.mem[17] = enc_s(12'd4,  22, 21, 3'b010);             // sw   x22, 4(x21)  -> DMEM[32]=44
        // Load-use #1 -> ALU rs1:
        dut.imem.mem[18] = enc_i(12'd32, 0,  3'b010, 9,  7'b0000011); // lw   x9, 32(x0)   -> 44
        dut.imem.mem[19] = enc_r(7'b0000000, 2, 9, 3'b000, 10);       // add  x10, x9, x2  -> 49 (Stall #1)
        // Load-use #2 -> ALU rs2:
        dut.imem.mem[20] = enc_i(12'd32, 0,  3'b010, 11, 7'b0000011); // lw   x11, 32(x0)  -> 44
        dut.imem.mem[21] = enc_r(7'b0000000, 11, 2, 3'b000, 12);      // add  x12, x2, x11 -> 49 (Stall #2)
        // Load-use #3 -> Store rs2:
        dut.imem.mem[22] = enc_i(12'd32, 0,  3'b010, 13, 7'b0000011); // lw   x13, 32(x0)  -> 44
        dut.imem.mem[23] = enc_s(12'd36, 13, 0, 3'b010);              // sw   x13, 36(x0)  -> DMEM[36]=44 (Stall #3)
        // Load-use #4 -> Pointer-chase Load rs1 base address:
        dut.imem.mem[24] = enc_i(12'd36, 0,  3'b000, 23, 7'b0010011); // addi x23, x0, 36
        dut.imem.mem[25] = enc_s(12'd48, 23, 0, 3'b010);              // sw   x23, 48(x0)  -> DMEM[48]=36
        dut.imem.mem[26] = enc_i(12'd48, 0,  3'b010, 14, 7'b0000011); // lw   x14, 48(x0)  -> 36
        dut.imem.mem[27] = enc_i(12'd0,  14, 3'b010, 15, 7'b0000011); // lw   x15, 0(x14)  -> DMEM[36]=44 (Stall #4)
        // False Load-Use Stall #1 (I-type inst[24:20] == 16 == rd_ex):
        dut.imem.mem[28] = enc_i(12'd36, 0,  3'b010, 16, 7'b0000011); // lw   x16, 36(x0)  -> 44
        dut.imem.mem[29] = enc_i(12'd16, 0,  3'b000, 17, 7'b0010011); // addi x17, x0, 16  -> 0 stalls!
        // False Load-Use Stall #2 (U-type LUI inst[19:15] == 18 == rd_ex):
        dut.imem.mem[30] = enc_i(12'd36, 0,  3'b010, 18, 7'b0000011); // lw   x18, 36(x0)  -> 44
        dut.imem.mem[31] = enc_u(20'h00090, 24, 7'b0110111);          // lui  x24, 0x00090 -> inst[19:15]=18, 0 stalls!
        dut.imem.mem[32] = enc_j(21'd0,  0);                          // jal  x0, 0

        saw_no_false_stall_itype = 1'b0;
        saw_no_false_stall_utype = 1'b0;
        stall_count = 0;

        reset = 1;
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 0;

        for (cycle = 0; cycle < 60; cycle = cycle + 1) begin
            #1; // Sample combinational hazard outputs during active clock phase
            if (dut.stall_if_id === 1'b1)
                stall_count = stall_count + 1;
            if ((dut.pc_id === 32'd116) && (dut.rd_ex === 5'd16)) begin
                if (dut.stall_if_id !== 1'b0)
                    $fatal(1, "Suite 2 failed: false stall on I-type immediate [24:20]");
                saw_no_false_stall_itype = 1'b1;
            end
            if ((dut.pc_id === 32'd124) && (dut.rd_ex === 5'd18)) begin
                if (dut.stall_if_id !== 1'b0)
                    $fatal(1, "Suite 2 failed: false stall on LUI immediate [19:15]");
                saw_no_false_stall_utype = 1'b1;
            end
            @(posedge clk);
        end
        #1;

        if (!saw_no_false_stall_itype || !saw_no_false_stall_utype)
            $fatal(1, "Suite 2 failed: false-stall observation windows not hit");
        if (stall_count !== 4)
            $fatal(1, "Suite 2 failed: expected exactly 4 load-use stall cycles, got %0d", stall_count);

        check_reg(0,  32'd0);
        check_reg(1,  32'd30);
        check_reg(2,  32'd5);
        check_reg(3,  32'd35);
        check_reg(4,  32'd65);
        check_reg(5,  32'd35);
        check_reg(19, 32'd65);
        check_reg(6,  32'd22);
        check_reg(7,  32'd44);
        check_reg(8,  32'd30);
        check_reg(20, 32'd30);
        check_reg(9,  32'd44);
        check_reg(10, 32'd49);
        check_reg(11, 32'd44);
        check_reg(12, 32'd49);
        check_reg(13, 32'd44);
        check_reg(14, 32'd36);
        check_reg(15, 32'd44);
        check_reg(16, 32'd44);
        check_reg(17, 32'd16);
        check_reg(18, 32'd44);
        check_reg(24, 32'h00090000);
        if ({dut.dmem.mem[35], dut.dmem.mem[34], dut.dmem.mem[33], dut.dmem.mem[32]} !== 32'd44)
            $fatal(1, "Suite 2 failed: dual-forwarded SW DMEM[32] expected 44");
        if ({dut.dmem.mem[39], dut.dmem.mem[38], dut.dmem.mem[37], dut.dmem.mem[36]} !== 32'd44)
            $fatal(1, "Suite 2 failed: load-to-store SW DMEM[36] expected 44");

        $display("PASS Suite 2: Data forwarding, load-use matrix, false-stall immunity & exact 4-stall count");

        // =====================================================================
        // SUITE 3: Control Hazards, EX/MEM Branch Forwarding, Backward Loop,
        //          JALR (rd == rs1 + odd LSB), Load-Use -> JALR & Wrong-Path JAL
        // =====================================================================
        clear_memories();

        // EX/MEM->EX (rs1) and MEM/WB->EX (rs2) directly into branch_unit:
        dut.imem.mem[0]  = enc_i(12'd25, 0,  3'b000, 1,  7'b0010011); // PC=0:   addi x1, x0, 25
        dut.imem.mem[1]  = enc_i(12'd25, 0,  3'b000, 2,  7'b0010011); // PC=4:   addi x2, x0, 25
        dut.imem.mem[2]  = enc_b(13'd12, 1,  2,  3'b000);             // PC=8:   beq  x2, x1, +12 -> PC=20 (word 5)
        dut.imem.mem[3]  = enc_j(21'd40, 20);                         // PC=12:  wrong-path JAL (must NOT redirect or write x20!)
        dut.imem.mem[4]  = enc_s(12'd60, 1,  0,  3'b010);             // PC=16:  wrong-path SW  (DMEM[60] must stay 0!)
        // Back-to-back not-taken branch followed immediately by taken branch:
        dut.imem.mem[5]  = enc_b(13'd12, 1,  2,  3'b001);             // PC=20:  bne  x2, x1, +12 (not taken)
        dut.imem.mem[6]  = enc_b(13'd8,  2,  1,  3'b000);             // PC=24:  beq  x1, x2, +8  -> PC=32 (word 8)
        dut.imem.mem[7]  = enc_i(12'd77, 0,  3'b000, 20, 7'b0010011); // PC=28:  wrong-path (flushed)
        // Backward countdown loop (negative B-type offset -8; EX/MEM->EX into BNE each iteration):
        dut.imem.mem[8]  = enc_i(12'd3,  0,  3'b000, 3,  7'b0010011); // PC=32:  addi x3, x0, 3
        dut.imem.mem[9]  = enc_i(12'd0,  0,  3'b000, 4,  7'b0010011); // PC=36:  addi x4, x0, 0
        dut.imem.mem[10] = enc_r(7'b0000000, 3, 4, 3'b000, 4);        // PC=40:  add  x4, x4, x3  (3 + 2 + 1 = 6)
        dut.imem.mem[11] = enc_i(12'hFFF, 3, 3'b000, 3,  7'b0010011); // PC=44:  addi x3, x3, -1
        dut.imem.mem[12] = enc_b(13'h1FF8, 0, 3, 3'b001);             // PC=48:  bne  x3, x0, -8  -> PC=40 (taken twice)
        // JALR with rd == rs1 + EX/MEM->EX + odd target LSB clearing (65 -> 64) + WB->ID link read:
        dut.imem.mem[13] = enc_i(12'd65, 0,  3'b000, 5,  7'b0010011); // PC=52:  addi x5, x0, 65
        dut.imem.mem[14] = enc_i(12'd0,  5,  3'b000, 5,  7'b1100111); // PC=56:  jalr x5, 0(x5)   -> x5=60, PC=64 (word 16)
        dut.imem.mem[15] = enc_i(12'd55, 0,  3'b000, 20, 7'b0010011); // PC=60:  wrong-path (flushed)
        dut.imem.mem[16] = enc_i(12'd4,  5,  3'b000, 6,  7'b0010011); // PC=64:  addi x6, x5, 4   -> 64 (WB->ID link bypass)
        // JAL + WB->ID link read at target:
        dut.imem.mem[17] = enc_j(21'd8,  7);                          // PC=68:  jal  x7, +8      -> x7=72, PC=76 (word 19)
        dut.imem.mem[18] = enc_i(12'd44, 0,  3'b000, 20, 7'b0010011); // PC=72:  wrong-path (flushed)
        dut.imem.mem[19] = enc_i(12'd8,  7,  3'b000, 8,  7'b0010011); // PC=76:  addi x8, x7, 8   -> 80
        // Load-use -> JALR (stack return pattern):
        dut.imem.mem[20] = enc_i(12'd100, 0, 3'b000, 11, 7'b0010011); // PC=80:  addi x11, x0, 100
        dut.imem.mem[21] = enc_s(12'd64, 11, 0,  3'b010);             // PC=84:  sw   x11, 64(x0)
        dut.imem.mem[22] = enc_i(12'd64, 0,  3'b010, 9,  7'b0000011); // PC=88:  lw   x9, 64(x0)  -> 100
        dut.imem.mem[23] = enc_i(12'd0,  9,  3'b000, 10, 7'b1100111); // PC=92:  jalr x10, 0(x9)  -> 1 stall, x10=96, PC=100
        dut.imem.mem[24] = enc_i(12'd33, 0,  3'b000, 20, 7'b0010011); // PC=96:  wrong-path (flushed)
        dut.imem.mem[25] = enc_i(12'd4,  10, 3'b000, 12, 7'b0010011); // PC=100: addi x12, x10, 4 -> 100
        dut.imem.mem[26] = enc_j(21'd0,  0);                          // PC=104: jal  x0, 0       (halt)

        stall_count = 0;
        flush_count = 0;

        reset = 1;
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 0;

        for (cycle = 0; cycle < 65; cycle = cycle + 1) begin
            #1;
            if (dut.stall_if_id === 1'b1)
                stall_count = stall_count + 1;
            // Count control redirects before reaching the final halt loop at PC=104
            if ((dut.flush_if_id === 1'b1) && (dut.pc_ex !== 32'd104))
                flush_count = flush_count + 1;
            @(posedge clk);
        end
        #1;

        if (stall_count !== 1)
            $fatal(1, "Suite 3 failed: expected 1 load-use stall (LW->JALR), got %0d", stall_count);
        // Expected redirects before halt: BEQ(PC=8), BEQ(PC=24), 2x loop BNE(PC=48), JALR(PC=56), JAL(PC=68), JALR(PC=92) = 7
        if (flush_count !== 7)
            $fatal(1, "Suite 3 failed: expected 7 taken control redirects, got %0d", flush_count);

        check_reg(1,  32'd25);
        check_reg(2,  32'd25);
        check_reg(3,  32'd0);
        check_reg(4,  32'd6);
        check_reg(5,  32'd60);
        check_reg(6,  32'd64);
        check_reg(7,  32'd72);
        check_reg(8,  32'd80);
        check_reg(9,  32'd100);
        check_reg(10, 32'd96);
        check_reg(11, 32'd100);
        check_reg(12, 32'd100);
        check_reg(20, 32'd0); // Proves wrong-path JAL and ADDI writes were all flushed
        if ({dut.dmem.mem[63], dut.dmem.mem[62], dut.dmem.mem[61], dut.dmem.mem[60]} !== 32'd0)
            $fatal(1, "Suite 3 failed: wrong-path SW corrupted DMEM[60]");

        $display("PASS Suite 3: Branch forwarding, backward loop, JALR rd==rs1, LW->JALR & wrong-path JAL flush");

        // =====================================================================
        // SUITE 4: Out-of-Range PC NOP Fetch & Mid-Flight Synchronous Reset
        // =====================================================================
        clear_memories();

        // 4A: Jump past IMEM_WORDS (128 words = 512 bytes) to PC=1024 and verify NOP fetch
        dut.imem.mem[0] = enc_i(12'd1024, 0, 3'b000, 1, 7'b0010011); // addi x1, x0, 1024
        dut.imem.mem[1] = enc_i(12'd0,    1, 3'b000, 2, 7'b1100111); // jalr x2, 0(x1) -> PC=1024

        reset = 1;
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 0;

        repeat (6) @(posedge clk);
        #1;
        if ((pc_out < 32'd1024) || (instruction_out !== 32'h00000013))
            $fatal(1, "Suite 4A failed: out-of-range PC (%h) did not return NOP (%h)", pc_out, instruction_out);
        check_reg(2, 32'd8);

        // 4B: Fill all 5 stages with armed WB register write and armed MEM store, then assert reset
        clear_memories();
        dut.imem.mem[0] = enc_i(12'd77, 0, 3'b000, 5, 7'b0010011); // addi x5, x0, 77
        dut.imem.mem[1] = enc_s(12'd80, 5, 0, 3'b010);             // sw   x5, 80(x0)
        dut.imem.mem[2] = enc_i(12'd88, 0, 3'b000, 6, 7'b0010011); // addi x6, x0, 88
        dut.imem.mem[3] = enc_i(12'd99, 0, 3'b000, 7, 7'b0010011); // addi x7, x0, 99

        reset = 1;
        @(posedge clk);
        @(negedge clk);
        reset = 0;

        // Advance 4 rising edges so addi x5 is in WB (reg_wen_wb=1) and sw is in MEM (mem_rw_mem=1)
        repeat (4) @(posedge clk);
        #1;
        if ((dut.reg_wen_wb !== 1'b1) || (dut.mem_rw_mem !== 1'b1))
            $fatal(1, "Suite 4B setup failed: expected active WB write and MEM store in flight");

        // Assert synchronous reset before the commit edge; neither x5 nor DMEM[80] may commit!
        @(negedge clk);
        reset = 1;
        @(posedge clk);
        #1;

        if (pc_out !== 32'd0)
            $fatal(1, "Suite 4B failed: PC did not reset to 0");
        if ((dut.reg_wen_ex !== 1'b0) || (dut.mem_rw_ex !== 1'b0) ||
            (dut.mem_rw_mem !== 1'b0) || (dut.reg_wen_wb !== 1'b0))
            $fatal(1, "Suite 4B failed: pipeline control registers not cleared on reset");
        if ({dut.dmem.mem[83], dut.dmem.mem[82], dut.dmem.mem[81], dut.dmem.mem[80]} !== 32'd0)
            $fatal(1, "Suite 4B failed: in-flight MEM store committed during synchronous reset");
        for (idx = 0; idx < 32; idx = idx + 1)
            check_reg(idx[4:0], 32'd0);

        $display("PASS Suite 4: Out-of-range PC NOP fetch & mid-flight synchronous reset recovery");
        $display("tb_riscv_pipelined: all 4 verification suites passed");
        $finish;
    end
endmodule
