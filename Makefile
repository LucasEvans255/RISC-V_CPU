RISCV_PREFIX ?= riscv64-unknown-elf-
LINUX_CROSS ?= riscv64-linux-gnu-
CC := $(RISCV_PREFIX)gcc
OBJCOPY := $(RISCV_PREFIX)objcopy
OBJDUMP := $(RISCV_PREFIX)objdump

VERILATOR := verilator
GTKWAVE := gtkwave
PYTHON := python3

BUILD_DIR := build
OBJ_DIR := $(BUILD_DIR)/obj
SW_DIR := sw
RTL_DIR := rtl
TB_DIR := tb

PROG ?= $(SW_DIR)/c/hello.c
CRT0 := $(SW_DIR)/common/crt0.s
LD_SCRIPT := $(SW_DIR)/common/link.ld

CFLAGS := -march=rv32ima_zicsr_zifencei -mabi=ilp32 -O1 -g \
	-nostdlib -ffreestanding -Wall -Wextra \
	-T $(LD_SCRIPT)

RTL_SCRS := $(RTL_DIR)/pkg/rv32i_pkg.sv \
						$(wildcard $(RTL_DIR)/core/*.sv) \
						$(wildcard $(RTL_DIR)/mem/*.sv) \
						$(wildcard $(RTL_DIR)/soc/*.sv)

TB_TOP := soc_tb
TB_SCRS := $(TB_DIR)/soc/$(TB_TOP).sv

VFLAGS := --binary --trace --trace-structs -Wall -Wno-fatal -j 0 \
				 -Mdir $(OBJ_DIR) -I$(RTL_DIR)/pkg \
				 --top-module $(TB_TOP)

FW_TOP     := fw_tb
FW_TB_SCRS := $(TB_DIR)/soc/$(FW_TOP).sv
FW_OBJ_DIR := $(BUILD_DIR)/fw_obj
MAX_CYCLES ?= 250000

FREERTOS_DIR := $(SW_DIR)/freertos/FreeRTOS-Kernel
FREERTOS_PORT := $(FREERTOS_DIR)/portable/GCC/RISC-V
FREERTOS_SRCS := \
	$(SW_DIR)/freertos/crt0.s \
	$(SW_DIR)/freertos/main.c \
	$(FREERTOS_DIR)/tasks.c \
	$(FREERTOS_DIR)/list.c \
	$(FREERTOS_DIR)/queue.c \
	$(FREERTOS_DIR)/portable/MemMang/heap_4.c \
	$(FREERTOS_PORT)/port.c \
	$(FREERTOS_PORT)/portASM.S

FREERTOS_CFLAGS := $(CFLAGS) \
	-I$(SW_DIR)/freertos \
	-I$(FREERTOS_DIR)/include \
	-I$(FREERTOS_PORT) \
	-I$(FREERTOS_PORT)/chip_specific_extensions/RV32I_CLINT_no_extensions

LINUX_DIR := $(SW_DIR)/linux
OPENSBI_DIR := $(LINUX_DIR)/opensbi
VIRT_DTS := $(LINUX_DIR)/virt.dts
VIRT_DTB := $(LINUX_DIR)/virt.dtb
OPENSBI_BIN := $(OPENSBI_DIR)/build/platform/generic/firmware/fw_jump.bin
FW_TEXT_START ?= 0x80000000
FW_JUMP_ADDR ?= 0x80400000
FW_JUMP_FDT_ADDR=0x83e00000

KERNEL_DIR := $(LINUX_DIR)/linux
KERNEL_IMG := $(KERNEL_DIR)/arch/riscv/boot/Image
COMBINED_BIN := $(BUILD_DIR)/combined.bin

.PHONY: all sw lint sim wave clean sim-sw run freertos dtb opensbi linux

all: sim

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

sw: $(BUILD_DIR)
	$(CC) $(CFLAGS) $(CRT0) $(PROG) -o $(BUILD_DIR)/prog.elf
	$(OBJDUMP) -d -M numeric,no-aliases $(BUILD_DIR)/prog.elf > $(BUILD_DIR)/prog.dump
	$(OBJCOPY) -O binary $(BUILD_DIR)/prog.elf $(BUILD_DIR)/prog.bin
	$(PYTHON) scripts/bin2hex.py $(BUILD_DIR)/prog.bin $(BUILD_DIR)/prog.hex

lint:
	$(VERILATOR) --lint-only -Wall -Wno-fatal -I$(RTL_DIR)/pkg $(RTL_SCRS) $(TB_SCRS)

sim:
	mkdir -p $(BUILD_DIR)
	$(VERILATOR) $(VFLAGS) $(RTL_SCRS) $(TB_SCRS)
	./$(OBJ_DIR)/V$(TB_TOP)

sim-sw:
	sw sim

wave:
	@if [ -f $(BUILD_DIR)/wave.fst ]; then \
		$(GTKWAVE) $(BUILD_DIR)/wave.fst $(shell [ -f $(TB_DIR)/waves/default.gtkw ] && echo $(TB_DIR)/waves/default.gtkw) & \
	elif [ -f $(TB_DIR)/waves/default.gtkw ]; then \
		$(GTKWAVE) $(BUILD_DIR)/wave.vcd $(TB_DIR)/waves/default.gtkw & \
	else \
		$(GTKWAVE) $(BUILD_DIR)/wave.vcd & \
	fi

unit: $(BUILD_DIR)
	$(VERILATOR) --binary --trace -Wall -Wno-fatal -j 0 --Mdir $(BUILD_DIR)/unit_$(TB) \
		-I$(RTL_DIR)/pkg $(RTL_DIR)/pkg/rv32i_pkg.sv $(MOD) $(TB_DIR)/unit/$(TB).sv \
		--top-module $(TB)
	./$(BUILD_DIR)/unit_$(TB)/V$(TB)

run: sw
	$(VERILATOR) --binary --trace --trace-structs -Wall -Wno-fatal -j 0 \
		-Mdir $(FW_OBJ_DIR) -I$(RTL_DIR)/pkg \
		--top-module $(FW_TOP) $(RTL_SCRS) $(FW_TB_SCRS)
	./$(FW_OBJ_DIR)/V$(FW_TOP) +MAX_CYCLES=$(MAX_CYCLES)

freertos: $(BUILD_DIR)
	$(CC) $(FREERTOS_CFLAGS) $(FREERTOS_SRCS) -lgcc -o $(BUILD_DIR)/prog.elf
	$(OBJDUMP) -d -M numeric,no-aliases $(BUILD_DIR)/prog.elf > $(BUILD_DIR)/prog.dump
	$(OBJCOPY) -O binary $(BUILD_DIR)/prog.elf $(BUILD_DIR)/prog.bin
	$(PYTHON) scripts/bin2hex.py $(BUILD_DIR)/prog.bin $(BUILD_DIR)/prog.hex
	$(VERILATOR) --binary --trace --trace-structs -Wall -Wno-fatal -j 0 \
		-Mdir $(FW_OBJ_DIR) -I$(RTL_DIR)/pkg \
		--top-module $(FW_TOP) $(RTL_SCRS) $(FW_TB_SCRS)
	./$(FW_OBJ_DIR)/V$(FW_TOP) +MAX_CYCLES=$(MAX_CYCLES)

dtb: $(VIRT_DTS)
	dtc -I dts -O dtb -o $(VIRT_DTB) $(VIRT_DTS)

opensbi: $(BUILD_DIR) dtb
	$(MAKE) -C $(OPENSBI_DIR) \
		CROSS_COMPILE=$(LINUX_CROSS) \
		PLATFORM=generic \
		PLATFORM_RISCV_XLEN=32 \
		PLATFORM_RISCV_ISA=rv32ima_zicsr_zifencei \
		FW_TEXT_START=$(FW_TEXT_START) \
		FW_JUMP_ADDR=$(FW_JUMP_ADDR) \
		FW_JUMP_FDT_ADDR=$(FW_JUMP_FDT_ADDR) \
		FW_FDT_PATH=$(abspath $(VIRT_DTB)) \
		-j$$(nproc)
	$(PYTHON) scripts/bin2hex.py $(OPENSBI_BIN) $(BUILD_DIR)/prog.hex
	$(VERILATOR) --binary --trace --trace-structs -Wall -Wno-fatal -j 1 \
		-Mdir $(FW_OBJ_DIR) -I$(RTL_DIR)/pkg \
		--top-module $(FW_TOP) $(RTL_SCRS) $(FW_TB_SCRS)
	./$(FW_OBJ_DIR)/V$(FW_TOP) +MAX_CYCLES=$(MAX_CYCLES)

TRACE ?= 1
ifeq ($(TRACE),1)
  LINUX_TRACE_FLAGS := --trace-fst --trace-structs
else
  LINUX_TRACE_FLAGS :=
endif

linux: $(BUILD_DIR) dtb
	@test -f $(KERNEL_IMG) || (echo "Missing $(KERNEL_IMG) — build the kernel first!" && exit 1)
	$(MAKE) -C $(OPENSBI_DIR) \
		CROSS_COMPILE=$(LINUX_CROSS) \
		PLATFORM=generic \
		PLATFORM_RISCV_XLEN=32 \
		PLATFORM_RISCV_ISA=rv32ima_zicsr_zifencei \
		FW_TEXT_START=$(FW_TEXT_START) \
		FW_JUMP_ADDR=$(FW_JUMP_ADDR) \
		FW_JUMP_FDT_ADDR=$(FW_JUMP_FDT_ADDR) \
		FW_FDT_PATH=$(abspath $(VIRT_DTB)) \
		-j$$(nproc)
	dd if=/dev/zero of=$(COMBINED_BIN) bs=1M count=4 status=none
	dd if=$(OPENSBI_BIN) of=$(COMBINED_BIN) conv=notrunc status=none
	cat $(KERNEL_IMG) >> $(COMBINED_BIN)
	$(PYTHON) scripts/bin2hex.py $(COMBINED_BIN) $(BUILD_DIR)/prog.hex
	$(VERILATOR) --binary $(LINUX_TRACE_FLAGS) -Wall -Wno-fatal -j 1 \
		-Mdir $(FW_OBJ_DIR) -I$(RTL_DIR)/pkg \
		--top-module $(FW_TOP) $(RTL_SCRS) $(FW_TB_SCRS)
	./$(FW_OBJ_DIR)/V$(FW_TOP) +MAX_CYCLES=$(MAX_CYCLES)

clean:
	rm -rf $(BUILD_DIR)

