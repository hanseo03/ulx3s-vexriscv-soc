@echo off
set DIR=%~dp0

echo =============================================
echo  Generating VexRiscv.v (run once)
echo =============================================

where sbt >nul 2>&1
if errorlevel 1 (
    echo [ERROR] sbt not found. Install from https://www.scala-sbt.org/download.html
    pause
    exit /b 1
)

if not exist "%DIR%VexRiscv" (
    echo [1/3] Cloning VexRiscv repo...
    git clone --depth=1 https://github.com/SpinalHDL/VexRiscv.git "%DIR%VexRiscv"
    if errorlevel 1 (
        echo [ERROR] git clone failed.
        pause
        exit /b 1
    )
) else (
    echo [1/3] VexRiscv repo already exists - skipping
)

echo [2/3] Copying GenMyVexRiscv.scala...
copy "%DIR%GenMyVexRiscv.scala" "%DIR%VexRiscv\src\main\scala\vexriscv\demo\GenMyVexRiscv.scala" >nul
if errorlevel 1 (
    echo [ERROR] Copy failed
    pause
    exit /b 1
)

echo [3/3] Running sbt to generate VexRiscv.v (first run takes 5-10 min)...
cd /d "%DIR%VexRiscv"
sbt "runMain vexriscv.demo.GenMyVexRiscv"
if errorlevel 1 (
    echo [ERROR] VexRiscv.v generation failed!
    pause
    exit /b 1
)
cd /d "%DIR%"

if exist "%DIR%VexRiscv\VexRiscv.v" (
    copy "%DIR%VexRiscv\VexRiscv.v" "%DIR%VexRiscv.v" >nul
    copy "%DIR%VexRiscv\VexRiscv.v_toplevel_RegFilePlugin_regFile.bin" "%DIR%VexRiscv.v_toplevel_RegFilePlugin_regFile.bin" >nul
    echo.
    echo =============================================
    echo  Done! VexRiscv.v generated.
    echo  Next: build_vex_prog.bat then build_vex_fpga.bat
    echo =============================================
) else (
    echo [ERROR] VexRiscv.v not found in expected location.
    pause
    exit /b 1
)

pause
