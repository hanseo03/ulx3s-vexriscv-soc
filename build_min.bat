@echo off
set DIR=%~dp0
set RISCV=C:\riscv-gcc\xpack-riscv-none-elf-gcc-15.2.0-1\bin

echo =============================================
echo  Build: min test (no branch, direct LED write)
echo =============================================

%RISCV%\riscv-none-elf-gcc -march=rv32i_zicsr -mabi=ilp32 ^
  -Wl,-Bstatic,-T,"%DIR%sections_vex.lds",--strip-debug ^
  -ffreestanding -nostdlib ^
  -O1 ^
  -o "%DIR%min_fw.elf" ^
  "%DIR%start_min.s" ^
  -lgcc
if errorlevel 1 ( echo [ERROR] Compile failed & pause & exit /b 1 )

%RISCV%\riscv-none-elf-objcopy -O binary "%DIR%min_fw.elf" "%DIR%min_fw.bin"
python "%DIR%makehex.py" "%DIR%min_fw.bin" 8192 > "%DIR%firmware.hex"
python "%DIR%makrom.py" "%DIR%firmware.hex" 8192 > "%DIR%firmware_init.vh"

echo Done.
