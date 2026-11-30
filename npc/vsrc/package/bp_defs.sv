package bp;
  localparam int PHT_NUM = 1024;
  typedef logic [$clog2(PHT_NUM)-1:0] pht_index_t;
  typedef struct packed{
    pht_index_t pht_index;
    logic pred_taken;
    logic [31:0] pred_pc;
  }info_t;
  typedef struct packed{
    logic valid;
    logic pred_taken, taken, jal, jalr, pred_err, branch;
    pht_index_t pht_index;
    logic [31:0] pc, upc;
    logic call, ret;
  }result_t;
  typedef struct packed{
    logic valid;
    logic [31:0] pc;
    logic taken;
  }update_bht_t;
  typedef struct packed{
    logic valid;
    pht_index_t index;
    logic taken;
  }update_pht_t;
  typedef struct packed{
    logic valid;
    logic [31:0] pc;
    logic [31:0] upc;
  }update_btb_t;
  typedef struct packed{
    info_t [1:0] d;
    logic [1:0] inst_valid;
  }info_group_t;


endpackage
