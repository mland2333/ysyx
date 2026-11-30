package bypass;

  localparam int INT_COUNT = 2;
  localparam int from_lsu = INT_COUNT;
  localparam int from_reg = from_lsu + 1;
  localparam int SRC_COUNT = from_reg + 1;
  typedef struct packed {logic [SRC_COUNT-1:0] loc;} src_loction_single_t;
  typedef struct packed {logic [1:0][SRC_COUNT-1:0] loc;} src_loction_t;
  typedef struct packed {logic [1:0][31:0] d;} src_t;
  typedef struct packed {
    logic valid;
    rf::preg prd;
  } wakeup_t;
  localparam WAKEUP_COUNT = SRC_COUNT - 1;
  typedef struct packed{
    wakeup_t [WAKEUP_COUNT-1:0] d;
  }wakeup_group_t;
endpackage
