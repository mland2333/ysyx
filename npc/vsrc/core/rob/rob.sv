`include "common_config.sv"
module ysyx_24110006_ROB #(
    parameter ROB_NUM = `ROB_NUM
) (
    input i_clock,
    input i_reset,
    if_pipeline_vr.in vr_in,
    input rob::info_t dispatch_inst,
    input rob::commit_info_t commit_int[2],
    input rob::commit_info_t commit_lsu,
    input rob::store_commit_t commit_store,
    output rob::wb_index rob_index[2],
    output logic [1:0] retire_valid,
    output rename::retire_group_t retire_info,
    output rob::rob_t rob_out,
    output bp::result_t bp_result,
    output flush,
    quit,
    output [1:0] diff_skip,
    output [1:0][31:0] retire_pc,
    output store_retire
);
  logic empty, almost_empty, full, almost_full;
  if_rq_rob_fifo #(
      .WIDTH($bits(rob::info_single_t)),
      .NUM  (ROB_NUM)
  )
      rq[2] ();
  logic pop, push;
  assign vr_in.ready = !full && !almost_full;
  assign pop = rq[0].pop;
  assign push = vr_in.valid && vr_in.ready;
  assign rq[0].push = push;
  assign rq[0].pop = valid[rq[0].pop_index];
  assign rq[1].push = push && dispatch_inst.inst_valid[1];
  assign rq[1].pop = pop && valid[rq[1].pop_index] && !two_store && !(|is_branch);
  rob::info_single_t inst[2];
  logic two_store;
  logic [1:0] is_branch;
  assign two_store = inst[0].type_store && inst[1].type_store;
  localparam ROB_INDEX = $clog2(ROB_NUM);
  rob::result_t result[ROB_NUM];
  logic valid[ROB_NUM];
  ROB_FIFO #(
      .WIDTH($bits(rob::info_single_t)),
      .NUM  (ROB_NUM)
  ) mrob (
      .i_clock(i_clock),
      .i_reset(i_reset),
      .i_flush(flush),
      .rq(rq),
      .empty(empty),
      .almost_empty(almost_empty),
      .full(full),
      .almost_full(almost_full)
  );
  always_ff @(posedge i_clock) begin
    for (int i = 0; i < ROB_NUM; i++) begin
      if (i_reset || flush) valid[i] <= 0;
      else if (commit_int[0].valid && commit_int[0].index[ROB_INDEX-1:0] == i) begin
        result[i] <= commit_int[0].result;
        valid[i]  <= 1;
      end else if (commit_int[1].valid && commit_int[1].index[ROB_INDEX-1:0] == i) begin
        result[i] <= commit_int[1].result;
        valid[i]  <= 1;
      end else if (commit_lsu.valid && commit_lsu.index[ROB_INDEX-1:0] == i) begin
        result[i] <= commit_lsu.result;
        valid[i]  <= 1;
      end else if (commit_store.valid && commit_store.index[ROB_INDEX-1:0] == i) begin
        valid[i]  <= 1;
        result[i] <= 0;
      end else if (valid[i] && rq[0].pop_index == i && rq[0].pop) begin
        valid[i] <= 0;
      end else if (valid[i] && rq[1].pop_index == i && rq[1].pop) begin
        valid[i] <= 0;
      end
    end
  end

  assign retire_valid = {rq[1].pop, rq[0].pop};
  assign flush = retire_valid[0] && result[rq[0].pop_index].flush;

  for (genvar lane = 0; lane < 2; lane++) begin : gen_retire_lane
    assign rq[lane].push_data = dispatch_inst.d[lane];
    assign inst[lane] = rq[lane].pop_data;
    assign is_branch[lane] = result[rq[lane].pop_index].jal ||
                             result[rq[lane].pop_index].jalr ||
                             result[rq[lane].pop_index].branch;
    assign retire_info.d[lane].valid = rq[lane].pop && inst[lane].reg_wen && inst[lane].vrd != 0;
    assign retire_info.d[lane].has_old_map = inst[lane].has_old_map;
    assign retire_info.d[lane].old_index = inst[lane].old_index;
    assign retire_info.d[lane].vrd = inst[lane].vrd;
    assign retire_info.d[lane].prd = inst[lane].prd;
    assign rob_index[lane] = rq[lane].push_index;
    assign retire_pc[lane] = inst[lane].pc;
  end

  assign store_retire = rq[0].pop && inst[0].type_store || rq[1].pop && inst[1].type_store;
  
  assign bp_result.valid = retire_valid[0] || retire_valid[1];
  assign bp_result.pred_taken = retire_valid[1] ? result[rq[1].pop_index].pred_taken : result[rq[0].pop_index].pred_taken;
  assign bp_result.pc = retire_valid[1] ? inst[1].pc : inst[0].pc;
  assign bp_result.pht_index = retire_valid[1] ? inst[1].pht_index : inst[0].pht_index;
  assign bp_result.upc = retire_valid[1] ? result[rq[1].pop_index].upc : result[rq[0].pop_index].upc;
  assign bp_result.call = retire_valid[1] ? result[rq[1].pop_index].call : result[rq[0].pop_index].call;
  assign bp_result.ret = retire_valid[1] ? result[rq[1].pop_index].ret : result[rq[0].pop_index].ret;
  assign bp_result.taken = retire_valid[1] ? result[rq[1].pop_index].taken : result[rq[0].pop_index].taken;
  assign bp_result.jal = retire_valid[1] ? result[rq[1].pop_index].jal : result[rq[0].pop_index].jal;
  assign bp_result.jalr = retire_valid[1] ? result[rq[1].pop_index].jalr : result[rq[0].pop_index].jalr;
  assign bp_result.branch = retire_valid[1] ? result[rq[1].pop_index].branch : result[rq[0].pop_index].branch;
  assign bp_result.pred_err = retire_valid[1] ? result[rq[1].pop_index].pred_err : result[rq[0].pop_index].pred_err;
  assign quit = retire_valid[1] && inst[1].quit || retire_valid[0] && inst[0].quit;
  assign diff_skip[0] = result[rq[0].pop_index].sim.difftest_skip;
  assign diff_skip[1] = result[rq[1].pop_index].sim.difftest_skip && retire_valid[1];
endmodule
