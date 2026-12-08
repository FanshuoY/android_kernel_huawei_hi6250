@echo off
setlocal enabledelayedexpansion
title Kirin 659 Kernel Flasher (Phenix_KSU)

echo ====================================================
echo  HiSilicon Kirin 659 Fastboot Kernel Flasher
echo ====================================================

:: 1. Check fastboot availability
where fastboot >nul 2>nul
if %errorlevel% neq 0 (
    echo [!] Error: fastboot is not recognized as an internal or external command.
    echo     Please install Android Platform Tools and add to PATH.
    pause
    exit /b 1
)

:: 2. Check device
echo [*] Checking for device in Fastboot Mode...
for /f "tokens=1" %%d in ('fastboot devices 2^>nul') do (
    set DEVICE=%%d
    goto :device_found
)

echo [!] No device detected in Fastboot Mode!
echo     1. Power off device completely.
echo     2. Hold Volume Down and connect USB cable.
echo     3. Confirm FASTBOOT ^& RESCUE MODE screen is visible.
pause
exit /b 1

:device_found
echo [+] Detected Fastboot Device: %DEVICE%

:: 3. Find kernel image
set TARGET_IMG=
for %%f in (Phenix_KSU-permissive-*.img) do (
    set TARGET_IMG=%%f
    goto :image_found
)
for %%f in (..\..\out_images\Phenix_KSU-permissive-*.img) do (
    set TARGET_IMG=%%f
    goto :image_found
)

echo [!] Error: Phenix_KSU-permissive-*.img not found!
pause
exit /b 1

:image_found
echo [*] Target Image: %TARGET_IMG%
echo [!] Target Partition: kernel (HiSilicon Kirin 659 mandate)
echo.
set /p CONFIRM="Proceed with flashing to 'kernel' partition? (Y/N): "
if /i not "%CONFIRM%"=="Y" (
    echo Flashing cancelled by user.
    pause
    exit /b 0
)

echo [*] Flashing %TARGET_IMG% to kernel partition...
fastboot flash kernel "%TARGET_IMG%"
if %errorlevel% neq 0 (
    echo [!] Flashing failed! Check cable connection.
    pause
    exit /b 1
)

echo [+] Flashing complete!
set /p REBOOT_CONF="Reboot system now? (Y/N): "
if /i "%REBOOT_CONF%"=="Y" (
    echo [*] Rebooting device...
    fastboot reboot
)

echo [+] Operation finished.
pause
