$ErrorActionPreference='Stop'
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.ARM64 -property installationPath
Set-Location C:\pi5win\gpubench
@"
@echo off
call "$vs\VC\Auxiliary\Build\vcvarsall.bat" amd64_arm64 >nul
cl /nologo /EHsc /std:c++17 /W4 /O2 /MT /DUNICODE /D_UNICODE apiprobe.cpp /Fe:apiprobe.exe /link /SUBSYSTEM:CONSOLE
"@ | Set-Content build.cmd -Encoding ascii
& cmd.exe /d /c build.cmd
"exit $LASTEXITCODE"
