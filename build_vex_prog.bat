@echo off
set DIR=%~dp0
set RISCV=C:\riscv-gcc\xpack-riscv-none-elf-gcc-15.2.0-1\bin

echo =============================================
echo  Build: multitask_vex (VexRiscv firmware)
echo =============================================

echo [1/4] Compiling start_vex.s + multitask_vex.c ...
%RISCV%\riscv-none-elf-gcc -march=rv32i_zicsr -mabi=ilp32 ^
  -Wl,-Bstatic,-T,"%DIR%sections_vex.lds",--strip-debug ^
  -ffreestanding -nostdlib ^
  -O1 ^
  -o "%DIR%multitask_vex_fw.elf" ^
  "%DIR%start_vex.s" ^
  "%DIR%multitask_vex.c" ^
  -lgcc
if errorlevel 1 ( echo [ERROR] Compile failed & pause & exit /b 1 )

echo [2/4] ELF to binary...
%RISCV%\riscv-none-elf-objcopy -O binary ^
  "%DIR%multitask_vex_fw.elf" "%DIR%multitask_vex_fw.bin"
if errorlevel 1 ( echo [ERROR] objcopy failed & pause & exit /b 1 )

echo [3/4] binary to firmware.hex...
python "%DIR%makehex.py" "%DIR%multitask_vex_fw.bin" 8192 > "%DIR%firmware.hex"
if errorlevel 1 ( echo [ERROR] makehex.py failed & pause & exit /b 1 )

echo [4/4] Generating firmware_init.vh...
python "%DIR%makrom.py" "%DIR%firmware.hex" 8192 > "%DIR%firmware_init.vh"
if errorlevel 1 ( echo [ERROR] makrom.py failed & pause & exit /b 1 )

echo Done!
dir "%DIR%multitask_vex_fw.elf" "%DIR%multitask_vex_fw.bin" "%DIR%firmware.hex"
echo.
echo  Next: build_vex_fpga.bat
echo =============================================
