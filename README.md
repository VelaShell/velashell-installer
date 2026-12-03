# velashell-installer

[VelaShell](https://github.com/joesdu/VelaShell) 的 Windows exe 安装包,基于 [Inno Setup](https://jrsoftware.org/isinfo.php)。

## 产物

构建输出到仓库外的 `..\output\windows\`:

| 文件 | 说明 |
|---|---|
| `VelaShell-<版本>-win-x64-setup.exe` | 离线安装包,带完整程序,不需要联网 |
| `VelaShell-<版本>-win-arm64-setup.exe` | 离线安装包(ARM64) |
| `VelaShell-<版本>-online-setup.exe` | 在线安装器,几 MB,x64 / ARM64 通用 |

在线安装器按本机原生架构选择 `win-arm64` 或 `win-x64`,读取**它对应那一版** Release 上的 `latest.json`(应用内自更新用的同一份清单),核对清单里的版本号与标签和安装器一致后,下载对应架构的便携包,按清单里的 sha256 校验后解压安装。`VelaShell-1.9.5-online-setup.exe` 什么时候运行装的都是 1.9.5,文件名与装上的版本始终一致。

版本号在 `-FromZip` 时取自文件名,否则取 `-Version`,再否则取 VelaShell 仓库 `Directory.Build.props` 的 `<Version>`。在线安装器还需要 Release 标签,默认等于版本号;标签带 `v` 前缀时用 `-Tag v1.2.3` 给出。

## 构建

需要 PowerShell 7。Inno Setup 不用手工安装:脚本会查询 [jrsoftware/issrc](https://github.com/jrsoftware/issrc/releases) 的最新 Release,核对 sha256 与 Authenticode 签名后,以便携模式装进 `.tools\innosetup-<版本>\`(当前用户,不需要管理员),之后复用缓存;联网失败时用缓存里最新的一份。

```powershell
# 两个离线包 + 在线安装器,程序文件取自 Release 上的便携包(不需要 .NET SDK)
.\build-velashell.ps1 -FromZip D:\dl\VelaShell-1.9.5-win-x64.zip, D:\dl\VelaShell-1.9.5-win-arm64.zip

# 只出 1.9.5 的在线安装器
.\build-velashell.ps1 -Kind online -Version 1.9.5

# 本机 dotnet publish 后打包(VelaShell 仓库默认在 ..\VelaShell)
.\build-velashell.ps1 -Version 1.2.3 -StrongNameKey D:\keys\VelaShell.snk
```

本机发布与 CI 用同一条 `dotnet publish` 命令(self-contained、不出 pdb)。Release 配置需要强名称密钥 `VelaShell\src\VelaShell.snk`;本机没有时用 `-StrongNameKey` 指定,脚本会临时复制过去、结束后删除。

发版时由 VelaShell 主仓库的 `.github/workflows/release.yml` 自动调用:Windows 任务打完便携包后检出本仓库(默认 `main`,可用仓库变量 `VELASHELL_INSTALLER_REF` 换成标签或提交),以 `-FromZip` 和 `-Tag <Release 标签>` 打出三个安装包并随便携包一起挂到 Release。所以推到 `main` 的改动会直接用于下一次发版。设置了环境变量 `GITHUB_TOKEN` 时,查询 Inno Setup 最新版会带上它,避免 runner 共用 IP 撞上匿名 API 的频率限制。

请在 PowerShell 提示符下直接运行脚本;经 `pwsh -File` 调用时,`-FromZip` 这类数组参数传不进来。

## 安装行为

- 选择安装目录的页面每次都显示。首次安装的默认位置是剩余空间最大的固定磁盘下的 `\VelaShell`;不默认装进 Program Files,因为应用内更新器是原地换版,需要普通用户对安装目录可写。
- 可以覆盖升级:用户数据在 `%USERPROFILE%\.velashell`,不在安装目录。正在运行的 VelaShell 会提示关闭。
- 卸载删除整个安装目录,保留 `%USERPROFILE%\.velashell`;同时清理应用写进 HKCU 的 `ssh://` / `sftp://` 协议关联和开机自启动项(只清理指向本安装目录的)。
- 因为卸载会删除整个安装目录,不允许安装到磁盘根目录,也不允许安装到别的软件的非空目录。
- 界面语言(英、简中、繁中、日、韩)跟随系统。

在线安装器额外支持 `/RELEASEBASE=<地址>`,用来换成镜像站或内网文件服务器,要求路径结构与 GitHub Release 一致:`<根>/download/<标签>/latest.json` 与 `<根>/download/<标签>/<文件名>`。Inno Setup 的标准参数(`/SILENT`、`/VERYSILENT`、`/DIR=`、`/TASKS=`、`/LOG=` 等)都可以用。

## 文件

| 文件 | 内容 |
|---|---|
| `velashell.iss` | 离线安装包(每个架构编一次) |
| `velashell-online.iss` | 在线安装器 |
| `scripts/velashell_common.iss` | 两者共用的设置、页面检查与卸载清理 |
| `build-velashell.ps1` | 构建脚本 |

安装包没有代码签名,用户运行时会看到 SmartScreen 提示。
