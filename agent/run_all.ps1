# Idea2PCB 离线自测入口（兼容 Windows PowerShell 5.1 启动；本身不调用模型、不需要密钥）
# 三套 selftest 脚本使用 PowerShell 7 语法并声明 #requires -Version 7.0：
#   - 若当前已是 PowerShell 7+：直接依次运行三套自测；
#   - 若当前是 Windows PowerShell 5.1 但本机装有 pwsh：自动改用 pwsh 运行；
#   - 若没有 pwsh：打印安装命令与降级替代方案（不以旧版本硬跑，避免误报失败）。
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$needPwshMsg = '三套 selftest 需要 PowerShell 7（pwsh），当前为 Windows PowerShell ' + $PSVersionTable.PSVersion.ToString() + '。'
if ($PSVersionTable.PSVersion.Major -lt 7) {
    $pwshCmd = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwshCmd) {
        Write-Output "[提示] $needPwshMsg"
        Write-Output '安装命令（Windows 10/11 自带 winget）：winget install --id Microsoft.PowerShell --source winget'
        Write-Output '官方安装说明：https://learn.microsoft.com/zh-cn/powershell/scripting/install/installing-powershell-on-windows'
        Write-Output '无 pwsh 时可用 README「三条命令跑通」+ 总监结构校验替代（见 README.md 环境段与 evidence/repo_public_verify_20261218.txt）。'
        exit 2
    }
    $runner = $pwshCmd.Source
    Write-Output "[提示] 当前是 Windows PowerShell $($PSVersionTable.PSVersion)；自动改用 pwsh：$runner"
} else {
    $runner = (Get-Process -Id $PID).Path
}

$tests = @(
    'agent/selftest.ps1',
    'agent/selftest_bom.ps1',
    'agent/selftest_report.ps1'
)
$failed = 0
foreach ($t in $tests) {
    Write-Output "=== $t ==="
    & $runner -NoProfile -File (Join-Path $repoRoot $t)
    if ($LASTEXITCODE -ne 0) { $failed++ }
}
if ($failed -gt 0) {
    Write-Output "[run_all] $failed 套自测失败"
    exit 1
}
Write-Output '[run_all] 三套离线自测全部通过（22 + 17 + 27 项）'
exit 0