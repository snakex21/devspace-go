@echo off
rem Runs the pinned Zig 0.15.2 from tools\ (not committed; see tools\TOOLCHAIN.md).
set "ZIG=%~dp0tools\zig-x86_64-windows-0.15.2\zig.exe"
if not exist "%ZIG%" (
  echo Zig 0.15.2 not found in %~dp0tools\. See tools\TOOLCHAIN.md.
  exit /b 1
)
"%ZIG%" %*
