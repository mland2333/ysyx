`include "common_config.sv"
module ysyx_24110006_RegisterFile #(
    DATA_WIDTH = 32
) (
    input i_clock,
    input i_reset,
    input rf::rinfo_t rinfo[4],
    output rf::rdata_t rdata[4],
    input rf::winfo_t winfo[3]
`ifdef CONFIG_SIM
    ,input logic [31:0][5:0] i_rat
`endif
);
  rf::data reg_file[`PREG_NUM];
  always @(posedge i_clock) begin
    for(int i = 0; i<`PREG_NUM; i++)begin
      if(winfo[0].valid && winfo[0].wen && winfo[0].rd == i) reg_file[i] <= winfo[0].wdata;
      else if(winfo[rf::LOAD_PORT].valid && winfo[rf::LOAD_PORT].wen && winfo[rf::LOAD_PORT].rd == i) reg_file[i] <= winfo[rf::LOAD_PORT].wdata;
      else if(winfo[1].valid && winfo[1].wen && winfo[1].rd == i) reg_file[i] <= winfo[1].wdata;
    end
  end

  for (genvar port = 0; port < 4; port++) begin : gen_read_port
    for (genvar src = 0; src < 2; src++) begin : gen_operand
      assign rdata[port].d[src] = rinfo[port].rs_zero[src] ? 0 : reg_file[rinfo[port].rs[src]];
    end
  end
`ifdef CONFIG_SIM
  reg [DATA_WIDTH-1:0] sim_rf[32];
  always_comb begin
    for (int i = 0; i < 32; i++) sim_rf[i] = reg_file[i_rat[i]];
  end
`endif
endmodule
