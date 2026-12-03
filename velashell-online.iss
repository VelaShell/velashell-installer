; VelaShell 在线安装器:一个几 MB 的 setup.exe,x64 / ARM64 通用。
;
; 运行时按本机的原生架构(IsArm64)选 win-arm64 或 win-x64,读 GitHub Release 上的 latest.json
; (就是应用内自更新用的那份清单,CI 生成),下载对应架构的最新便携包,按清单里的 sha256 校验后
; 解压安装。安装包本身不随版本变化,不必每次发版都重新编译。
;
; 命令行参数:
;   /RELEASEBASE=<地址>  换一个 Release 根地址(镜像站、内网文件服务器),默认
;                        https://github.com/joesdu/VelaShell/releases。镜像需要保持同样的路径结构:
;                        <根>/latest/download/latest.json 与 <根>/download/<标签>/<文件名>。
;   以及 Inno Setup 的标准参数(/SILENT /VERYSILENT /DIR= /TASKS= /LOG= …)。
;
; 输出:..\output\windows\VelaShell-online-setup.exe(名字不带版本号,挂到 Release 上后
; https://github.com/joesdu/VelaShell/releases/latest/download/VelaShell-online-setup.exe 是固定地址)

#define AppVersionValue "{code:GetLatestVersion}"
#include "scripts\velashell_common.iss"

[Setup]
; AppVerName 在下载清单之前就要用(欢迎页标题),那时还不知道版本号
AppVerName=VelaShell
; 原生 ARM64(含没有 x64 仿真层的 Windows 10 on ARM)装 arm64 版,其余装 x64 版
ArchitecturesAllowed=x64compatible or arm64
ArchitecturesInstallIn64BitMode=x64compatible or arm64
; 解压 .zip 需要完整的 7-Zip 引擎(is7z.dll)
ArchiveExtraction=full
; 下载的包解压后的大致体积,只用于磁盘空间检查与提示
ExtraDiskSpaceRequired=367001600
OutputBaseFilename=VelaShell-online-setup
VersionInfoDescription=VelaShell online installer
VersionInfoVersion={#GetDateTimeString('yyyy/m/d', '.', ':')}.0

[CustomMessages]
english.DownloadCaption=Downloading VelaShell
chinesesimplified.DownloadCaption=正在下载 VelaShell
chinesetraditional.DownloadCaption=正在下載 VelaShell
japanese.DownloadCaption=VelaShell をダウンロードしています
korean.DownloadCaption=VelaShell 다운로드 중
english.DownloadDesc=Getting the latest VelaShell release for %1...
chinesesimplified.DownloadDesc=正在获取适用于 %1 的最新版 VelaShell…
chinesetraditional.DownloadDesc=正在取得適用於 %1 的最新版 VelaShell…
japanese.DownloadDesc=%1 用の最新版 VelaShell を取得しています...
korean.DownloadDesc=%1용 최신 VelaShell을 가져오는 중...
english.ManifestInvalid=Could not read the latest release information: latest.json is malformed or has no package for %1
chinesesimplified.ManifestInvalid=无法读取最新版本信息:latest.json 格式不对,或者其中没有 %1 的安装包
chinesetraditional.ManifestInvalid=無法讀取最新版本資訊:latest.json 格式不對,或者其中沒有 %1 的安裝套件
japanese.ManifestInvalid=最新リリースの情報を読み取れませんでした。latest.json の形式が正しくないか、%1 用のパッケージがありません
korean.ManifestInvalid=최신 릴리스 정보를 읽을 수 없습니다. latest.json 형식이 잘못되었거나 %1용 패키지가 없습니다

[Files]
; 准备页点「安装」时下载到 {tmp}\VelaShell.zip(见 OnlineNextButtonClick),这里只负责解压。
; 解压出的每个文件都照常计入卸载日志。
Source: "{tmp}\VelaShell.zip"; DestDir: "{app}"; Flags: external extractarchive ignoreversion recursesubdirs createallsubdirs

[Code]
const
  DefaultReleaseBase = 'https://github.com/joesdu/VelaShell/releases';

var
  DownloadPage: TDownloadWizardPage;
  LatestVersion: String;
  LatestTag: String;
  AssetName: String;
  AssetSha256: String;

// AppVersion / 注册表 Version 用;下载清单之前为空
function GetLatestVersion(Param: String): String;
begin
  Result := LatestVersion;
end;

// 按本机原生架构选包:ARM64 机器装原生 arm64 版,不走 x64 仿真
function TargetRid(): String;
begin
  if IsArm64 then
    Result := 'win-arm64'
  else
    Result := 'win-x64';
end;

function ReleaseBase(): String;
begin
  Result := Trim(ExpandConstant('{param:RELEASEBASE}'));
  if Result = '' then
    Result := DefaultReleaseBase;
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
end;

// ---------------------------------------------------------------------------
// latest.json 的最小解析:只认 CI 生成的那几个字段(scripts/ci/release-manifest.sh),
//   { "version": "1.9.5", "tag": "1.9.5",
//     "assets": { "win-x64": { "name": "...zip", "sha256": "...", "size": 123 }, ... }, ... }
// 取到的值一律按白名单校验,再拼进下载地址。
// ---------------------------------------------------------------------------

function IsJsonSpace(C: Char): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #13) or (C = #10);
end;

// 从 StartPos 起找 "Key":,返回值的起始位置;找不到返回 0
function JsonValuePos(const Json, Key: String; StartPos: Integer): Integer;
var
  P: Integer;
  I: Integer;
begin
  Result := 0;
  P := Pos('"' + Key + '"', Copy(Json, StartPos, Length(Json)));
  if P = 0 then
    Exit;
  I := StartPos + P - 1 + Length(Key) + 2;
  while (I <= Length(Json)) and IsJsonSpace(Json[I]) do
    I := I + 1;
  if (I > Length(Json)) or (Json[I] <> ':') then
    Exit;
  I := I + 1;
  while (I <= Length(Json)) and IsJsonSpace(Json[I]) do
    I := I + 1;
  if I <= Length(Json) then
    Result := I;
end;

// 字符串值(这里要的字段都不含转义字符,含转义的值会被后面的白名单拒掉)
function JsonString(const Json, Key: String; StartPos: Integer): String;
var
  P: Integer;
  Rest: String;
  Q: Integer;
begin
  Result := '';
  P := JsonValuePos(Json, Key, StartPos);
  if (P = 0) or (Json[P] <> '"') then
    Exit;
  Rest := Copy(Json, P + 1, Length(Json));
  Q := Pos('"', Rest);
  if Q > 0 then
    Result := Copy(Rest, 1, Q - 1);
end;

function IsTokenChar(C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or ((C >= '0') and (C <= '9'))
    or (C = '.') or (C = '-') or (C = '_');
end;

// 与应用内更新器(UpdateManifest)同一条规矩:附件名、标签只收字母、数字与 . - _
function IsSafeToken(const S: String): Boolean;
var
  I: Integer;
begin
  Result := (Length(S) > 0) and (Length(S) <= 128);
  for I := 1 to Length(S) do
    if not IsTokenChar(S[I]) then
      Result := False;
end;

function IsSha256Hex(const S: String): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 64;
  for I := 1 to Length(S) do
    if not (((S[I] >= '0') and (S[I] <= '9')) or ((LowerCase(S[I]) >= 'a') and (LowerCase(S[I]) <= 'f'))) then
      Result := False;
end;

// 读清单并取出本机架构的包;任何一处不对都抛异常(消息给用户看)
procedure ReadManifest(const FileName: String);
var
  Raw: AnsiString;
  Json: String;
  AssetsPos: Integer;
  RidPos: Integer;
  ObjEnd: Integer;
  Obj: String;
  Rid: String;
begin
  Rid := TargetRid();
  if not LoadStringFromFile(FileName, Raw) then
    RaiseException(FmtMessage(CustomMessage('ManifestInvalid'), [Rid]));
  Json := String(Raw);

  LatestVersion := JsonString(Json, 'version', 1);
  LatestTag := JsonString(Json, 'tag', 1);
  AssetsPos := JsonValuePos(Json, 'assets', 1);
  RidPos := 0;
  if AssetsPos > 0 then
    RidPos := JsonValuePos(Json, Rid, AssetsPos);
  AssetName := '';
  AssetSha256 := '';
  if (RidPos > 0) and (Json[RidPos] = '{') then
  begin
    // 每个架构的条目是一层不嵌套的对象,到第一个 } 为止
    ObjEnd := Pos('}', Copy(Json, RidPos, Length(Json)));
    if ObjEnd > 0 then
    begin
      Obj := Copy(Json, RidPos, ObjEnd);
      AssetName := JsonString(Obj, 'name', 1);
      AssetSha256 := LowerCase(JsonString(Obj, 'sha256', 1));
    end;
  end;

  Log(Format('latest.json: version=%s tag=%s %s=%s sha256=%s', [LatestVersion, LatestTag, Rid, AssetName, AssetSha256]));

  if not IsSafeToken(LatestVersion) or not IsSafeToken(LatestTag) or not IsSafeToken(AssetName)
    or not IsSha256Hex(AssetSha256)
    or (Pos('VelaShell-', AssetName) <> 1)
    or (Copy(AssetName, Length(AssetName) - Length(Rid) - 4 + 1, Length(Rid) + 4) <> Rid + '.zip') then
  begin
    LatestVersion := '';
    RaiseException(FmtMessage(CustomMessage('ManifestInvalid'), [Rid]));
  end;
end;

<event('InitializeWizard')>
procedure OnlineInitializeWizard;
begin
  DownloadPage := CreateDownloadPage(CustomMessage('DownloadCaption'),
    FmtMessage(CustomMessage('DownloadDesc'), [TargetRid()]), nil);
  DownloadPage.ShowBaseNameInsteadOfUrl := True;
end;

// 在准备页点「安装」时下载:先取清单,再按清单里的 sha256 下载并校验对应架构的包。
// 静默安装也会经过这里;失败时返回 False,静默模式下安装程序随即中止。
<event('NextButtonClick')>
function OnlineNextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID <> wpReady then
    Exit;

  DownloadPage.Clear;
  DownloadPage.Add(ReleaseBase() + '/latest/download/latest.json', 'latest.json', '');
  DownloadPage.Show;
  try
    try
      DownloadPage.Download;
      ReadManifest(ExpandConstant('{tmp}\latest.json'));
      DownloadPage.Clear;
      DownloadPage.Add(ReleaseBase() + '/download/' + LatestTag + '/' + AssetName, 'VelaShell.zip', AssetSha256);
      DownloadPage.Download;
    except
      if DownloadPage.AbortedByUser then
        Log('用户取消了下载')
      else
        SuppressibleMsgBox(AddPeriod(GetExceptionMessage), mbCriticalError, MB_OK, IDOK);
      Result := False;
    end;
  finally
    DownloadPage.Hide;
  end;
end;
