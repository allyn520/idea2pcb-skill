#requires -Version 7.0
<#
Idea2PCB PCB 链路验证包装脚本（C-04）。
启动无头会话 → 运行 verify/run_verify_pcb.js → 把返回的 base64 制造文件解码写到 output/ → 保存 verify/verify_pcb_result.json（不含 base64）。
红线：只生成制造文件与下单页 URL；不支付、不下单、不采购。
用法（仓库根目录）：
  pwsh -NoProfile -File verify/run_verify_pcb.ps1
#>
[CmdletBinding()]
param(
    [string]$ResultPath = 'verify/verify_pcb_result.json',
    [string]$OutputDir = 'output'
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$openRaw = (& lceda-pro open --headless true 2>$null | Out-String)
$sessionId = $null
try { $sessionId = ($openRaw | ConvertFrom-Json).value.sessionId } catch { }
if (-not $sessionId) { throw "无法从 lceda-pro open 获取 sessionId：$openRaw" }
Write-Output "[session] $sessionId"

$tmpJson = Join-Path ([System.IO.Path]::GetTempPath()) ('idea2pcb_pcb_' + [guid]::NewGuid().ToString('N') + '.json')
try {
    $invokeOut = (& lceda-pro invoke --session $sessionId --code-file (Join-Path $PSScriptRoot 'run_verify_pcb.js') --timeout 300000 2>$null | Out-String)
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
}