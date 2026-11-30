`timescale 1ns/1ps

// Forwarding unit for the 5-stage RV32I pipeline.
// Encoding for forward_a / forward_b:
//   2'b00 = ID/EX pipeline register operand
//   2'b10 = EX/MEM stage result (1-cycle distance; highest priority)
//   2'b01 = MEM/WB writeback data (2-cycle distance)
module forwarding_unit (
    input  wire [4:0] rs1_ex,
    input  wire [4:0] rs2_ex,
    input  wire       reg_wen_mem,
    input  wire [1:0] wb_sel_mem,
    input  wire [4:0] rd_mem,
    input  wire       reg_wen_wb,
    input  wire [4:0] rd_wb,
    output reg  [1:0] forward_a,
    output reg  [1:0] forward_b
);
    // Loads in EX/MEM (wb_sel_mem == 2'b00) produce data at the end of MEM and
    // are forwarded from MEM/WB after a 1-cycle load-use stall.
    wire mem_fwd_valid = reg_wen_mem && (wb_sel_mem != 2'b00) && (rd_mem != 5'd0);
    wire wb_fwd_valid  = reg_wen_wb  && (rd_wb != 5'd0);

    always @(*) begin
        if (mem_fwd_valid && (rd_mem == rs1_ex))
            forward_a = 2'b10;
        else if (wb_fwd_valid && (rd_wb == rs1_ex))
            forward_a = 2'b01;
        else
            forward_a = 2'b00;

        if (mem_fwd_valid && (rd_mem == rs2_ex))
            forward_b = 2'b10;
        else if (wb_fwd_valid && (rd_wb == rs2_ex))
            forward_b = 2'b01;
        else
            forward_b = 2'b00;
    end
endmodule
