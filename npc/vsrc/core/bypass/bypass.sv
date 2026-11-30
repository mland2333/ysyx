module ysyx_24110006_BYPASS(
  input bypass::src_loction_t loc,
  input rf::rdata_t reg_rdata,
  input [31:0] int_result [bypass::INT_COUNT],
  input [31:0] lsu_result,
  output bypass::src_t src
);

  for (genvar operand = 0; operand < 2; operand++) begin : gen_operand
    always_comb begin
      src.d[operand] = ({32{loc.loc[operand][bypass::from_lsu]}} & lsu_result) |
                       ({32{loc.loc[operand][bypass::from_reg]}} & reg_rdata.d[operand]);
      for (int lane = 0; lane < bypass::INT_COUNT; lane++)
        src.d[operand] |= {32{loc.loc[operand][lane]}} & int_result[lane];
    end
  end
endmodule
