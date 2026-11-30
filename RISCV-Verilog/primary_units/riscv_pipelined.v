`timescale 1ns/1ps

// 5-stage pipelined RV32I processor (IF -> ID -> EX -> MEM -> WB).
// Overlaid directly on the single-cycle building blocks (instruction_mem,
// control_unit, reg_file, imm_generator, branch_unit, alu, and data_mem) with
// pipeline stage registers, full data forwarding, load-use stalling, and
// static predict-not-taken branch/jump flushing.
module riscv_pipelined #(
    parameter IMEM_WORDS     = 256,
    parameter DMEM_BYTES     = 4096,
    parameter IMEM_INIT_FILE = ""
) (
    input  wire        clk,
    input  wire        reset,
    output wire [31:0] pc_out,
    output wire [31:0] instruction_out
);
    localparam [31:0] NOP_INST   = 32'h00000013; // ADDI x0, x0, 0
    localparam [6:0]  NOP_OPCODE = 7'b0010011;

    // =========================================================================
    // Pipeline Control Signals (from Hazard & Branch Resolution)
    // =========================================================================
    wire        stall_if_id;
    wire        flush_if_id;
    wire        flush_id_ex;
    wire        pc_sel_ex;
    wire [31:0] alu_pc_target_ex;

    // =========================================================================
    // Stage 1: Instruction Fetch (IF)
    // =========================================================================
    reg  [31:0] pc;
    wire [31:0] instruction_if;
    wire [31:0] pc_plus4_if = pc + 32'd4;
    wire [31:0] next_pc     = pc_sel_ex ? alu_pc_target_ex : pc_plus4_if;

    assign pc_out          = pc;
    assign instruction_out = instruction_if;

    instruction_mem #(
        .DEPTH_WORDS(IMEM_WORDS),
        .INIT_FILE(IMEM_INIT_FILE)
    ) imem (
        .address(pc),
        .instruction(instruction_if)
    );

    always @(posedge clk) begin
        if (reset)
            pc <= 32'd0;
        else if (!stall_if_id)
            pc <= next_pc;
    end

    // =========================================================================
    // IF/ID Pipeline Register
    // =========================================================================
    reg [31:0] pc_id;
    reg [31:0] pc_plus4_id;
    reg [31:0] inst_id;

    always @(posedge clk) begin
        if (reset || flush_if_id) begin
            pc_id       <= 32'd0;
            pc_plus4_id <= 32'd0;
            inst_id     <= NOP_INST;
        end else if (!stall_if_id) begin
            pc_id       <= pc;
            pc_plus4_id <= pc_plus4_if;
            inst_id     <= instruction_if;
        end
    end

    // =========================================================================
    // Stage 2: Instruction Decode & Register File Read (ID)
    // =========================================================================
    wire [6:0] opcode_id = inst_id[6:0];
    wire [4:0] rd_id     = inst_id[11:7];
    wire [2:0] funct3_id = inst_id[14:12];
    wire [4:0] rs1_id    = inst_id[19:15];
    wire [4:0] rs2_id    = inst_id[24:20];

    wire [2:0]  imm_sel_id;
    wire        reg_wen_id;
    wire        br_un_id;
    wire        asel_id;
    wire        bsel_id;
    wire [3:0]  alu_sel_id;
    wire        mem_rw_id;
    wire [1:0]  wb_sel_id;

    wire [31:0] rf_rs1_data;
    wire [31:0] rf_rs2_data;
    wire [31:0] immediate_id;

    // WB-stage writeback signals (declared early for rf & WB -> ID bypass)
    reg         reg_wen_wb;
    reg  [4:0]  rd_wb;
    wire [31:0] writeback_data_wb;

    // Decode static control signals in ID; branch outcome is resolved in EX.
    control_unit control (
        .instruction(inst_id),
        .br_eq(1'b0),
        .br_lt(1'b0),
        .pc_sel(),
        .imm_sel(imm_sel_id),
        .reg_wen(reg_wen_id),
        .br_un(br_un_id),
        .asel(asel_id),
        .bsel(bsel_id),
        .alu_sel(alu_sel_id),
        .mem_rw(mem_rw_id),
        .wb_sel(wb_sel_id)
    );

    reg_file rf (
        .clk(clk),
        .reset(reset),
        .write_enable(reg_wen_wb),
        .read_addr1(rs1_id),
        .read_addr2(rs2_id),
        .write_addr(rd_wb),
        .write_data(writeback_data_wb),
        .read_data1(rf_rs1_data),
        .read_data2(rf_rs2_data)
    );

    // Same-cycle WB -> ID write-through bypass (3-cycle distance hazard)
    wire [31:0] rs1_data_id = (reg_wen_wb && (rd_wb != 5'd0) && (rd_wb == rs1_id))
                              ? writeback_data_wb : rf_rs1_data;
    wire [31:0] rs2_data_id = (reg_wen_wb && (rd_wb != 5'd0) && (rd_wb == rs2_id))
                              ? writeback_data_wb : rf_rs2_data;

    imm_generator imm_gen (
        .instruction(inst_id),
        .imm_sel(imm_sel_id),
        .immediate(immediate_id)
    );

    // =========================================================================
    // ID/EX Pipeline Register
    // =========================================================================
    reg [31:0] pc_ex;
    reg [31:0] pc_plus4_ex;
    reg [31:0] rs1_data_ex;
    reg [31:0] rs2_data_ex;
    reg [31:0] immediate_ex;
    reg [6:0]  opcode_ex;
    reg [2:0]  funct3_ex;
    reg [4:0]  rs1_ex;
    reg [4:0]  rs2_ex;
    reg [4:0]  rd_ex;
    reg        reg_wen_ex;
    reg        br_un_ex;
    reg        asel_ex;
    reg        bsel_ex;
    reg [3:0]  alu_sel_ex;
    reg        mem_rw_ex;
    reg [1:0]  wb_sel_ex;

    always @(posedge clk) begin
        if (reset || flush_id_ex) begin
            pc_ex        <= 32'd0;
            pc_plus4_ex  <= 32'd0;
            rs1_data_ex  <= 32'd0;
            rs2_data_ex  <= 32'd0;
            immediate_ex <= 32'd0;
            opcode_ex    <= NOP_OPCODE;
            funct3_ex    <= 3'b000;
            rs1_ex       <= 5'd0;
            rs2_ex       <= 5'd0;
            rd_ex        <= 5'd0;
            reg_wen_ex   <= 1'b0;
            br_un_ex     <= 1'b0;
            asel_ex      <= 1'b0;
            bsel_ex      <= 1'b0;
            alu_sel_ex   <= 4'b0000;
            mem_rw_ex    <= 1'b0;
            wb_sel_ex    <= 2'b01;
        end else begin
            pc_ex        <= pc_id;
            pc_plus4_ex  <= pc_plus4_id;
            rs1_data_ex  <= rs1_data_id;
            rs2_data_ex  <= rs2_data_id;
            immediate_ex <= immediate_id;
            opcode_ex    <= opcode_id;
            funct3_ex    <= funct3_id;
            rs1_ex       <= rs1_id;
            rs2_ex       <= rs2_id;
            rd_ex        <= rd_id;
            reg_wen_ex   <= reg_wen_id;
            br_un_ex     <= br_un_id;
            asel_ex      <= asel_id;
            bsel_ex      <= bsel_id;
            alu_sel_ex   <= alu_sel_id;
            mem_rw_ex    <= mem_rw_id;
            wb_sel_ex    <= wb_sel_id;
        end
    end

    hazard_unit hzd_unit (
        .opcode_id(opcode_id),
        .rs1_id(rs1_id),
        .rs2_id(rs2_id),
        .reg_wen_ex(reg_wen_ex),
        .wb_sel_ex(wb_sel_ex),
        .rd_ex(rd_ex),
        .pc_sel_ex(pc_sel_ex),
        .stall_if_id(stall_if_id),
        .flush_if_id(flush_if_id),
        .flush_id_ex(flush_id_ex)
    );

    // =========================================================================
    // Stage 3: Execute & Branch/Jump Resolution (EX)
    // =========================================================================
    reg  [31:0] alu_result_mem;
    reg  [31:0] pc_plus4_mem;
    reg  [4:0]  rd_mem;
    reg         reg_wen_mem;
    reg  [1:0]  wb_sel_mem;

    wire [1:0]  forward_a;
    wire [1:0]  forward_b;

    forwarding_unit fwd_unit (
        .rs1_ex(rs1_ex),
        .rs2_ex(rs2_ex),
        .reg_wen_mem(reg_wen_mem),
        .wb_sel_mem(wb_sel_mem),
        .rd_mem(rd_mem),
        .reg_wen_wb(reg_wen_wb),
        .rd_wb(rd_wb),
        .forward_a(forward_a),
        .forward_b(forward_b)
    );

    // If EX/MEM holds JAL/JALR (wb_sel_mem == 2'b10), forward PC+4 (the link address)
    // rather than alu_result_mem (the jump target).
    wire [31:0] ex_mem_fwd_data = (wb_sel_mem == 2'b10) ? pc_plus4_mem : alu_result_mem;

    wire [31:0] rs1_fwd_ex = (forward_a == 2'b10) ? ex_mem_fwd_data :
                             (forward_a == 2'b01) ? writeback_data_wb :
                             rs1_data_ex;

    wire [31:0] rs2_fwd_ex = (forward_b == 2'b10) ? ex_mem_fwd_data :
                             (forward_b == 2'b01) ? writeback_data_wb :
                             rs2_data_ex;

    wire        br_eq_ex;
    wire        br_lt_ex;

    branch_unit branch_comp (
        .rs1_data(rs1_fwd_ex),
        .rs2_data(rs2_fwd_ex),
        .br_un(br_un_ex),
        .br_eq(br_eq_ex),
        .br_lt(br_lt_ex)
    );

    wire [31:0] alu_a;
    wire [31:0] alu_b;
    wire [31:0] alu_result_ex;

    mux2_32bit alu_a_mux (
        .a(rs1_fwd_ex),
        .b(pc_ex),
        .sel(asel_ex),
        .y(alu_a)
    );

    mux2_32bit alu_b_mux (
        .a(rs2_fwd_ex),
        .b(immediate_ex),
        .sel(bsel_ex),
        .y(alu_b)
    );

    alu alu_unit (
        .A(alu_a),
        .B(alu_b),
        .ALUControl(alu_sel_ex),
        .Result(alu_result_ex)
    );

    // Clearing bit 0 satisfies JALR (& ~1) and preserves naturally even B/J targets.
    assign alu_pc_target_ex = {alu_result_ex[31:1], 1'b0};

    reg branch_taken_ex;
    always @(*) begin
        case (funct3_ex)
            3'b000:  branch_taken_ex = br_eq_ex;   // BEQ
            3'b001:  branch_taken_ex = ~br_eq_ex;  // BNE
            3'b100:  branch_taken_ex = br_lt_ex;   // BLT
            3'b101:  branch_taken_ex = ~br_lt_ex;  // BGE
            3'b110:  branch_taken_ex = br_lt_ex;   // BLTU
            3'b111:  branch_taken_ex = ~br_lt_ex;  // BGEU
            default: branch_taken_ex = 1'b0;
        endcase
    end

    assign pc_sel_ex = (opcode_ex == 7'b1101111) ||                    // JAL
                       (opcode_ex == 7'b1100111) ||                    // JALR
                       ((opcode_ex == 7'b1100011) && branch_taken_ex); // Taken Branch

    // =========================================================================
    // EX/MEM Pipeline Register
    // =========================================================================
    reg [31:0] write_data_mem;
    reg [2:0]  funct3_mem;
    reg        mem_rw_mem;

    always @(posedge clk) begin
        if (reset) begin
            alu_result_mem <= 32'd0;
            write_data_mem <= 32'd0;
            pc_plus4_mem   <= 32'd0;
            funct3_mem     <= 3'b000;
            rd_mem         <= 5'd0;
            reg_wen_mem    <= 1'b0;
            mem_rw_mem     <= 1'b0;
            wb_sel_mem     <= 2'b01;
        end else begin
            alu_result_mem <= alu_result_ex;
            write_data_mem <= rs2_fwd_ex;
            pc_plus4_mem   <= pc_plus4_ex;
            funct3_mem     <= funct3_ex;
            rd_mem         <= rd_ex;
            reg_wen_mem    <= reg_wen_ex;
            mem_rw_mem     <= mem_rw_ex;
            wb_sel_mem     <= wb_sel_ex;
        end
    end

    // =========================================================================
    // Stage 4: Data Memory Access (MEM)
    // =========================================================================
    wire [31:0] data_read_mem;

    data_mem #(
        .DEPTH_BYTES(DMEM_BYTES)
    ) dmem (
        .clk(clk),
        .mem_rw(mem_rw_mem && !reset),
        .address(alu_result_mem),
        .write_data(write_data_mem),
        .funct3(funct3_mem),
        .read_data(data_read_mem)
    );

    // =========================================================================
    // MEM/WB Pipeline Register
    // =========================================================================
    reg [31:0] data_read_wb;
    reg [31:0] alu_result_wb;
    reg [31:0] pc_plus4_wb;
    reg [1:0]  wb_sel_wb;

    always @(posedge clk) begin
        if (reset) begin
            data_read_wb  <= 32'd0;
            alu_result_wb <= 32'd0;
            pc_plus4_wb   <= 32'd0;
            rd_wb         <= 5'd0;
            reg_wen_wb    <= 1'b0;
            wb_sel_wb     <= 2'b01;
        end else begin
            data_read_wb  <= data_read_mem;
            alu_result_wb <= alu_result_mem;
            pc_plus4_wb   <= pc_plus4_mem;
            rd_wb         <= rd_mem;
            reg_wen_wb    <= reg_wen_mem;
            wb_sel_wb     <= wb_sel_mem;
        end
    end

    // =========================================================================
    // Stage 5: Write-Back (WB)
    // =========================================================================
    // control_unit wb_sel: 00 = mem, 01 = alu, 10 = pc+4
    assign writeback_data_wb = (wb_sel_wb == 2'b00) ? data_read_wb :
                               (wb_sel_wb == 2'b10) ? pc_plus4_wb  : alu_result_wb;

endmodule
