`timescale 1ns/1ps

module alu (
    input  wire [31:0] A,
    input  wire [31:0] B,
    input  wire [3:0]  ALUControl,

    output wire [31:0] Result
);

    // ==========================================
    // ALU CONTROL DECODING (PDF Table 3.8)
    // ==========================================
    // 0000 = ADD
    // 0001 = SUB
    // 0010 = SLL
    // 0011 = SLT
    // 0100 = SLTU
    // 0101 = XOR
    // 0110 = SRL
    // 0111 = SRA
    // 1000 = OR
    // 1001 = AND
    // 1010 = BSEL (pass-through B for LUI)

    wire sel_sub  = (ALUControl == 4'b0001);
    wire sel_sll  = (ALUControl == 4'b0010);
    wire sel_slt  = (ALUControl == 4'b0011);
    wire sel_sltu = (ALUControl == 4'b0100);
    wire sel_sra  = (ALUControl == 4'b0111);


    // ==========================================
    // SHARED ADDER: ADD, SUB, SLT, SLTU
    // ==========================================

    wire subtract_enable;

    wire [31:0] adder_b;
    wire [31:0] adder_sum;

    wire adder_cout;

    // Subtraction is required for SUB, SLT and SLTU.
    or (subtract_enable, sel_sub, sel_slt, sel_sltu);

    // Invert B when performing subtraction.
    assign adder_b = B ^ {32{subtract_enable}};

    // The same 32-bit adder handles all four operations.
    adder_32bit ALU_ADDER (
        .a(A),
        .b(adder_b),
        .cin(subtract_enable),
        .sum(adder_sum),
        .cout(adder_cout)
    );


    // ==========================================
    // SIGNED LESS THAN (SLT)
    // ==========================================

    wire sign_difference;
    wire result_sign_difference;
    wire signed_overflow;
    wire slt_signed;

    xor (sign_difference, A[31], B[31]);
    xor (result_sign_difference, A[31], adder_sum[31]);
    and (signed_overflow, sign_difference, result_sign_difference);

    // Signed comparison accounts for subtraction overflow.
    xor (slt_signed, adder_sum[31], signed_overflow);


    // ==========================================
    // UNSIGNED LESS THAN (SLTU)
    // ==========================================

    wire slt_unsigned;

    // No carry-out means a borrow occurred.
    not (slt_unsigned, adder_cout);

    wire [31:0] slt_result;
    wire [31:0] sltu_result;

    assign slt_result  = {31'b0, slt_signed};
    assign sltu_result = {31'b0, slt_unsigned};


    // ==========================================
    // LOGICAL OPERATIONS
    // ==========================================

    wire [31:0] and_result;
    wire [31:0] or_result;
    wire [31:0] xor_result;

    assign and_result = A & B;
    assign or_result  = A | B;
    assign xor_result = A ^ B;


    // ==========================================
    // SHIFT OPERATIONS
    // ==========================================

    wire [31:0] shift_result;

    barrel_shifter SHIFT_UNIT (
        .in(A),
        .shamt(B[4:0]),
        .left(sel_sll),
        .arithmetic(sel_sra),
        .out(shift_result)
    );


    // ==========================================
    // OUTPUT MULTIPLEXER (PDF Table 3.8)
    // ==========================================

    reg [31:0] result_mux;

    always @(*) begin
        case (ALUControl)
            4'b0000,
            4'b0001: result_mux = adder_sum;    // ADD, SUB
            4'b0010,
            4'b0110,
            4'b0111: result_mux = shift_result; // SLL, SRL, SRA
            4'b0011: result_mux = slt_result;   // SLT
            4'b0100: result_mux = sltu_result;  // SLTU
            4'b0101: result_mux = xor_result;   // XOR
            4'b1000: result_mux = or_result;    // OR
            4'b1001: result_mux = and_result;   // AND
            4'b1010: result_mux = B;            // BSEL (LUI)
            default: result_mux = 32'd0;
        endcase
    end

    assign Result = result_mux;

endmodule
