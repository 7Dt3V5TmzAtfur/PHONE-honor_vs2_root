@echo off
REM ============================================================
REM  HONOR Magic Vs2 - 一键恢复 Root（双击运行）
REM  前提：手机用 USB 连电脑，已开启 USB 调试
REM  耗时：约 3 分钟
REM ============================================================
setlocal
cd /d "%~dp0"

set ADB=adb
set SERIAL=A6PE023909000586

echo ============================================
echo   HONOR Magic Vs2 - Root 恢复
echo ============================================
echo.

REM --- 检查 adb ---
where %ADB% >nul 2>&1
if errorlevel 1 (
  echo [ERROR] 找不到 adb 命令
  echo         请确认 adb 已加入 PATH，或把 adb.exe 放到本脚本同目录
  pause
  exit /b 1
)

echo [1/5] 检查设备连接...
%ADB% devices | findstr /C:"%SERIAL%" >nul
if errorlevel 1 (
  echo [ERROR] 未找到设备 %SERIAL%
  echo         请确认：1^) USB 线已连接  2^) USB调试已开启  3^) 手机上点了"允许"
  %ADB% devices
  pause
  exit /b 1
)
echo       设备已连接

echo.
echo [2/5] 检查系统版本...
for /f "tokens=*" %%i in ('%ADB% -s %SERIAL% shell getprop ro.build.version.incremental') do set VER=%%i
for /f "tokens=*" %%i in ('%ADB% -s %SERIAL% shell uname -r') do set KERNEL=%%i
echo       系统: %VER%
echo       内核: %KERNEL%
echo.
echo %KERNEL% | findstr /C:"5.10.226-android12-9-gd118e0c61d77" >nul
if errorlevel 1 (
  echo [WARNING] 内核不匹配！
  echo           预期: 5.10.226-android12-9-gd118e0c61d77
  echo           实际: %KERNEL%
  echo           继续可能失败或崩溃。
  pause
)

echo.
echo [3/5] 检查是否已有 root...
%ADB% -s %SERIAL% shell su -c id 2>nul | findstr /C:"uid=0" >nul
if not errorlevel 1 (
  echo       已有 root，跳过 exploit
  goto :harden
)
echo       无 root，准备运行 exploit

echo.
echo [4/5] 运行 GhostLock（约3分钟，请勿拔线/锁屏）...
if not exist ghostlock\setup.sh (
  echo       解包 ghostlock...
  tar xzf files\ghostlock-v0.3.2-H80GT.tar.gz
  if errorlevel 1 (
    echo [ERROR] 解包失败，请确认 files\ghostlock-v0.3.2-H80GT.tar.gz 存在
    pause
    exit /b 1
  )
)
cd ghostlock
sh setup.sh %SERIAL%
cd ..
if errorlevel 1 (
  echo.
  echo [WARNING] setup.sh 返回非0，可能失败
  echo           请查看输出，或重试一次
)

echo.
echo [5/5] 验证 root...
%ADB% -s %SERIAL% shell su -c id 2>nul | findstr /C:"uid=0" >nul
if errorlevel 1 (
  echo [FAILED] 仍未获得 root
  echo          1^) 重试一次
  echo          2^) 若设备重启了，等启动完成后再跑本脚本
  pause
  exit /b 1
)
echo       OK: root 已获得

:harden
echo.
echo ============================================
echo   执行系统加固（OTA/广告/扫描）
echo ============================================
if exist tools\harden.sh (
  %ADB% -s %SERIAL% push tools\harden.sh /data/local/tmp/harden.sh >nul
  %ADB% -s %SERIAL% shell "su -c 'sh /data/local/tmp/harden.sh'"
) else (
  echo [WARN] 找不到 tools\harden.sh，跳过加固
)

echo.
echo ============================================
echo   完成！
echo ============================================
echo.
pause
