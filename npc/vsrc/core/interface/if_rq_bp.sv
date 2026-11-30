interface if_rq_bp ();
  logic [31:0] pc;
  logic [31:0] next_pc;
  bp::info_group_t prediction;
  modport out(output pc, input next_pc, prediction);
  modport in(input pc, output next_pc, prediction);
endinterface
