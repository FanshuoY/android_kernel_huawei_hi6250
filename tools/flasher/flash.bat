@echo off
setlocal enabledelayedexpansion
title Kirin 659 Kernel Flasher (Phenix SukiSU)

echo ====================================================
echo  HiSilicon Kirin 659 SukiSU Fastboot Flasher
echo ====================================================

where fastboot >nul 2>nul
if %errorlevel% neq 0 (
    echo [!] Error: fastboot is not recognized.
    echo     Install Android Platform Tools and add them to PATH.
    pause
    exit /b 1
)

echo [*] Checking for a device in Fastboot Mode...
for /f "tokens=1" %%d in ('fastboot devices 2^>nul') do (
    set "DEVICE=%%d"
    goto :device_found
)
echo [!] No device detected in Fastboot Mode.
echo     1. Power off the device completely.
echo     2. Hold Volume Down and connect the USB cable.
echo     3. Confirm FASTBOOT ^& RESCUE MODE is visible.
pause
exit /b 1

:device_found
echo [+] Detected device: %DEVICE%

:: Prefer enforcing; drag an image onto this .bat or pass its path to override.
set "TARGET_IMG=%~1"
if not defined TARGET_IMG (
    for %%f in (
        Phenix_SukiSU-enforcing-*.img
        ..\..\out_images\Phenix_SukiSU-enforcing-*.img
        Phenix_SukiSU-permissive-*.img
        ..\..\out_images\Phenix_SukiSU-permissive-*.img
    ) do (
        if not defined TARGET_IMG set "TARGET_IMG=%%~f"
    )
)
if not defined TARGET_IMG (
    echo [!] Error: no Phenix_SukiSU image found.
    echo     Put the image beside this script, or pass its path:
    echo     flash.bat path\to\Phenix_SukiSU-enforcing-*.img
    pause
    exit /b 1
)

echo [*] Target image: %TARGET_IMG%
echo [!] Target partition: kernel (never boot on Kirin 659)
echo.
set /p CONFIRM="Proceed with flashing to 'kernel'? (Y/N): "
if /i not "%CONFIRM%"=="Y" (
    echo Flashing cancelled.
    pause
    exit /b 0
)

echo [*] Flashing to kernel partition...
fastboot flash kernel "%TARGET_IMG%"
if %errorlevel% neq 0 (
    echo [!] Flashing failed. Check the USB connection.
    pause
    exit /b 1
)

echo [+] Flashing complete.
set /p REBOOT_CONF="Reboot system now? (Y/N): "
if /i "%REBOOT_CONF%"=="Y" (
    echo [*] Rebooting...
    fastboot reboot
)
echo [+] Done.
pause
