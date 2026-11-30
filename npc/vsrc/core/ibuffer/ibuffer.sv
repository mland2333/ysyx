module ysyx_24110006_IBUFFER #(
    parameter INST_BUFFER_WIDTH = 64
) (
    input i_clock,
    input i_reset,
    input i_flush,
    input i_fencei,
    input pipe::ifu2idu_t from_ifu,
    output pipe::ifu2idu_t to_idu,
    if_pipeline_vr i_vr,
    if_pipeline_vr o_vr
);
  if_rq_fifo #(.WIDTH($bits(pipe::ifu2idu_single_t))) rq[2]();
  logic empty, full, almost_full, almost_empty;
  assign i_vr.ready = !full && !almost_full;
  assign o_vr.valid = !empty;
  logic [1:0] pop_valid, push_valid;
  logic pop, push;
  logic have_two_inst, two_store, two_load;
  assign have_two_inst = !empty && !almost_empty;
  assign two_store = to_idu.d[0].inst[6:0] == 7'b0100011 && to_idu.d[1].inst[6:0] == 7'b0100011;
  assign two_load = to_idu.d[0].inst[6:0] == 7'b0000011 && to_idu.d[1].inst[6:0] == 7'b0000011;
  assign pop = o_vr.valid && o_vr.ready;
  assign push = i_vr.valid && i_vr.ready;
  assign rq[0].push = push;
  assign rq[0].pop = pop;
  assign rq[1].push = push && from_ifu.inst_valid[1];
  assign rq[1].pop = pop && have_two_inst && !two_load && !two_store;
  assign rq[0].push_data = from_ifu.d[0];
  assign rq[1].push_data = from_ifu.d[1];
  assign to_idu.d[0] = rq[0].pop_data;
  assign to_idu.d[1] = rq[1].pop_data;
  assign to_idu.inst_valid = {rq[1].pop, rq[0].pop};
  DOUBLE_PROT_FIFO #(
      .WIDTH($bits(pipe::ifu2idu_single_t)),
      .NUM  (INST_BUFFER_WIDTH)
  ) ibuffer (
      .i_clock(i_clock),
      .i_reset(i_reset),
      .i_flush(i_flush),
      .rq(rq),
      .empty(empty),
      .almost_empty(almost_empty),
      .full(full),
      .almost_full(almost_full)
  );
endmodule
