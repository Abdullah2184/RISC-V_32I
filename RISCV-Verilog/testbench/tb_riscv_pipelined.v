`timescale 1ns/1ps

module tb_riscv_pipelined;
    reg clk, reset;
    wire [31:0] pc_out, instruction_out;

    riscv_pipelined #(.IMEM_WORDS(64), .DMEM_BYTES(256)) dut(
        .clk(clk), .reset(reset), .pc_out(pc_out), .instruction_out(instruction_out)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    integer cycle;
    integer idx;
    reg saw_phase1_checkpoint;
    reg saw_auipc_checkpoint;
    reg saw_no_false_stall;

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

    initial begin
        #1; // Allow instruction_mem initialisation to finish before loading test programs.

        // =====================================================================
        // TEST SUITE 1: Unmodified Single-Cycle Full-ISA Integration Program
        // Verifies that arbitrary RV32I code (without manual NOPs) produces
        // identical architectural results on the 5-stage pipeline.
        // =====================================================================
        dut.imem.mem[0]  = 32'h00500093; // addi x1,x0,5
        dut.imem.mem[1]  = 32'h00700113; // addi x2,x0,7
        dut.imem.mem[2]  = 32'h002081B3; // add  x3,x1,x2          -> x3=12 (EX/MEM & MEM/WB fwd)
        dut.imem.mem[3]  = 32'h00302023; // sw   x3,0(x0)          (store data EX/MEM fwd)
        dut.imem.mem[4]  = 32'h00002203; // lw   x4,0(x0)          -> x4=12
        dut.imem.mem[5]  = 32'h00418463; // beq  x3,x4,+8          -> 1-cycle load-use stall + 2-cycle flush
        dut.imem.mem[6]  = 32'h06300293; // addi x5,x0,99          (flushed)
        dut.imem.mem[7]  = 32'h02A00293; // addi x5,x0,42
        dut.imem.mem[8]  = 32'h0080036F; // jal  x6,+8             -> x6=36, 2-cycle flush
        dut.imem.mem[9]  = 32'h06300393; // addi x7,x0,99          (flushed)
        dut.imem.mem[10] = 32'h00B00393; // addi x7,x0,11
        dut.imem.mem[11] = 32'h03400493; // addi x9,x0,52
        dut.imem.mem[12] = 32'h00048467; // jalr x8,0(x9)          -> x8=52, PC=52 (EX/MEM fwd + flush)
        dut.imem.mem[13] = 32'h04D00513; // addi x10,x0,77
        dut.imem.mem[14] = 32'h00000013; // nop

        dut.imem.mem[15] = enc_i(12'hFFF, 0, 3'b000, 11, 7'b0010011); // addi x11,x0,-1
        dut.imem.mem[16] = enc_i(12'h001, 0, 3'b000, 12, 7'b0010011); // addi x12,x0,1
        dut.imem.mem[17] = enc_r(7'b0000000, 12, 11, 3'b010, 13);     // slt -> 1
        dut.imem.mem[18] = enc_r(7'b0000000, 12, 11, 3'b011, 14);     // sltu -> 0
        dut.imem.mem[19] = enc_r(7'b0000000, 12, 12, 3'b001, 15);     // sll -> 2
        dut.imem.mem[20] = enc_r(7'b0000000, 12, 11, 3'b101, 16);     // srl -> 7fffffff
        dut.imem.mem[21] = enc_r(7'b0100000, 12, 11, 3'b101, 17);     // sra -> ffffffff
        dut.imem.mem[22] = enc_r(7'b0000000, 12, 11, 3'b100, 18);     // xor -> fffffffe
        dut.imem.mem[23] = enc_r(7'b0000000, 12, 11, 3'b110, 19);     // or -> ffffffff
        dut.imem.mem[24] = enc_r(7'b0000000, 12, 11, 3'b111, 20);     // and -> 1
        dut.imem.mem[25] = enc_r(7'b0100000, 11, 12, 3'b000, 21);     // sub -> 2
        dut.imem.mem[26] = enc_i(12'h000, 11, 3'b010, 22, 7'b0010011); // slti -> 1
        dut.imem.mem[27] = enc_i(12'h001, 11, 3'b011, 23, 7'b0010011); // sltiu -> 0
        dut.imem.mem[28] = enc_i(12'h01F, 12, 3'b001, 24, 7'b0010011); // slli -> 80000000
        dut.imem.mem[29] = enc_i(12'h01F, 11, 3'b101, 25, 7'b0010011); // srli -> 1
        dut.imem.mem[30] = enc_i(12'h401, 11, 3'b101, 26, 7'b0010011); // srai -> ffffffff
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
        dut.imem.mem[42] = enc_u(20'h80000, 31, 7'b0110111);          // lui -> 80000000
        dut.imem.mem[43] = enc_u(20'h00000, 5, 7'b0010111);           // auipc -> PC (172)
        dut.imem.mem[44] = enc_s(12'd8, 11, 0, 3'b000);               // sb
        dut.imem.mem[45] = enc_s(12'd10, 11, 0, 3'b001);              // sh
        dut.imem.mem[46] = enc_i(12'd8, 0, 3'b000, 6, 7'b0000011);    // lb -> -1
        dut.imem.mem[47] = enc_i(12'd8, 0, 3'b100, 7, 7'b0000011);    // lbu -> 255
        dut.imem.mem[48] = enc_i(12'd10, 0, 3'b001, 8, 7'b0000011);   // lh -> -1
        dut.imem.mem[49] = enc_i(12'd10, 0, 3'b101, 9, 7'b0000011);   // lhu -> 65535
        dut.imem.mem[50] = enc_s(12'd13, 3, 0, 3'b010);               // misaligned sw
        dut.imem.mem[51] = enc_i(12'd13, 0, 3'b010, 10, 7'b0000011);  // misaligned lw -> 12
        dut.imem.mem[52] = enc_i(12'hFFE, 0, 3'b000, 28, 7'b0010011); // x28 = -2
        dut.imem.mem[53] = enc_s(12'd0, 3, 28, 3'b010);               // out-of-range sw ignored (EX/MEM fwd on base rs1!)
        dut.imem.mem[54] = enc_i(12'd0, 28, 3'b010, 6, 7'b0000011);   // out-of-range lw -> 0 (MEM/WB fwd on base rs1!)
        dut.imem.mem[55] = enc_i(12'h0F0, 11, 3'b100, 1, 7'b0010011); // xori -> ffffff0f
        dut.imem.mem[56] = enc_i(12'h155, 0, 3'b110, 2, 7'b0010011);  // ori -> 155
        dut.imem.mem[57] = enc_i(12'h055, 2, 3'b111, 3, 7'b0010011);  // andi -> 55 (EX/MEM fwd)
        dut.imem.mem[58] = enc_i(12'h7FF, 0, 3'b000, 4, 7'b0010011);  // largest +ve I imm
        dut.imem.mem[59] = enc_i(12'h800, 0, 3'b000, 5, 7'b0010011);  // smallest -ve I imm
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
            // Verify Phase 1 registers right when x10=77 retires (before later tests reuse x1..x8)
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
            // Verify AUIPC result (PC = 43*4 = 172) before word 59 overwrites x5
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

        $display("PASS Suite 1: Full RV32I ISA integration program on 5-stage pipeline");

        // =====================================================================
        // TEST SUITE 2: Directed Pipeline Hazard, Forwarding & Flush Torture
        // =====================================================================
        for (idx = 0; idx < 64; idx = idx + 1)
            dut.imem.mem[idx] = 32'h00000013; // NOP
        for (idx = 0; idx < 256; idx = idx + 1)
            dut.dmem.mem[idx] = 8'd0;

        // 0 (PC=0):   addi x1, x0, 10
        // 1 (PC=4):   addi x1, x1, 20     -> x1=30 (EX/MEM -> EX fwd)
        // 2 (PC=8):   addi x2, x0, 5      -> x2=5
        // 3 (PC=12):  add  x3, x1, x2     -> x3=35 (x1 via MEM/WB->EX, x2 via EX/MEM->EX)
        // 4 (PC=16):  nop
        // 5 (PC=20):  add  x4, x1, x3     -> x4=65 (x3 via MEM/WB->EX; tests 2-cycle & RF read)
        // 6 (PC=24):  add  x5, x0, x3     -> x5=35 (x3 via WB -> ID same-cycle write-through bypass!)
        // Double-write forwarding priority (EX/MEM must beat MEM/WB):
        // 7 (PC=28):  addi x6, x0, 11
        // 8 (PC=32):  addi x6, x0, 22
        // 9 (PC=36):  add  x7, x6, x6     -> x7=44 (must forward 22 from EX/MEM, not 11 from MEM/WB)
        // x0 hazard immunity (writes to x0 must never forward non-zero data):
        // 10 (PC=40): addi x0, x0, 99
        // 11 (PC=44): add  x8, x0, x1     -> x8=30 (must NOT forward 99 for x0)
        // Load-use -> Store & Load-use -> ALU & False-stall avoidance:
        // 12 (PC=48): sw   x7, 32(x0)     -> DMEM[32]=44
        // 13 (PC=52): lw   x9, 32(x0)     -> x9=44
        // 14 (PC=56): sw   x9, 36(x0)     -> DMEM[36]=44 (1-cycle load-use stall + MEM/WB->EX store data fwd)
        // 15 (PC=60): lw   x10, 36(x0)    -> x10=44
        // 16 (PC=64): addi x11, x0, 10    -> imm[4:0]=10==rd_ex(x10), uses_rs2=0 -> MUST NOT STALL!
        // 17 (PC=68): lw   x12, 36(x0)    -> x12=44
        // 18 (PC=72): beq  x12, x9, +12   -> 1-cycle load-use stall + taken branch to PC=84
        // 19 (PC=76): addi x13, x0, 99    -> wrong-path ALU write (must be flushed)
        // 20 (PC=80): sw   x1, 40(x0)     -> wrong-path Store at PC+8 (must be flushed; DMEM[40] stays 0!)
        // 21 (PC=84): addi x14, x0, 97    -> odd target 97 (0x61); JALR must clear bit 0 -> PC=96 (word 24)
        // 22 (PC=88): jalr x15, 0(x14)    -> x15=PC+4=92, jumps to (97 & ~1) = 96
        // 23 (PC=92): addi x13, x0, 88    -> wrong-path (flushed)
        // 24 (PC=96): addi x16, x15, 8    -> x16=100 (forwards JALR link reg x15=92 from EX/MEM!)
        // 25 (PC=100): jal x17, +8        -> x17=104, jumps to PC=108 (word 27)
        // 26 (PC=104): sw  x1, 40(x0)     -> wrong-path Store (flushed)
        // 27 (PC=108): add x18, x17, x11  -> x18=114 (forwards JAL link reg x17=104 from EX/MEM!)
        // 28 (PC=112): jal x0, 0          -> halt
        dut.imem.mem[0]  = enc_i(12'd10, 0,  3'b000, 1,  7'b0010011);
        dut.imem.mem[1]  = enc_i(12'd20, 1,  3'b000, 1,  7'b0010011);
        dut.imem.mem[2]  = enc_i(12'd5,  0,  3'b000, 2,  7'b0010011);
        dut.imem.mem[3]  = enc_r(7'b0000000, 2, 1, 3'b000, 3);
        dut.imem.mem[4]  = 32'h00000013;
        dut.imem.mem[5]  = enc_r(7'b0000000, 3, 1, 3'b000, 4);
        dut.imem.mem[6]  = enc_r(7'b0000000, 3, 0, 3'b000, 5);
        dut.imem.mem[7]  = enc_i(12'd11, 0,  3'b000, 6,  7'b0010011);
        dut.imem.mem[8]  = enc_i(12'd22, 0,  3'b000, 6,  7'b0010011);
        dut.imem.mem[9]  = enc_r(7'b0000000, 6, 6, 3'b000, 7);
        dut.imem.mem[10] = enc_i(12'd99, 0,  3'b000, 0,  7'b0010011);
        dut.imem.mem[11] = enc_r(7'b0000000, 1, 0, 3'b000, 8);
        dut.imem.mem[12] = enc_s(12'd32, 7,  0, 3'b010);
        dut.imem.mem[13] = enc_i(12'd32, 0,  3'b010, 9,  7'b0000011);
        dut.imem.mem[14] = enc_s(12'd36, 9,  0, 3'b010);
        dut.imem.mem[15] = enc_i(12'd36, 0,  3'b010, 10, 7'b0000011);
        dut.imem.mem[16] = enc_i(12'd10, 0,  3'b000, 11, 7'b0010011);
        dut.imem.mem[17] = enc_i(12'd36, 0,  3'b010, 12, 7'b0000011);
        dut.imem.mem[18] = enc_b(13'd12, 9,  12, 3'b000);
        dut.imem.mem[19] = enc_i(12'd99, 0,  3'b000, 13, 7'b0010011);
        dut.imem.mem[20] = enc_s(12'd40, 1,  0, 3'b010);
        dut.imem.mem[21] = enc_i(12'd97, 0,  3'b000, 14, 7'b0010011);
        dut.imem.mem[22] = enc_i(12'd0,  14, 3'b000, 15, 7'b1100111);
        dut.imem.mem[23] = enc_i(12'd88, 0,  3'b000, 13, 7'b0010011);
        dut.imem.mem[24] = enc_i(12'd8,  15, 3'b000, 16, 7'b0010011);
        dut.imem.mem[25] = enc_j(21'd8,  17);
        dut.imem.mem[26] = enc_s(12'd40, 1,  0, 3'b010);
        dut.imem.mem[27] = enc_r(7'b0000000, 11, 17, 3'b000, 18);
        dut.imem.mem[28] = enc_j(21'd0,  0);

        saw_no_false_stall = 1'b0;

        reset = 1;
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 0;

        for (cycle = 0; cycle < 55; cycle = cycle + 1) begin
            @(posedge clk);
            #1;
            // When word 15 (lw x10) is in EX (rd_ex == 10) and word 16 (addi x11, x0, 10)
            // is in ID (pc_id == 64), stall_if_id must stay 0 despite inst_id[24:20] == 10.
            if ((dut.pc_id === 32'd64) && (dut.rd_ex === 5'd10)) begin
                if (dut.stall_if_id !== 1'b0)
                    $fatal(1, "Suite 2 failed: false load-use stall triggered on I-type immediate bits");
                saw_no_false_stall = 1'b1;
            end
        end

        if (!saw_no_false_stall)
            $fatal(1, "Suite 2 failed: did not observe word 15/16 false-stall check window");

        check_reg(0,  32'd0);
        check_reg(1,  32'd30);
        check_reg(2,  32'd5);
        check_reg(3,  32'd35);
        check_reg(4,  32'd65);
        check_reg(5,  32'd35);  // WB -> ID same-cycle write-through
        check_reg(6,  32'd22);
        check_reg(7,  32'd44);  // EX/MEM priority over MEM/WB
        check_reg(8,  32'd30);  // x0 write forwarding suppressed
        check_reg(9,  32'd44);
        check_reg(10, 32'd44);
        check_reg(11, 32'd10);
        check_reg(12, 32'd44);
        check_reg(13, 32'd0);   // Wrong-path ALU writes flushed
        check_reg(14, 32'd97);
        check_reg(15, 32'd92);  // JALR link address
        check_reg(16, 32'd100); // JALR link forwarded from EX/MEM + odd LSB cleared
        check_reg(17, 32'd104); // JAL link address
        check_reg(18, 32'd114); // JAL link forwarded from EX/MEM

        if ({dut.dmem.mem[39], dut.dmem.mem[38], dut.dmem.mem[37], dut.dmem.mem[36]} !== 32'd44)
            $fatal(1, "Suite 2 failed: load-to-store forwarding DMEM[36] expected 44");
        if ({dut.dmem.mem[43], dut.dmem.mem[42], dut.dmem.mem[41], dut.dmem.mem[40]} !== 32'd0)
            $fatal(1, "Suite 2 failed: wrong-path SW corrupted DMEM[40]");

        $display("PASS Suite 2: All forwarding, load-use stall, and branch/jump flush checks passed");
        $display("tb_riscv_pipelined: all integration and hazard tests passed");
        $finish;
    end
endmodule
