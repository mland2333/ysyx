# "一生一芯"工程项目

这是"一生一芯"的工程项目. 通过运行
```bash
bash init.sh subproject-name
```
进行初始化, 具体请参考[实验讲义][lecture note].

[lecture note]: https://ysyx.oscc.cc/docs/

## NPC 的 RV32I 测试

`A-ooo` 分支使用仓库内的 `abstract-machine/` 和 `npc/tests/` 构建 RV32I、ILP32 测试。准备 GNU Make、Python 3、Verilator 5（实测 5.025）、Verilator 配套的宿主 C++ 工具链、SDL2 开发库、支持 RISC-V 的 Capstone 5 开发库，以及含 GCC、G++ 和 binutils 的 `riscv64-unknown-elf-` 工具链。将编译器和 Verilator 加入 `PATH`。如果 Verilator 的构建配置启用了 ccache，还需安装 ccache。

在仓库根目录运行：

```bash
export NPC_HOME="$PWD/npc" AM_HOME="$PWD/abstract-machine"
make -C npc
make -C npc/tests/cpu-tests run ARCH=riscv32-npc CROSS_COMPILE=riscv64-unknown-elf- NPCFLAGS="-b --no-replay"
make -C npc parallel SIZE=test
```

Capstone 安装在自定义目录时，构建前将其 `include` 加入 `CPLUS_INCLUDE_PATH`，将其 `lib` 加入 `LIBRARY_PATH` 和 `LD_LIBRARY_PATH`。其中应包含 `capstone/capstone.h`、链接库 `libcapstone.so` 及其运行时 SONAME 对应的文件。

CPU tests 会列出每项的 PASS 或 FAIL。MicroBench 会打印通过数，并将各项性能归档到 `npc/performance/parallel/`。运行较大的输入使用 `make -C npc parallel SIZE=train`。上述命令运行 NPC 自检；启用 NEMU 差分时还需单独构建匹配的 RV32I 参考库，并设置 `NEMU_REF_SO`。
