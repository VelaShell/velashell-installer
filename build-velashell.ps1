# VelaShell Windows 安装包构建脚本(在 Windows 上运行)
#
# 产出(..\output\windows\):
#   VelaShell-<版本>-win-x64-setup.exe     离线安装包,带完整程序
#   VelaShell-<版本>-win-arm64-setup.exe   离线安装包,带完整程序
#   VelaShell-<版本>-online-setup.exe      在线安装器,x64/ARM64 通用,运行时下载这一版对应架构的便携包
#
# 版本号:-FromZip 时取自文件名(几个包必须是同一版本),否则取 -Version,再否则取 VelaShell 仓库
#   Directory.Build.props 的 <Version>。在线安装器还要 Release 标签(-Tag),默认等于版本号;
#   标签带 v 前缀时(如 v1.2.3)用 -Tag 给出。
#
# 编译器:不需要手工安装 Inno Setup。脚本查询 GitHub 上 jrsoftware/issrc 的最新 Release,
#   按本机架构选版本(64 位系统含 ARM64 用 x64 版,32 位系统用 x86 版),核对 GitHub 给出的 sha256
#   与 Authenticode 签名后,以便携模式静默装进 .tools\innosetup-<版本>\(当前用户、不弹 UAC、
#   不写注册表),以后复用缓存。联网失败时退回 .tools 里最新的一份。-IsccPath 可指定现成的 ISCC.exe
#   (那份 Inno Setup 需带 Languages\ 目录)。
#
# 离线包的程序来源二选一:
#   默认         本机 dotnet publish,参数与 CI(.github/workflows/release.yml)完全相同。
#                Release 配置要强名称密钥 VelaShell\src\VelaShell.snk(CI 从 secret 还原);
#                本机没有时用 -StrongNameKey 指定一份,脚本复制过去、结束后删掉。
#   -FromZip     直接用 Release 上的便携包 VelaShell-<版本>-win-<arch>.zip,不需要 .NET SDK 和密钥,
#                版本号与架构从文件名读出。
# 在线安装器不需要程序文件,只要图标。
#
# 用法(在 PowerShell 7 提示符下直接运行;经 pwsh -File 调用时数组参数传不进来):
#   .\build-velashell.ps1                                     # 两个离线包 + 在线安装器
#   .\build-velashell.ps1 -Kind online -Version 1.9.5         # 只出 1.9.5 的在线安装器
#   .\build-velashell.ps1 -Kind offline -Arch arm64 -Version 1.2.3 -StrongNameKey D:\keys\VelaShell.snk
#   .\build-velashell.ps1 -Kind offline -FromZip D:\dl\VelaShell-1.9.5-win-x64.zip, D:\dl\VelaShell-1.9.5-win-arm64.zip
param(
    [ValidateSet('offline', 'online')]
    [string[]]$Kind = @('offline', 'online'),

    [ValidateSet('x64', 'arm64')]
    [string[]]$Arch = @('x64', 'arm64'),

    [string]$Version,

    [string]$Tag,

    [string]$VelaShellRoot = (Join-Path $PSScriptRoot '..\VelaShell'),

    [string]$StrongNameKey,

    [string[]]$FromZip,

    [string]$IsccPath
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest 的进度条会把下载拖慢一个数量级

# 与 release.yml 的 VERSION_TAG_PATTERN 相同:不收构建元数据(+...),版本号会原样进文件名
$versionPattern = '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$'
$filesRoot = Join-Path $PSScriptRoot 'files\velashell'
$toolsRoot = Join-Path $PSScriptRoot '.tools'
$outputDir = Join-Path $PSScriptRoot '..\output\windows'

# ---------------------------------------------------------------------------
# Inno Setup:联网取最新版,缓存到 .tools\innosetup-<版本>
# ---------------------------------------------------------------------------
function Test-InnoSetupDir([string]$dir) {
    (Test-Path (Join-Path $dir 'ISCC.exe')) -and (Test-Path (Join-Path $dir 'Languages\ChineseSimplified.isl'))
}

function Get-CachedInnoSetup {
    if (-not (Test-Path $toolsRoot)) { return $null }
    Get-ChildItem $toolsRoot -Directory -Filter 'innosetup-*' |
        Where-Object { Test-InnoSetupDir $_.FullName } |
        Sort-Object { [version]($_.Name -replace '^innosetup-', '') } -Descending |
        Select-Object -First 1
}

function Get-InnoSetup {
    if ($IsccPath) {
        if (-not (Test-Path $IsccPath)) { throw "未找到 $IsccPath" }
        if (-not (Test-InnoSetupDir (Split-Path $IsccPath -Parent))) {
            throw "$IsccPath 所在目录缺少 Languages\ 语言文件(手工精简过的 Inno Setup 不行,去掉 -IsccPath 让脚本自动下载)"
        }
        return (Resolve-Path $IsccPath).Path
    }

    # GitHub Actions 的 runner 共用出口 IP,匿名 API 每小时 60 次的额度可能被别人用光;
    # 有 GITHUB_TOKEN(CI 里传 github.token)就带上,额度按令牌算。令牌只发给 api.github.com。
    $headers = @{ 'User-Agent' = 'velashell-installer-build'; 'Accept' = 'application/vnd.github+json' }
    if ($env:GITHUB_TOKEN) { $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN" }
    try {
        $release = Invoke-RestMethod 'https://api.github.com/repos/jrsoftware/issrc/releases/latest' `
            -Headers $headers -TimeoutSec 30
    } catch {
        $cached = Get-CachedInnoSetup
        if ($cached) {
            Write-Warning "查询最新版 Inno Setup 失败($($_.Exception.Message)),改用缓存 $($cached.Name)"
            return Join-Path $cached.FullName 'ISCC.exe'
        }
        throw "查询最新版 Inno Setup 失败,且 .tools 里没有缓存: $($_.Exception.Message)"
    }

    if ($release.tag_name -notmatch '^is-(\d+)_(\d+)_(\d+)$') { throw "认不出 Inno Setup 的版本标签: $($release.tag_name)" }
    $isVersion = "$($Matches[1]).$($Matches[2]).$($Matches[3])"
    $dir = Join-Path $toolsRoot "innosetup-$isVersion"
    if (Test-InnoSetupDir $dir) {
        Write-Host "-- Inno Setup $isVersion(缓存)" -ForegroundColor DarkGray
        return Join-Path $dir 'ISCC.exe'
    }

    # 64 位 Windows(含 ARM64,x64 版在 ARM64 上走仿真,压缩库用的是 Arm64EC 原生版)用 x64 版
    $edition = if ([Environment]::Is64BitOperatingSystem) { 'x64' } else { 'x86' }
    $asset = $release.assets | Where-Object { $_.name -eq "innosetup-$isVersion-$edition.exe" } | Select-Object -First 1
    if (-not $asset) { throw "Inno Setup $isVersion 的 Release 里没有 $edition 版安装程序" }

    Write-Host "-- 下载 Inno Setup $isVersion ($edition)" -ForegroundColor Yellow
    $download = Join-Path ([IO.Path]::GetTempPath()) "velashell-$($asset.name)"
    try {
        Invoke-WebRequest $asset.browser_download_url -OutFile $download -TimeoutSec 600
        if ($asset.digest -match '^sha256:([0-9a-f]{64})$') {
            $actual = (Get-FileHash $download -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($actual -ne $Matches[1]) { throw "Inno Setup 安装程序的 sha256 与 GitHub 记录不符: $actual" }
        } else {
            Write-Warning 'GitHub 没有给出该附件的 sha256,只核对签名'
        }
        $signature = Get-AuthenticodeSignature $download
        if ($signature.Status -ne 'Valid') { throw "Inno Setup 安装程序签名无效: $($signature.Status)" }
        if ($signature.SignerCertificate.Subject -notmatch 'Pyrsys B\.V\.') {
            Write-Warning "Inno Setup 安装程序的签名者变了: $($signature.SignerCertificate.Subject)"
        }

        New-Item -ItemType Directory -Force $toolsRoot | Out-Null
        if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
        $log = Join-Path $toolsRoot "innosetup-$isVersion-install.log"
        $proc = Start-Process $download -Wait -PassThru -ArgumentList @(
            '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CURRENTUSER', '/PORTABLE=1', '/NOICONS',
            "/DIR=`"$dir`"", "/LOG=`"$log`"")
        if ($proc.ExitCode -ne 0 -or -not (Test-InnoSetupDir $dir)) {
            throw "Inno Setup 便携安装失败(退出码 $($proc.ExitCode)),日志: $log"
        }
    } finally {
        Remove-Item $download -Force -ErrorAction SilentlyContinue
    }
    return Join-Path $dir 'ISCC.exe'
}

function Invoke-Iscc([string]$iscc, [string]$scriptName, [hashtable]$environment = @{}) {
    foreach ($k in $environment.Keys) { Set-Item "Env:$k" $environment[$k] }
    try {
        & $iscc /Qp (Join-Path $PSScriptRoot $scriptName)
        if ($LASTEXITCODE -ne 0) { throw "ISCC 编译 $scriptName 失败,退出码 $LASTEXITCODE" }
    } finally {
        foreach ($k in $environment.Keys) { Remove-Item "Env:$k" -ErrorAction SilentlyContinue }
    }
}

function Reset-Payload([string]$a) {
    $dir = Join-Path $filesRoot "win-$a"
    if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
    New-Item -ItemType Directory -Force $dir | Out-Null
    return $dir
}

# ---------------------------------------------------------------------------
# 版本号与标签:在下载编译器之前就定下来,参数不对尽早失败
# ---------------------------------------------------------------------------
$zipEntries = @()
foreach ($zip in $FromZip) {
    $name = [IO.Path]::GetFileNameWithoutExtension($zip)
    if ($name -cnotmatch '^VelaShell-(?<ver>.+)-win-(?<arch>x64|arm64)$') {
        throw "文件名应形如 VelaShell-1.2.3-win-x64.zip: $zip"
    }
    # 先存下来:下一次 -match / -notmatch 会覆盖 $Matches
    $entry = [pscustomobject]@{ Path = $zip; Version = $Matches.ver; Arch = $Matches.arch }
    if ($entry.Version -cnotmatch $versionPattern) { throw "文件名里的版本号不合法: $zip" }
    $zipEntries += $entry
}
if ($zipEntries) {
    $zipVersions = @($zipEntries.Version | Sort-Object -Unique)
    if ($zipVersions.Count -gt 1) { throw "-FromZip 的几个包版本不一致: $($zipVersions -join ', ')" }
    if ($Version -and ($Version -creplace '^v', '') -cne $zipVersions[0]) {
        throw "-Version $Version 与压缩包的版本 $($zipVersions[0]) 不一致"
    }
    $Version = $zipVersions[0]
}
if (-not $Version) {
    $props = Join-Path $VelaShellRoot 'Directory.Build.props'
    if (-not (Test-Path $props)) { throw "未找到 $props,请用 -Version 指定版本号" }
    [xml]$propsXml = Get-Content $props
    $Version = ($propsXml.Project.PropertyGroup.Version | Where-Object { $_ } | Select-Object -First 1)
    if (-not $Version) { throw '未能从 Directory.Build.props 读到 <Version>,请用 -Version 指定' }
}
$Version = $Version -creplace '^v', ''
if ($Version -cnotmatch $versionPattern) { throw "版本号不合法: $Version(形如 1.2.3 或 1.2.3-beta.1,不能带 +构建元数据)" }
if (-not $Tag) { $Tag = $Version }
if ($Tag -cne $Version -and $Tag -cne "v$Version") { throw "标签 $Tag 与版本号 $Version 对不上(应为 $Version 或 v$Version)" }

New-Item -ItemType Directory -Force $filesRoot | Out-Null
$icon = Join-Path $VelaShellRoot 'src\VelaShell\Assets\velashell.ico'
if (Test-Path $icon) {
    Copy-Item $icon (Join-Path $filesRoot 'velashell.ico') -Force
} elseif (-not (Test-Path (Join-Path $filesRoot 'velashell.ico'))) {
    throw "未找到图标: $icon"
}

$iscc = Get-InnoSetup
Write-Host "== 编译器 $iscc" -ForegroundColor Cyan

if ($Kind -contains 'offline') {
    if ($zipEntries) {
        foreach ($entry in $zipEntries) {
            $dir = Reset-Payload $entry.Arch
            Write-Host "-- 解包 $($entry.Path)" -ForegroundColor Yellow
            Expand-Archive -Path $entry.Path -DestinationPath $dir -Force
            if (-not (Test-Path (Join-Path $dir 'VelaShell.exe'))) { throw "压缩包里没有 VelaShell.exe: $($entry.Path)" }
            Write-Host "-- 编译离线安装包 $Version (win-$($entry.Arch))" -ForegroundColor Yellow
            Invoke-Iscc $iscc 'velashell.iss' @{ APPVERSION = $Version; APPARCH = $entry.Arch }
        }
    } else {
        $VelaShellRoot = (Resolve-Path $VelaShellRoot).Path
        $project = Join-Path $VelaShellRoot 'src\VelaShell\VelaShell.csproj'
        if (-not (Test-Path $project)) { throw "未找到 VelaShell 项目: $project" }

        $snk = Join-Path $VelaShellRoot 'src\VelaShell.snk'
        $copiedSnk = $false
        if (-not (Test-Path $snk)) {
            if (-not $StrongNameKey) {
                throw "Release 构建需要强名称密钥 $snk。用 -StrongNameKey 指定一份,或用 -FromZip 打包 Release 上的便携包。"
            }
            Copy-Item $StrongNameKey $snk
            $copiedSnk = $true
        }
        try {
            foreach ($a in $Arch) {
                $dir = Reset-Payload $a
                Write-Host "-- dotnet publish win-$a ($Version)" -ForegroundColor Yellow
                # 与 release.yml 的 build-windows 同一条命令:self-contained、不出 pdb。
                # 刻意不加 PublishSingleFile:隔离插件的 VelaShell.PluginHost 需要磁盘上真实的可执行体。
                dotnet publish $project -c Release -r "win-$a" -o $dir `
                    -p:Version=$Version -p:SelfContained=true -p:DebugType=None --nologo -v minimal
                if ($LASTEXITCODE -ne 0) { throw "dotnet publish 失败: win-$a" }
                Get-ChildItem $dir -Recurse -File -Filter '*.pdb' | Remove-Item -Force
                Write-Host "-- 编译离线安装包 $Version (win-$a)" -ForegroundColor Yellow
                Invoke-Iscc $iscc 'velashell.iss' @{ APPVERSION = $Version; APPARCH = $a }
            }
        } finally {
            if ($copiedSnk) { Remove-Item $snk -Force -ErrorAction SilentlyContinue }
        }
    }
}

if ($Kind -contains 'online') {
    Write-Host "-- 编译在线安装器 $Version(标签 $Tag)" -ForegroundColor Yellow
    Invoke-Iscc $iscc 'velashell-online.iss' @{ APPVERSION = $Version; APPTAG = $Tag }
}

Write-Host "安装包已输出到 $((Resolve-Path $outputDir).Path)" -ForegroundColor Green
