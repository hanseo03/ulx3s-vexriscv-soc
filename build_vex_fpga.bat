@echo off
set DIR=%~dp0

if not exist "%DIR%simpleuart.v" (
    echo [ERROR] simpleuart.v not found in %DIR%
    pause
    exit /b 1
)

if not exist "%DIR%VexRiscv.v" (
    echo [ERROR] VexRiscv.v not found. Run get_vexriscv.bat first.
    pause
    exit /b 1
)

if not exist "%DIR%firmware.hex" (
    echo [ERROR] firmware.hex not found. Run build_vex_prog.bat first.
    pause
    exit /b 1
)

echo ============================================================
echo  VexRiscv FPGA Build
echo ============================================================

echo [1/3] Yosys synthesis...
cd /d "%DIR%"
yosys -l "%DIR%vexriscv_yosys.log" ^
    -p "hierarchy -top top_vex" ^
    -p "synth_ecp5 -json %DIR%vexriscv.json" ^
    top_vex.v ^
    attosoc_vex.v ^
    VexRiscv.v ^
    simpleuart.v
if errorlevel 1 (
    echo [ERROR] Synthesis failed! Check vexriscv_yosys.log
    pause
    exit /b 1
)

echo [2/3] nextpnr place and route (LFE5U-12)...
nextpnr-ecp5 ^
    --12k ^
    --package CABGA381 ^
    --json "%DIR%vexriscv.json" ^
    --lpf-allow-unconstrained ^
    --lpf "%DIR%ulx3s_12k.lpf" ^
    --textcfg "%DIR%vexriscv.config"
if errorlevel 1 (
    echo [ERROR] Place and route failed!
    pause
    exit /b 1
)

echo [3/3] ecppack bitstream...
ecppack "%DIR%vexriscv.config" "%DIR%vexriscv.bit"
if errorlevel 1 (
    echo [ERROR] ecppack failed!
    pause
    exit /b 1
)

echo.
echo ============================================================
echo  Done! vexriscv.bit ready.
echo.
echo  Upload:
echo    1. Replug USB (DFU mode)
echo    2. dfu-util -a 0 -D %DIR%vexriscv.bit
echo    3. dfu-util -d 1d50:614b -S 5033413336330006 -a 0 -e
echo ============================================================
pause
