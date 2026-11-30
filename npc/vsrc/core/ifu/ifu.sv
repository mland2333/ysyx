/* import "DPI-C" function int inst_fetch(input int addr); */
`include "common_config.sv"
module ysyx_24110006_IFU (
    input i_clock,
    input i_reset,
    output pipe::ifu2idu_t to_idu,
    if_icache_rq.master o_icache_rq,
    input i_flush,
    input i_fencei,
    input i_dcache_fencei_fin,
    if_rq_bp.out rq_bp,
    input bp::result_t bp_result,
    if_pipeline_vr.out o_vr
);
  logic [31:0] pc;
  wire request_fire = o_icache_rq.rq && o_icache_rq.cache_ready;
  wire response_fire = o_icache_rq.valid && o_vr.ready;
  localparam MROM = 32'h20000000;
  localparam FLASH = 32'h30000000;
  localparam NPC_START = 32'h80000000;
`ifdef CONFIG_YSYXSOC
  localparam PC = FLASH;
`else
  localparam PC = NPC_START;
`endif
  always_ff @(posedge i_clock) begin
    if (i_reset) pc <= PC;
    else if (i_flush) begin
      pc <= bp_result.taken ? bp_result.upc : bp_result.pc + 4;
    end else if (i_fencei) begin
      pc <= bp_result.pc + 4;
    end else if (request_fire) begin
      pc <= rq_bp.next_pc;
    end
  end
  logic rq_icache;
  always_ff @(posedge i_clock) begin
    if (i_reset) rq_icache <= 0;
    else if (o_vr.ready) rq_icache <= 1;
    else if (request_fire) rq_icache <= 0;
  end

  // Outstanding fetch requests use a unary count: 00, 01, 11.
  logic [1:0] rq_vector;
  always_ff @(posedge i_clock) begin
    if (i_reset) rq_vector <= 0;
    else if (request_fire && !response_fire) rq_vector <= (rq_vector << 1) | 2'b01;
    else if (response_fire && !request_fire) rq_vector <= rq_vector >> 1;
  end
  logic in_flush;
  always_ff @(posedge i_clock) begin
    if (i_reset) in_flush <= 0;
    else if (i_flush && rq_vector != 0) in_flush <= 1;
    else if (in_flush && rq_vector == 0) in_flush <= 0;
  end
  assign o_icache_rq.rq = rq_icache && !i_flush && !in_flush;
  assign o_icache_rq.ready = o_vr.ready;
  assign o_icache_rq.addr = pc;
  assign o_icache_rq.flush = i_fencei;
  assign rq_bp.pc = pc;
  assign o_icache_rq.bp_info_in = rq_bp.prediction;
  assign o_vr.valid = o_icache_rq.valid && !i_flush && !in_flush;
  assign to_idu.inst_valid = o_icache_rq.bp_info_out.inst_valid;

  for (genvar lane = 0; lane < 2; lane++) begin : gen_fetch_lane
    assign to_idu.d[lane].inst = o_icache_rq.rdata[lane];
    assign to_idu.d[lane].pc = o_icache_rq.pc + 4 * lane;
    assign to_idu.d[lane].exception = 0;
    assign to_idu.d[lane].mcause = 0;
    assign to_idu.d[lane].bp_info = o_icache_rq.bp_info_out.d[lane];
    ysyx_24110006_IMM mimm (
        .i_inst(o_icache_rq.rdata[lane]),
        .o_imm(to_idu.d[lane].imm)
    );
  end
endmodule
