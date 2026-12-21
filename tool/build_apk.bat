@echo off
REM ============================================================
REM  橘岁满 · 一键构建 Release APK
REM  绕开中文路径（默认项目）导致的 AOT/NDK 失败：
REM  先把源码同步到 ASCII 临时目录构建，再拷回 docs\
REM ============================================================
setlocal

set FLUTTER=E:\Tools\flutter\bin\flutter.bat
set SDKDIR=E:\Tools\flutter
set SRC=%~dp0..
set DST=%TEMP%\jusuiman_release_build

REM 更新清单地址
set MANIFEST=https://wbapp-65302wnp36sclejfniaetn.apps.workbuddy.host/download/flutter/version.json?sharecode=7KGWZ2PCFG

echo [1/4] 准备 ASCII 构建目录...
if exist "%DST%\lib" rmdir /s /q "%DST%\lib"
if exist "%DST%\android" rmdir /s /q "%DST%\android"
if exist "%DST%\assets" rmdir /s /q "%DST%\assets"
if exist "%DST%\test" rmdir /s /q "%DST%\test"
if not exist "%DST%" mkdir "%DST%"

echo [2/4] 同步源码（lib / android / assets / web / 配置）...
xcopy /s /e /y /q "%SRC%lib" "%DST%\lib" >nul
xcopy /s /e /y /q "%SRC%android" "%DST%\android" >nul
if exist "%SRC%assets" xcopy /s /e /y /q "%SRC%assets" "%DST%\assets" >nul
if exist "%SRC%web" xcopy /s /e /y /q "%SRC%web" "%DST%\web" >nul
if exist "%SRC%test" xcopy /s /e /y /q "%SRC%test" "%DST%\test" >nul
copy /y "%SRC%pubspec.yaml" "%DST%\pubspec.yaml" >nul
REM pubspec.lock 若存在则同步
if exist "%SRC%pubspec.lock" copy /y "%SRC%pubspec.lock" "%DST%\pubspec.lock" >nul
if exist "%SRC%analysis_options.yaml" copy /y "%SRC%analysis_options.yaml" "%DST%\analysis_options.yaml" >nul
if exist "%SRC%.metadata" copy /y "%SRC%.metadata" "%DST%\.metadata" >nul

echo [3/4] 构建 release APK（arm64）...
cd /d "%DST%"
call "%FLUTTER%" build apk --release --target-platform android-arm64 --dart-define=JUSUIMAN_UPDATE_MANIFEST_URL="%MANIFEST%"
if errorlevel 1 (
  echo [错误] 构建失败
  exit /b 1
)

echo [4/4] 拷贝 APK 到 docs\...
if not exist "%SRC%docs" mkdir "%SRC%docs"
copy /y "%DST%\build\app\outputs\flutter-apk\app-release.apk" "%SRC%docs\jusuiman.apk"

echo.
echo 完成：%SRC%docs\jusuiman.apk
pause
