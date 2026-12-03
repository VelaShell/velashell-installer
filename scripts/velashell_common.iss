; 离线安装包(velashell.iss)与在线安装器(velashell-online.iss)共用的部分。
; 主脚本在 #include 本文件之前必须先定义:
;   AppVersionValue  写进 AppVersion 与注册表的版本号;离线包是固定字符串,在线安装器是 {code:GetLatestVersion}
;
; 设计要点:
;   · self-contained 发布,自带 .NET 运行时,不装任何运行库、不注册服务、不改 PATH。
;   · 允许覆盖升级:用户数据在 %USERPROFILE%\.velashell,不在安装目录;正在运行的 VelaShell
;     (含隔离插件的 VelaShell.PluginHost)由 Restart Manager 提示关闭。
;   · 卸载删除整个安装目录(应用内更新器的暂存/备份目录也在里面),保留 %USERPROFILE%\.velashell。
;     正因为会整个删除,安装目录只能是空文件夹或原来的 VelaShell 目录,不能是磁盘根目录。
;   · 默认装到剩余空间最大的固定磁盘的 \VelaShell,而不是 Program Files:应用内更新器是原地换版,
;     需要普通用户对安装目录可写(Program Files 不可写,更新会退化成「请手动下载」)。

[Setup]
AllowNoIcons=yes
AllowUNCPath=no
AppCopyright=© joesdu. All rights reserved.
; 离线包(x64 / arm64)与在线安装器共用同一个 AppId:一台机器上只有一份 VelaShell,
; 用哪个安装包、换哪个架构,都是覆盖同一份安装。
AppId={{1A5B9B66-4B40-490C-BBA7-B89227EAFA78}
AppName=VelaShell
AppPublisher=joesdu
AppPublisherURL=https://github.com/joesdu/VelaShell
AppSupportURL=https://github.com/joesdu/VelaShell/issues
AppUpdatesURL=https://github.com/joesdu/VelaShell/releases
AppVersion={#AppVersionValue}
CloseApplications=yes
RestartApplications=no
Compression=lzma2/ultra64
CompressionThreads=auto
SolidCompression=yes
; 实际默认目录由 InitializeWizard 改成剩余空间最大的固定磁盘上的 \VelaShell;已装过时沿用原目录。
DefaultDirName={sd}\VelaShell
DefaultGroupName=VelaShell
; 选择安装目录页总是显示(Inno 默认在覆盖升级时跳过它):默认值只是建议,用户随时可以改。
; 从「浏览」选中的文件夹会自动补上 \VelaShell(AppendDefaultDirName 默认开启)。
DisableDirPage=no
DisableProgramGroupPage=yes
MinVersion=10.0
OutputDir=..\output\windows
PrivilegesRequired=admin
SetupIconFile=files\velashell\velashell.ico
SetupLogging=yes
ShowLanguageDialog=no
UninstallDisplayIcon={app}\VelaShell.exe
UninstallDisplayName=VelaShell
UsedUserAreasWarning=no
VersionInfoCompany=joesdu
VersionInfoCopyright=© joesdu. All rights reserved.
VersionInfoProductName=VelaShell
WizardStyle=modern dynamic

; 按系统界面语言自动选择(与应用本身支持的五种语言一致),匹配不到时退回第一项英文。
; 语言文件取编译器自带的 Languages\,与编译器版本始终配套(build-velashell.ps1 会联网取最新版 Inno Setup)。
[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
Name: "chinesetraditional"; MessagesFile: "compiler:Languages\ChineseTraditional.isl"
Name: "japanese"; MessagesFile: "compiler:Languages\Japanese.isl"
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"

[CustomMessages]
english.DirIsDriveRoot=VelaShell cannot be installed directly into the root of a drive. Please choose a folder, for example %1.
chinesesimplified.DirIsDriveRoot=不能直接安装到磁盘根目录,请选择一个文件夹,例如 %1。
chinesetraditional.DirIsDriveRoot=不能直接安裝到磁碟根目錄,請選擇一個資料夾,例如 %1。
japanese.DirIsDriveRoot=ドライブのルートには直接インストールできません。%1 のようなフォルダーを選択してください。
korean.DirIsDriveRoot=드라이브 루트에는 직접 설치할 수 없습니다. %1 같은 폴더를 선택하세요.
english.DirNotEmpty=The folder %1 is not empty and does not contain a previous VelaShell installation.%n%nUninstalling VelaShell deletes its whole installation folder, so please choose an empty or new folder.
chinesesimplified.DirNotEmpty=文件夹 %1 不是空的,也不是 VelaShell 原来的安装目录。%n%n卸载 VelaShell 时会删除整个安装目录,请选择一个空文件夹或新文件夹。
chinesetraditional.DirNotEmpty=資料夾 %1 不是空的,也不是 VelaShell 原來的安裝目錄。%n%n解除安裝 VelaShell 時會刪除整個安裝目錄,請選擇一個空資料夾或新資料夾。
japanese.DirNotEmpty=フォルダー %1 は空ではなく、以前の VelaShell のインストール先でもありません。%n%nVelaShell をアンインストールするとインストール先フォルダー全体が削除されるため、空のフォルダーまたは新しいフォルダーを選択してください。
korean.DirNotEmpty=%1 폴더가 비어 있지 않으며 이전 VelaShell 설치 폴더도 아닙니다.%n%nVelaShell을 제거하면 설치 폴더 전체가 삭제되므로 비어 있거나 새 폴더를 선택하세요.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

; 覆盖升级前先清掉随包分发的插件目录:新版删掉或改名的内置插件不能残留下来被继续加载。
; 用户自己装的插件在 %USERPROFILE%\.velashell\plugins,不受影响。
[InstallDelete]
Type: filesandordirs; Name: "{app}\plugins"

[Icons]
Name: "{group}\VelaShell"; Filename: "{app}\VelaShell.exe"; WorkingDir: "{app}"
Name: "{group}\{cm:UninstallProgram,VelaShell}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\VelaShell"; Filename: "{app}\VelaShell.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
Root: "HKLM"; Subkey: "Software\joesdu"; Flags: uninsdeletekeyifempty
Root: "HKLM"; Subkey: "Software\joesdu\VelaShell"; ValueType: string; ValueName: "InstallPath"; ValueData: "{app}"; Flags: uninsdeletekey
Root: "HKLM"; Subkey: "Software\joesdu\VelaShell"; ValueType: string; ValueName: "Version"; ValueData: "{#AppVersionValue}"; Flags: uninsdeletekey

[Run]
; 安装程序以管理员身份运行;完成页上的「运行 VelaShell」必须以原用户身份启动,否则应用会带着管理员权限跑起来。
Filename: "{app}\VelaShell.exe"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,VelaShell}"; Flags: nowait postinstall skipifsilent runasoriginaluser

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
// 本文件的事件函数都用 <event(...)> 声明,主脚本可以再写同名事件的其它实现,
// Inno Setup 会依次调用(NextButtonClick 遇 False、PrepareToInstall 遇非空串即停止)。

const
  DRIVE_FIXED = 3;

function GetDriveType(lpRootPathName: String): Cardinal;
  external 'GetDriveTypeW@kernel32.dll stdcall';

// 剩余空间最大的固定磁盘(跳过 U 盘、光驱、网络映射盘)上的 \VelaShell
function GetDriveWithMostFreeSpace(): String;
var
  Drives: String;
  I: Integer;
  Drive: String;
  BestDrive: String;
  FreeBytes: Int64;
  TotalBytes: Int64;
  MaxFreeBytes: Int64;
begin
  BestDrive := ExtractFileDrive(ExpandConstant('{sd}'));
  MaxFreeBytes := 0;
  Drives := 'CDEFGHIJKLMNOPQRSTUVWXYZ';

  for I := 1 to Length(Drives) do
  begin
    Drive := Copy(Drives, I, 1) + ':';
    if (GetDriveType(Drive + '\') = DRIVE_FIXED) and DirExists(Drive + '\') then
    begin
      if GetSpaceOnDisk64(Drive + '\', FreeBytes, TotalBytes) then
      begin
        Log(Format('驱动器 %s\ 总空间: %d MB, 剩余空间: %d MB', [Drive, TotalBytes div 1048576, FreeBytes div 1048576]));
        if FreeBytes > MaxFreeBytes then
        begin
          MaxFreeBytes := FreeBytes;
          BestDrive := Drive;
        end;
      end;
    end;
  end;

  Result := BestDrive + '\VelaShell';
  Log(Format('选择安装目录: %s (剩余空间: %d MB)', [Result, MaxFreeBytes div 1048576]));
end;

<event('InitializeWizard')>
procedure CommonInitializeWizard;
begin
  // 首次安装才改默认目录;已装过时 Inno 会沿用原目录,命令行给了 /DIR= 时以命令行为准。
  if (WizardForm.PrevAppDir = '') and (ExpandConstant('{param:DIR}') = '') then
    WizardForm.DirEdit.Text := GetDriveWithMostFreeSpace();
end;

// 目录是否为空(不存在也算空)
function IsDirEmpty(const Dir: String): Boolean;
var
  FindRec: TFindRec;
begin
  Result := True;
  if FindFirst(AddBackslash(Dir) + '*', FindRec) then
  try
    repeat
      if (FindRec.Name <> '.') and (FindRec.Name <> '..') then
      begin
        Result := False;
        Exit;
      end;
    until not FindNext(FindRec);
  finally
    FindClose(FindRec);
  end;
end;

// 卸载会整个删除 {app}:不允许装进磁盘根目录,也不允许装进别的非空目录。
// 返回空串表示目录可用,否则是给用户看的原因。
function InstallDirProblem(): String;
var
  Dir: String;
begin
  Result := '';
  Dir := RemoveBackslashUnlessRoot(WizardDirValue);
  if Dir = AddBackslash(ExtractFileDrive(Dir)) then
    Result := FmtMessage(CustomMessage('DirIsDriveRoot'), [AddBackslash(Dir) + 'VelaShell'])
  else if DirExists(Dir) and not IsDirEmpty(Dir) and not FileExists(AddBackslash(Dir) + 'VelaShell.exe') then
    Result := FmtMessage(CustomMessage('DirNotEmpty'), [Dir]);
end;

// 交互安装:在选目录页就拦下
<event('NextButtonClick')>
function CommonNextButtonClick(CurPageID: Integer): Boolean;
var
  Problem: String;
begin
  Result := True;
  if CurPageID = wpSelectDir then
  begin
    Problem := InstallDirProblem();
    if Problem <> '' then
    begin
      SuppressibleMsgBox(Problem, mbError, MB_OK, IDOK);
      Result := False;
    end;
  end;
end;

// 静默安装(/SILENT /DIR=...)也走这一道
<event('PrepareToInstall')>
function CommonPrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := InstallDirProblem();
end;

// 在线安装器解压出来的文件 Inno 事先不知道名单,Restart Manager 认不出谁占着它们;
// 显式登记主程序与它会拉起的子进程,覆盖升级时一并提示关闭。离线包登记了也无妨。
procedure RegisterExtraCloseApplicationsResources;
begin
  RegisterExtraCloseApplicationsResource(ExpandConstant('{app}\VelaShell.exe'));
  RegisterExtraCloseApplicationsResource(ExpandConstant('{app}\VelaShell.PluginHost.exe'));
  RegisterExtraCloseApplicationsResource(ExpandConstant('{app}\VelaShell.ElevatedPty.exe'));
end;

// 安装页不显示逐个文件名:上千个 dll 一闪而过没有意义
<event('CurPageChanged')>
procedure CommonCurPageChanged(CurPageID: Integer);
begin
  if CurPageID = wpInstalling then
    WizardForm.FilenameLabel.Visible := False;
end;

// 注册表值是否指向本次卸载的安装目录(只清理自己的,不动另一份便携版写的同名项)
function PointsIntoApp(const Value: String): Boolean;
begin
  Result := Pos(Uppercase(AddBackslash(ExpandConstant('{app}'))), Uppercase(Value)) > 0;
end;

// 应用运行时按用户设置写进 HKCU 的项:ssh:// sftp:// 协议关联(UrlProtocolRegistration.cs)
// 与开机自启动(StartupRegistration.cs)。程序目录删掉以后,它们只会指向一个不存在的 exe。
procedure RemoveUrlProtocol(const Scheme: String);
var
  Key: String;
  Marker: Cardinal;
  Command: String;
begin
  Key := 'Software\Classes\' + Scheme;
  if RegQueryDWordValue(HKEY_CURRENT_USER, Key, 'VelaShellManaged', Marker) and (Marker = 1)
    and RegQueryStringValue(HKEY_CURRENT_USER, Key + '\shell\open\command', '', Command)
    and PointsIntoApp(Command) then
  begin
    if RegDeleteKeyIncludingSubkeys(HKEY_CURRENT_USER, Key) then
      Log('已移除协议关联 ' + Scheme)
    else
      Log('无法移除协议关联 ' + Scheme);
  end;
end;

procedure RemoveStartupEntry();
var
  RunKey: String;
  Value: String;
begin
  RunKey := 'Software\Microsoft\Windows\CurrentVersion\Run';
  if RegQueryStringValue(HKEY_CURRENT_USER, RunKey, 'VelaShell', Value) and PointsIntoApp(Value) then
  begin
    if RegDeleteValue(HKEY_CURRENT_USER, RunKey, 'VelaShell') then
      Log('已移除开机自启动项')
    else
      Log('无法移除开机自启动项');
  end;
end;

<event('CurUninstallStepChanged')>
procedure CommonCurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    RemoveUrlProtocol('ssh');
    RemoveUrlProtocol('sftp');
    RemoveStartupEntry();
  end;
end;
