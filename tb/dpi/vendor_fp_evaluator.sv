// Testbench foreign-function boundary only. Hardware remains VHDL.
module vendor_fp_evaluator(input logic clk, request,
    input logic [1:0] operation, input logic [31:0] operand_a, operand_b,
    output logic [31:0] result);
  import "DPI-C" function int unsigned manual_vendor_fp(
    input int unsigned operation, input int unsigned a_bits, input int unsigned b_bits);
  always @(posedge clk)
    if (request) result <= manual_vendor_fp({30'b0,operation},operand_a,operand_b);
endmodule
