module DOUBLE_PROT_FREE_LIST #(
    WIDTH = 8,
    NUM   = 4
) (
    input i_clock,
    input i_reset,
    input i_flush,
    if_rq_fifo.in rq[2],
    output empty,
    almost_empty,
    full,
    almost_full,
    input rename::free_list_backup_t backup
);
  localparam INDEX = $clog2(NUM);
  logic [1:0][NUM/2-1:0][INDEX-1:0] fifo;

  logic [INDEX-2:0] w_ptr, r_ptr;
  logic [INDEX:0] count;
  logic pop, push, pop2, push2;
  assign pop   = rq[0].pop || rq[1].pop;
  assign push  = rq[0].push || rq[1].push;
  assign pop2  = rq[0].pop && rq[1].pop;
  assign push2 = rq[0].push && rq[1].push;
  logic r_prior, w_prior;  //priority
  always_ff @(posedge i_clock) begin
    if (i_reset) w_prior <= 0;
    else if(i_flush) w_prior <= backup.w_prior;
    else if (push && !push2) w_prior <= ~w_prior;
  end
  always_ff @(posedge i_clock) begin
    if (i_reset) r_prior <= 0;
    else if (i_flush) r_prior <= backup.r_prior;
    else if (pop && !pop2) r_prior <= ~r_prior;
  end

  always_ff @(posedge i_clock) begin
    if (i_reset) count <= NUM;
    else if (i_flush) count <= backup.count;
    else if (pop && push) begin
      count <= ({rq[1].pop, rq[0].pop}=={rq[1].push, rq[0].push}) ? count : pop2 ? count - 1 : count + 1;
    end else if (pop) begin
      count <= pop2 ? count - 2 : count - 1;
    end else if (push) begin
      count <= push2 ? count + 2 : count + 1;
    end
  end

  always_ff @(posedge i_clock) begin
    if (i_reset) w_ptr <= 0;
    else if (i_flush) w_ptr <= backup.w_ptr;
    else if (push) begin
      if (push2 || w_prior) w_ptr <= w_ptr + 1;
    end
  end
  always_ff @(posedge i_clock) begin
    if (i_reset) r_ptr <= 0;
    else if (i_flush) r_ptr <= backup.r_ptr;
    else if (pop) begin
      if (pop2 || r_prior) r_ptr <= r_ptr + 1;
    end
  end
  assign empty = count == 0;
  assign almost_empty = count == 1;
  assign full = count == NUM;
  assign almost_full = count == NUM - 1;

  logic [INDEX-2:0] w_ptr_2, r_ptr_2;
  assign w_ptr_2 = w_ptr + 1;
  assign r_ptr_2 = r_ptr + 1;
  assign rq[0].pop_data = r_prior ? fifo[1][r_ptr] : fifo[0][r_ptr];
  assign rq[1].pop_data = r_prior ? fifo[0][r_ptr_2] : fifo[1][r_ptr];
  always_ff @(posedge i_clock) begin
    for (int i = 0; i < NUM/2; i++) begin
      if (i_reset) fifo[0][i] <= {(INDEX-1)'(i), 1'b0};
      else if (i_flush) fifo[0][i] <= backup.fifo[0][i];
      else if (push) begin
        if (w_prior && push2 && w_ptr_2 == i) fifo[0][i] <= rq[1].push_data;
        else if (!w_prior && w_ptr == i) fifo[0][i] <= rq[0].push_data;
      end
    end
  end
  always_ff @(posedge i_clock) begin
    for (int i = 0; i < NUM/2; i++) begin
      if (i_reset) fifo[1][i] <= {(INDEX-1)'(i), 1'b1};
      else if (i_flush) fifo[1][i] <= backup.fifo[1][i];
      else if (push) begin
        if (w_prior && w_ptr == i) fifo[1][i] <= rq[0].push_data;
        else if (!w_prior && push2 && w_ptr == i) fifo[1][i] <= rq[1].push_data;
      end
    end
  end

endmodule








