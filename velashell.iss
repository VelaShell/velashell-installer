; VelaShell 离线安装包:x64 / arm64 各编一个,安装包里带着完整程序,不需要联网。
; 一般不直接编译本脚本,而是跑同目录的 build-velashell.ps1(负责 dotnet publish、铺 files\、取编译器)。
;
; 参数经环境变量或 ISCC 的 /D 传入:
;   APPVERSION  版本号,如 1.2.3 / 1.2.3-beta.1;留空时取 VelaShell.dll 的四段文件版本。
;   APPARCH     x64(默认)或 arm64,对应 files\velashell\win-x64 / win-arm64 下的发布产物。
;
; 输出:..\output\windows\VelaShell-<版本>-win-<架构>-setup.exe(与 Release 上便携包 VelaShell-<版本>-win-<架构>.zip 同一命名规则)

#ifndef AppVersion
  #define AppVersion GetEnv('APPVERSION')
#endif
#ifndef AppArch
  #define AppArch GetEnv('APPARCH')
#endif
#if AppArch == ""
  #define AppArch "x64"
#endif
#if AppArch != "x64" && AppArch != "arm64"
  #error APPARCH 只能是 x64 或 arm64
#endif

#define Rid "win-" + AppArch
#define PayloadDir "files\velashell\" + Rid

#if !FileExists(AddBackslash(SourcePath) + PayloadDir + "\VelaShell.exe")
  #error 未找到 files\velashell\<rid>\VelaShell.exe,请先运行 build-velashell.ps1(或自行把 dotnet publish 的输出铺到该目录)
#endif

#define ApplicationVersion GetVersionNumbersString(AddBackslash(SourcePath) + PayloadDir + '\VelaShell.dll')
#if AppVersion == ""
  #define AppVersion ApplicationVersion
#endif

#if AppArch == "x64"
  #define ArchAllowed "x64compatible"
#else
  #define ArchAllowed "arm64"
#endif

#define AppVersionValue AppVersion
#include "scripts\velashell_common.iss"

[Setup]
ArchitecturesAllowed={#ArchAllowed}
ArchitecturesInstallIn64BitMode={#ArchAllowed}
OutputBaseFilename=VelaShell-{#AppVersion}-{#Rid}-setup
VersionInfoProductTextVersion={#AppVersion}
VersionInfoVersion={#ApplicationVersion}

[Files]
Source: "{#PayloadDir}\*"; DestDir: "{app}"; Flags: ignoreversion createallsubdirs recursesubdirs
