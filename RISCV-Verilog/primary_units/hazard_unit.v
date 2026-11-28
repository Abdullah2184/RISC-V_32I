`timescale 1ns/1ps

// Hazard detection and control-flush unit for the 5-stage RV32I pipeline.
// - Load-use data hazard: stalls PC and IF/ID for 1 cycle and bubbles ID/EX.
// - Control hazard (static predict-not-taken): when EX resolves a taken branch
//   or jump (pc_sel_ex == 1), flushes IF/ID and ID/EX.
module hazard_unit (
    input  wire [6:0] opcode_id,
    input  wire [4:0] rs1_id,
    input  wire [4:0] rs2_id,
    input  wire       reg_wen_ex,
    input  wire [1:0] wb_sel_ex,
    input  wire [4:0] rd_ex,
    input  wire       pc_sel_ex,
    output wire       stall_if_id,
    output wire       flush_if_id,
    output wire       flush_id_ex
);
    // Only check source register fields actually read by the instruction in ID
    // so immediate bits in [24:15] never cause false load-use stalls.
    wire uses_rs1_id = (opcode_id == 7'b0110011) || // R-type
                       (opcode_id == 7'b0010011) || // I-type ALU
                       (opcode_id == 7'b0000011) || // Load
                       (opcode_id == 7'b0100011) || // Store
                       (opcode_id == 7'b1100011) || // Branch
                       (opcode_id == 7'b1100111);   // JALR

    wire uses_rs2_id = (opcode_id == 7'b0110011) || // R-type
                       (opcode_id == 7'b0100011) || // Store
                       (opcode_id == 7'b1100011);   // Branch

    wire is_load_ex = reg_wen_ex && (wb_sel_ex == 2'b00);

    wire load_use_hazard = is_load_ex && (rd_ex != 5'd0) &&
                           ((uses_rs1_id && (rs1_id == rd_ex)) ||
                            (uses_rs2_id && (rs2_id == rd_ex)));

    // Control redirect from EX overrides any wrong-path stall in ID.
    assign stall_if_id = load_use_hazard && !pc_sel_ex;
    assign flush_if_id = pc_sel_ex;
    assign flush_id_ex = pc_sel_ex || load_use_hazard;
endmodule
