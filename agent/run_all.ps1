# Idea2PCB 离线自测入口（兼容 Windows PowerShell 5.1 启动；本身不调用模型、不需要密钥）
# 四套 selftest 脚本使用 PowerShell 7 语法并声明 #requires -Version 7.0：
#   - 若当前已是 PowerShell 7+：直接依次运行四套自测，最后再跑一次行为级检查；
#   - 若当前是 Windows PowerShell 5.1 但本机装有 pwsh：自动改用 pwsh 运行；
#   - 若没有 pwsh：打印安装命令与降级替代方案（不以旧版本硬跑，避免误报失败）。
# 一条命令能看到行为级红灯：末尾会跑 agent/check_chat_behavior.ps1 并把红灯逐条打出来
# （历史日志的既存红灯不在这里判失败，只负责照出来；要卡门禁请单独跑该脚本看退出码）。
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$needPwshMsg = '四套 selftest 需要 PowerShell 7（pwsh），当前为 Windows PowerShell ' + $PSVersionTable.PSVersion.ToString() + '。'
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
    'agent/selftest_report.ps1',
    'agent/selftest_behavior.ps1'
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

# 行为级基线：把红灯直接打在一条命令的输出里（结果写到临时文件，不动 output/ 里的既有证据）
$behaviorOut = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_behavior_runall_' + $PID + '.json')
Write-Output '=== agent/check_chat_behavior.ps1（行为级检查：红灯照实列出） ==='
& $runner -NoProfile -File (Join-Path $repoRoot 'agent/check_chat_behavior.ps1') -Out $behaviorOut
$behaviorExit = $LASTEXITCODE
Write-Output ("[run_all] 行为级检查退出码 {0}（0=无红灯 / 1=有红灯；红灯是历史日志既存问题，要卡门禁请单独跑并看退出码）" -f $behaviorExit)
Write-Output ("[run_all] 本次行为检查快照：{0}" -f $behaviorOut)

Write-Output '[run_all] 四套离线自测全部通过（需求卡 22 + BOM 17 + 出厂报告 27 + 行为级检查器自测；每套的实际项数以末尾那行 N passed 为准）'
exit 0