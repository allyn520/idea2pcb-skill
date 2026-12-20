#requires -Version 7.0
<#
Idea2PCB 原理图侧最小闭环验证包装脚本（R-4 起：可选后续模块的触发入口）。
R-4 闸门降级（2026-12-19）：本脚本属于「可选后续模块」——只有用户明确说「继续」（要选型 / 做成板子）才触发；
  用户没说要，就不提、不跑。没带 -UserSaidContinue 时脚本直接跳过（退出码 3，不启动 lceda-pro、不读不写任何文件）。

做的事：启动无头会话（lceda-pro open --headless true）→ 把 run_verify.js 原文前加一行「用户已说继续」标记后交给
        lceda-pro invoke → 把输出写到 verify/verify_result.json（UTF-8 无 BOM，期望 verdict = PASS）。

用法（仓库根目录，用户说「继续」之后）：
  pwsh -NoProfile -File verify/run_verify.ps1 -UserSaidContinue
#>
[CmdletBinding()]
param(
    [switch]$UserSaidContinue,
    [string]$ResultPath = 'verify/verify_result.json'
)
$ErrorActionPreference = 'Stop'
if (-not $UserSaidContinue) {
    Write-Output '[跳过] 原理图验证属于可选后续模块：只有用户明确说「继续」才触发；用户没说继续，就不提、不跑。'
    Write-Output '       用户说「继续」后，加 -UserSaidContinue 再运行。'
    exit 3
}
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$openRaw = (& lceda-pro open --headless true 2>$null | Out-String)
$sessionId = $null
try { $sessionId = ($openRaw | ConvertFrom-Json).value.sessionId } catch { }
if (-not $sessionId) { throw "无法从 lceda-pro open 获取 sessionId：$openRaw" }
Write-Output "[session] $sessionId"

$tmpCode = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_sch_' + [guid]::NewGuid().ToString('N') + '.js')
try {
    $src = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'run_verify.js'), [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText($tmpCode, "const __IDEA2PCB_USER_SAID_CONTINUE__ = true;`n" + $src, [System.Text.UTF8Encoding]::new($false))
    $invokeOut = (& lceda-pro invoke --session $sessionId --code-file $tmpCode --timeout 300000 2>$null | Out-String)
    $resultFull = if ([System.IO.Path]::IsPathRooted($ResultPath)) { $ResultPath } else { Join-Path $repoRoot $ResultPath }
    $resultDir = Split-Path -Parent $resultFull
    if ($resultDir -and -not (Test-Path -LiteralPath $resultDir)) { New-Item -ItemType Directory -Path $resultDir -Force | Out-Null }
    [System.IO.File]::WriteAllText($resultFull, $invokeOut, [System.Text.UTF8Encoding]::new($false))
    $verdict = 'FAIL'
    try {
        $envObj = $invokeOut | ConvertFrom-Json -AsHashtable -Depth 64 -DateKind String
        if ($envObj['ok'] -eq $true -and $envObj['value']) { $verdict = [string]$envObj['value']['verdict'] }
    } catch { }
    Write-Output ("[result] verdict={0} -> {1}" -f $verdict, $ResultPath)
    if ($verdict -ne 'PASS') { exit 1 }
    exit 0
} finally {
    Remove-Item -LiteralPath $tmpCode -Force -ErrorAction SilentlyContinue
}