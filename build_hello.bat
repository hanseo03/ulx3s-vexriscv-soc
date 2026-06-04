@echo off
set DIR=%~dp0
set RISCV=C:\Users\khsab\Downloads\xpack-riscv-none-elf-gcc-15.2.0-1-win32-x64\xpack-riscv-none-elf-gcc-15.2.0-1\bin

echo =============================================
echo  Build: hello_vex (CPU basic test)
echo =============================================

echo [1/3] Compiling...
%RISCV%\riscv-none-elf-gcc -march=rv32i_zicsr -mabi=ilp32 ^
  -Wl,-Bstatic,-T,"%DIR%sections_vex.lds",--strip-debug ^
  -ffreestanding -nostdlib ^
  -O1 ^
  -o "%DIR%hello_vex_fw.elf" ^
  "%DIR%start_simple.s" ^
  "%DIR%hello_vex.c" ^
  -lgcc
if errorlevel 1 ( echo [ERROR] Compile failed & pause & exit /b 1 )

echo [2/3] ELF to binary...
%RISCV%\riscv-none-elf-objcopy -O binary ^
  "%DIR%hello_vex_fw.elf" "%DIR%hello_vex_fw.bin"
if errorlevel 1 ( echo [ERROR] objcopy failed & pause & exit /b 1 )

echo [3/3] binary to firmware.hex...
python "%DIR%makehex.py" "%DIR%hello_vex_fw.bin" 8192 > "%DIR%firmware.hex"
if errorlevel 1 ( echo [ERROR] makehex.py failed & pause & exit /b 1 )

echo [4/4] Generating firmware_init.vh...
python "%DIR%makrom.py" "%DIR%firmware.hex" 8192 > "%DIR%firmware_init.vh"
if errorlevel 1 ( echo [ERROR] makrom.py failed & pause & exit /b 1 )

echo Done! firmware_init.vh ready. Run build_vex_fpga.bat next.
echo =============================================
