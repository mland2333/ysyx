# NPC microbench 性能记录

仓库内的 [cpu-tests](tests/cpu-tests/Makefile) 和 [MicroBench](tests/microbench/Makefile) 来自 `NJU-ProjectN/am-kernels@c408823`，其中 MicroBench 包含按子项运行的本地改动。[CPU tests 分支统计](performance/cpu-tests/baseline.csv)

| 微架构 | 输入 | 校验通过 | 退休指令数 | 总周期数 | IPC | 条件分支方向准确率 | 条件分支误判 / 总数 | 全部冲刷 | Scored time (ms) | Total time (ms) | 仿真日志 |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 双发射，局部历史 | test | 10/10 | 511,689 | 1,159,165 | 0.441429 | 86.42% | 14,034 / 103,319 | 30,255 | 794.214 | 1,138.281 | [test](performance/local-history/test.log) |

两组输入使用 RV32I + ILP32、`ARCH=riscv32-npc` 和 `am-kernels@c408823`，从同一 ELF 生成镜像，仅替换 `mainargs`。NPC 以 `-b -p` 运行。校验通过要求各子项报告 Passed，整套报告 MicroBench PASS，仿真以 HIT GOOD TRAP 退出。

当前双发射基线使用 128 项、7 位局部历史的 BHT，1024 项两位计数器的 PHT 和 128 项直接映射 BTB。包含 Store Buffer 和分支预测修复。ELF 的 SHA-256 为 `cd2adfdea77c4c08cd9fccfdf2b77492b740ab3f117ee48d6e4ae761373f73a9`，NPC 仿真器的 SHA-256 为 `920497d8d93ccb581b38b83efcc69accd36a5e38af08a3c1ce64d578addbabfc`。

IPC = 退休指令数 / 总周期数。条件分支误判数为 `pred_wrong + unpred_wrong`，准确率为 1 减去该数与条件分支总数之比。全部冲刷取自 `flush_num`，包括 JAL 和 JALR。两个时间列使用 microbench 输出的目标机计时；总周期数覆盖从启动到退出的整次运行。

## 独立子项并行仿真

在项目根目录运行 `make -C npc parallel SIZE=test`。将 `SIZE` 设为 `train` 可切换输入规模。每个子项启动一个独立的 NPC 进程，所有子项并行运行，主程序收集结果。每次在 `npc/build/performance/parallel/` 下生成独立运行目录、每项日志和 `summary.csv`。使用本工作区的 Capstone 库时，先执行 `export LD_LIBRARY_PATH="$PWD/npc/build/test-baseline/deps/capstone/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"`。

| 微架构 | 输入 | Workers | 通过 | 宿主仿真耗时 (s) | 合计退休指令 | 合计周期 | 加权 IPC | 条件分支方向准确率 | 冲刷 | 明细 |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 双发射，局部历史 | test | 1 | 10/10 | 34.00 | 567,737 | 1,327,342 | 0.427725 | 86.28% | 34,667 | [CSV](performance/parallel/test-btct9w4c.csv) |
| 双发射，局部历史 | test | 6 | 10/10 | 8.41 | 567,737 | 1,327,342 | 0.427725 | 86.28% | 34,667 | [CSV](performance/parallel/test-0s_12hwu.csv) |
| 双发射，局部历史（RAT 和 Store Buffer 修复后） | test | 10 | 10/10 | 8.07 | 567,737 | 1,327,342 | 0.427725 | 86.28% | 34,667 | [CSV](performance/parallel/test-d9b6q7rc.csv) |
| 双发射，局部历史（仓库内源码重新构建） | test | 10 | 10/10 | 7.43 | 567,978 | 1,301,298 | 0.436470 | 86.33% | 34,617 | [CSV](performance/parallel/test-wsoysfhc.csv) |

每项都从复位开始，包含自己的启动、输出和退出开销。宿主耗时从提交仿真任务计到全部回收，排除构建。并行脚本自动将每次的汇总 CSV 归档至 `npc/performance/parallel/`。仓库内源码重新构建的模板镜像与历史镜像哈希不同，跨架构比较请固定镜像和运行方式。

`train` 在修复前通过 8/10 项，详见[整套日志](performance/local-history/train.log)和[并行明细](performance/parallel/train-r71_to57.csv)。RAT 和 Store Buffer 修复后，[qsort](performance/rat-store-buffer/train-qsort.log) 和 [lzip](performance/rat-store-buffer/train-lzip.log) 单独通过差分复测。
