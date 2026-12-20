#requires -Version 7.0
<#
Idea2PCB PCB 链路验证包装脚本（C-04）。
R-4 闸门降级（2026-12-19）：本脚本属于「可选后续模块」——只有用户明确说「继续」（要选型 / 做成板子）才触发；
  用户没说要，就不提、不跑。没带 -UserSaidContinue 时脚本直接跳过（退出码 3，不启动 lceda-pro、不读不写任何文件）。
用法（仓库根目录，用户说「继续」之后）：
  pwsh -NoProfile -File verify/run_verify_pcb.ps1 -UserSaidContinue

做的事：启动无头会话 → 把 run_verify_pcb.js 原文前加一行「用户已说继续」标记后交给 lceda-pro invoke →
        把返回的 base64 制造文件解码写到 output/ → 保存 verify/verify_pcb_result.json（不含 base64）。
红线：只生成制造文件与下单页 URL；不支付、不下单、不采购。
#>
[CmdletBinding()]
param(
    [switch]$UserSaidContinue,
    [string]$ResultPath = 'verify/verify_pcb_result.json',
    [string]$OutputDir = 'output'
)
$ErrorActionPreference = 'Stop'
if (-not $UserSaidContinue) {
    Write-Output '[跳过] PCB 链路验证属于可选后续模块：只有用户明确说「继续」才触发；用户没说继续，就不提、不跑。'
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

$tmpJson = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_pcb_' + [guid]::NewGuid().ToString('N') + '.json')
$tmpCode = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_pcb_' + [guid]::NewGuid().ToString('N') + '.js')
try {
    $src = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'run_verify_pcb.js'), [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText($tmpCode, "const __IDEA2PCB_USER_SAID_CONTINUE__ = true;`n" + $src, [System.Text.UTF8Encoding]::new($false))
    $invokeOut = (& lceda-pro invoke --session $sessionId --code-file $tmpCode --timeout 300000 2>$null | Out-String)
    [System.IO.File]::WriteAllText($tmpJson, $invokeOut, [System.Text.UTF8Encoding]::new($false))
    $envObj = Get-Content -LiteralPath $tmpJson -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 64 -DateKind String
    if (-not ($envObj['ok'] -eq $true)) { throw "invoke 返回失败：$($invokeOut.Substring(0, [Math]::Min(500, $invokeOut.Length)))" }
    $report = $envObj['value']

    $outFull = Join-Path $repoRoot $OutputDir
    if (-not (Test-Path -LiteralPath $outFull)) { New-Item -ItemType Directory -Path $outFull -Force | Out-Null }
    $files = $report['files']
    if ($files -is [System.Collections.IDictionary]) {
        foreach ($key in $files.Keys) {
            $f = $files[$key]
            $b64 = [string]$f['base64']
            if ([string]::IsNullOrWhiteSpace($b64)) { continue }
            $target = [string]$f['target']
            $dest = Join-Path $outFull $target
            [System.IO.File]::WriteAllBytes($dest, [Convert]::FromBase64String($b64))
            Write-Output ("[file] {0} ({1} bytes)" -f $target, (Get-Item -LiteralPath $dest).Length)
            $f.Remove('base64')
        }
    }

    $resultFull = if ([System.IO.Path]::IsPathRooted($ResultPath)) { $ResultPath } else { Join-Path $repoRoot $ResultPath }
    $resultDir = Split-Path -Parent $resultFull
    if ($resultDir -and -not (Test-Path -LiteralPath $resultDir)) { New-Item -ItemType Directory -Path $resultDir -Force | Out-Null }
    [System.IO.File]::WriteAllText($resultFull, (($report | ConvertTo-Json -Depth 64) + "`n"), [System.Text.UTF8Encoding]::new($false))
    Write-Output ("[result] verdict={0} totalMs={1} -> {2}" -f $report['verdict'], $report['totalMs'], $ResultPath)
    if ($report['verdict'] -ne 'PASS') { exit 1 }
    exit 0
} finally {
    Remove-Item -LiteralPath $tmpJson -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $tmpCode -Force -ErrorAction SilentlyContinue
}