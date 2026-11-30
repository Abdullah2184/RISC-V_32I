module mux2_32bit (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire        sel,
    output wire [31:0] y
);

    genvar i;

    generate
        for (i = 0; i < 32; i = i + 1) begin : bit_muxes

            mux2 MUX (
                .a(a[i]),
                .b(b[i]),
                .sel(sel),
                .y(y[i])
            );

        end
    endgenerate

endmodule
