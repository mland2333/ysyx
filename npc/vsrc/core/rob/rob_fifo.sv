module ROB_FIFO #(
    WIDTH = 8,
    NUM   = 4
) (
    input i_clock,
    input i_reset,
    input i_flush,
    if_rq_rob_fifo.in rq[2],
    output empty,
    almost_empty,
    full,
    almost_full
);
  logic [NUM/2-1:0][WIDTH-1:0] fifo[2];
  localparam INDEX = $clog2(NUM);
  logic [INDEX-2:0] w_ptr, r_ptr;
  logic [INDEX:0] count;
  logic pop, push, pop2, push2;
  assign pop   = rq[0].pop || rq[1].pop;
  assign push  = rq[0].push || rq[1].push;
  assign pop2  = rq[0].pop && rq[1].pop;
  assign push2 = rq[0].push && rq[1].push;
  logic r_prior, w_prior; //priority
  always_ff@(posedge i_clock)begin
    if(i_reset) w_prior <= 0;
    else if(push && !push2 && !i_flush)
      w_prior <= ~w_prior;
  end
  always_ff@(posedge i_clock)begin
    if(i_reset) r_prior <= 0;
    else if(i_flush) r_prior <= w_prior;
    else if(pop && !pop2)
      r_prior <= ~r_prior;
  end

  always_ff @(posedge i_clock) begin
    if (i_reset || i_flush) count <= 0;
    else if (pop && push) begin
      count <= ({rq[1].pop, rq[0].pop}=={rq[1].push, rq[0].push}) ? count : pop2 ? count - 1 : count + 1;
    end else if (pop) begin
      count <= pop2 ? count - 2 : count - 1;
    end else if (push) begin
      count <= push2 ? count + 2 : count + 1;
    end
  end

  always_ff@(posedge i_clock)begin
    if(i_reset) w_ptr <= 0;
    else if(push && !i_flush) begin
      if(push2 || w_prior) w_ptr <= w_ptr + 1;
    end
  end
  always_ff@(posedge i_clock)begin
    if(i_reset) r_ptr <= 0;
    else if(i_flush) r_ptr <= w_ptr;
    else if(pop) begin
      if(pop2 || r_prior) r_ptr <= r_ptr + 1;
    end
  end
  assign empty = count == 0;
  assign almost_empty = count == 1;
  assign full = count == NUM;
  assign almost_full = count == NUM-1;
  logic [INDEX-2:0] w_ptr_2, r_ptr_2;
  assign w_ptr_2 = w_ptr + 1;
  assign r_ptr_2 = r_ptr + 1;
  assign rq[0].pop_data = r_prior ? fifo[1][r_ptr] : fifo[0][r_ptr];
  assign rq[1].pop_data = r_prior ? fifo[0][r_ptr_2] : fifo[1][r_ptr];
  always_ff @(posedge i_clock) begin
    if (push && !i_reset && !i_flush) begin
      if (w_prior && push2) fifo[0][w_ptr_2] <= rq[1].push_data;
      else if (!w_prior) fifo[0][w_ptr] <= rq[0].push_data;
    end
  end
  always_ff @(posedge i_clock) begin
    if (push && !i_reset && !i_flush) begin
      if (w_prior) fifo[1][w_ptr] <= rq[0].push_data;
      else if (!w_prior && push2) fifo[1][w_ptr] <= rq[1].push_data;
    end
  end
  assign rq[0].pop_index = {r_ptr, r_prior};
  assign rq[1].pop_index = r_prior ? {r_ptr_2, 1'b0} : {r_ptr, 1'b1};
  logic cycle;
  logic [1:0] push_cycle;
  always_ff@(posedge i_clock)begin
    if(i_reset) cycle <= 0;
    else if((w_ptr == NUM/2 - 1) && (w_prior && push || push2) && !i_flush) cycle <= ~cycle;
  end
  assign push_cycle[0] = cycle;
  assign push_cycle[1] = (w_ptr == NUM/2-1) && (w_prior && push2) ? ~cycle : cycle;
  assign rq[0].push_index = {push_cycle[0], w_ptr, w_prior};
  assign rq[1].push_index = w_prior ? {push_cycle[1], w_ptr_2, 1'b0} : {push_cycle[1], w_ptr, 1'b1};
endmodule
