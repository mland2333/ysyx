#include "cpu.h"
#include "sim.h"
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <debug/disasm.h>
#include <debug/log.h>
#include <device/device.h>
#include <sched.h>
#include <sdb.h>
#include <sys/wait.h>
#include <unistd.h>
#include <utils.h>

SIM_STATE cmd_c(Sdb *sdb, char *args) { return sdb->exec(-1); }
SIM_STATE cmd_si(Sdb *sdb, char *args) {
  SIM_STATE sim_state;
  int n = args == nullptr ? 1 : atoi(strtok(args, " "));
  return sdb->exec(n);
}
SIM_STATE cmd_q(Sdb *sdb, char *args) { return SIM_STATE::QUIT; }
SIM_STATE cmd_x(Sdb *sdb, char *args) {
  char *arg1 = strtok(args, " ");
  char *arg2 = args + strlen(arg1) + 1;
  int n = atoi(arg1);
  uint32_t addr;
  sscanf(arg2, "%x", &addr);
  for (int i = 0; i < n; i++) {
    printf("(0x%x) = 0x%x\n", addr + i * 4, sdb->mem_read(addr + i * 4));
  }
  return SIM_STATE::NORMAL;
}
SIM_STATE cmd_p(Sdb *sdb, char *args) { return SIM_STATE::NORMAL; }
SIM_STATE cmd_info(Sdb *sdb, char *args) {
  sdb->cpu_display();
  return SIM_STATE::NORMAL;
}
void Sdb::init() {
  sdb_map_["c"] = cmd_c;
  sdb_map_["si"] = cmd_si;
  sdb_map_["q"] = cmd_q;
  sdb_map_["x"] = cmd_x;
  sdb_map_["p"] = cmd_p;
  sdb_map_["info"] = cmd_info;
}

Sdb::Sdb(Args &args_, Sim *sim_, Memory *mem_)
    : args(args_), sim(sim_), mem(mem_) {
  init();
  if (args.is_itrace)
    itrace = new Itrace;
  if (args.is_ftrace)
    ftrace = new Ftrace(args.image);
  if (args.is_diff) {
    const Area *area = mem_->find_area_has_image();
    diff = new Diff(area, &sim->cpu);
    const char *ref = std::getenv("NEMU_REF_SO");
    diff->init_difftest(ref ? ref : diff_file, 1234);
  }
  if (args.is_vga)
    init_vga();
  rtc_begin = Utils::get_time();
}
void Sdb::perf() {
  if (sim->GET_MEMBER(TOP_PREFIX, flush))
    flush_num++;
  // if(sim->GET_MEMBER(TOP_PREFIX, mibuffer__DOT__count) == 0) ibuf_empty++;
  // if(sim->GET_MEMBER(TOP_PREFIX, mibuffer__DOT__full) &&
  // !sim->top->rootp->__PVT__ysyx_24110006__DOT__top__DOT__ibuffer_vr_idu->ready)
  // ibuf_full++; if(sim->GET_MEMBER(TOP_PREFIX, mrob__DOT__count) == 64)
  // rob_full++;
}
SIM_STATE Sdb::exec_once() {
  SIM_STATE state = sim->exec_once();
  if(state == SIM_STATE::QUIT) return state;
  perf();
  if (args.is_itrace && is_time_to_trace) {
    itrace->trace(sim->cpu.pc, sim->cpu.inst);
    /* if (args.is_ftrace) ftrace->trace(pc, sim->get_upc(), sim->is_jump()); */
    is_time_to_trace = false;
  }
  if (args.is_diff && diff_retire_count) {
    if (!diff->difftest_step(diff_retire_count))
      state = SIM_STATE::DIFF_FAILURE;
    diff_retire_count = 0;
  }
  if (args.is_vga)
    if (device_update() == -1)
      state = SIM_STATE::QUIT;
  if (sim->GET_MEMBER(TOP_PREFIX, retire_valid)) {
    if (sim->GET_MEMBER(TOP_PREFIX, retire_valid) == 1)
      inst_num++;
    else
      inst_num += 2;
    single_inst_clk = 0;
  } else
    single_inst_clk++;
  if (single_inst_clk >= 10000)
    state = SIM_STATE::TIMEOUT;
  clk_num++;

  return state;
}
int pid_num = 0;
pid_t pids[2] = {};
volatile sig_atomic_t wake_up = 0;
void wakeup_handler(int sig) { wake_up = 1; }
SIM_STATE Sdb::exec(uint32_t n) {
  for (int i = 0; i < n; i++) {

    pid_t pid;
    if (args.replay && clk_num % 50000 == 0) {
      pid = fork();
      if (pid == 0) {
        signal(SIGUSR1, wakeup_handler);
        while (!wake_up) {
          pause();
        }
        sim->open_wave("npc.fst");
        while (i < n) {
          SIM_STATE sim_state = exec_once();
          if (sim_state != SIM_STATE::NORMAL) {
            sim->~Sim();
            _exit(0);
          }
        }
      } else {
        if (pid_num == 0) {
          pid_num++;
          pids[0] = pid;
        } else if (pid_num == 1) {
          pid_num++;
          pids[1] = pids[0];
          pids[0] = pid;
        } else if (pid_num == 2) {
          kill(pids[1], SIGKILL);
          pids[1] = pids[0];
          pids[0] = pid;
        }
      }
    }
    SIM_STATE sim_state = exec_once();
    if (sim_state != SIM_STATE::NORMAL) {
      if (!args.replay) return sim_state;
      if (sim_state == SIM_STATE::QUIT && !args.is_gtk) {
        if (pid_num == 1)
          kill(pids[0], SIGKILL);
        else {
          kill(pids[1], SIGKILL);
          kill(pids[0], SIGKILL);
        }
      } else {
        if (pid_num == 1)
          kill(pids[0], SIGUSR1);
        else {
          kill(pids[1], SIGUSR1);
          kill(pids[0], SIGKILL);
        }
        wait(NULL);
      }
      return sim_state;
    }
  }
  return SIM_STATE::NORMAL;
}

void Sdb::welcome() {

  Log("Build time: %s, %s", __TIME__, __DATE__);
  printf("Welcome to npc\n");
  printf("For help, type \"help\"\n");
}

uint64_t Sdb::get_rtc() { return Utils::get_time() - rtc_begin; }

int Sdb::run() {
  char args_[32];
  char *cmd;
  char *strend;
  std::string line;
  SIM_STATE result = SIM_STATE::NORMAL;
  if (args.is_batch) {
    result = cmd_c(this, nullptr);
  } else {
    std::cout << "(npc) ";
    while (getline(std::cin, line)) {
      strcpy(args_, line.c_str());
      strend = args_ + strlen(args_);
      cmd = strtok(args_, " ");
      char *sdb_args = cmd + strlen(cmd) + 1;
      if (sdb_args >= strend)
        sdb_args = nullptr;
      uint64_t now = Utils::get_time();
      result = sdb_map_[cmd](this, sdb_args);
      // perf.timer += Utils::get_time() - now;
      if (result != SIM_STATE::NORMAL) {
        break;
      }
      std::cout << "(npc) ";
    }
  }
  std::cout << "inst_num = " << inst_num << " clk_num = " << clk_num << '\n';
  std::cout << "ipc = " << (double)inst_num / (double)clk_num << '\n';
  std::cout << "flush_num = " << flush_num << '\n';
  std::cout << "ibuffer_empty_num = " << ibuf_empty << '\n';
  std::cout << "ibuffer_full_num = " << ibuf_full << '\n';
  std::cout << "rob_full_num = " << rob_full << '\n';
  switch (result) {
  case SIM_STATE::QUIT:
    if (sim->cpu.gpr[10] == 0)
      Log("npc: %s at pc = 0x%08x", ANSI_FMT("HIT GOOD TRAP", ANSI_FG_GREEN),
          sim->cpu.pc);
    else
      Log("npc: %s at pc = 0x%08x", ANSI_FMT("HIT BAD TRAP", ANSI_FG_RED),
          sim->cpu.pc);
    break;
  case SIM_STATE::TIMEOUT:
    Log("npc: %s at pc = 0x%08x", ANSI_FMT("TIMEOUT", ANSI_FG_RED),
        sim->cpu.pc);
    break;
  default:
    Log("npc: %s at pc = 0x%08x", ANSI_FMT("HIT BAD TRAP", ANSI_FG_RED),
        sim->cpu.pc);
    break;
  }

  return args.is_batch && (result != SIM_STATE::QUIT || sim->cpu.gpr[10] != 0);
}

Sdb::~Sdb() {
  // if (args.is_perf) perf.print_summary();
  if (args.is_ftrace)
    delete ftrace;
  if (args.is_itrace)
    delete itrace;
  if (args.is_diff)
    delete diff;
}
