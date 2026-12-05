# Grava no hosts do Windows os dominios .test dos containers em execucao. Pode ser repetido.
# Uso (PowerShell, pede elevacao sozinho): .\hosts.ps1 [-Distro Ubuntu-26.04]
param([string]$Distro, [string[]]$Domains)

$ErrorActionPreference = 'Stop'

if (-not $Domains) {
    $wslArgs = @()
    if ($Distro) { $wslArgs += '-d', $Distro }
    $labels = (& wsl.exe @wslArgs -- docker ps --format '{{.Labels}}') -join ','
    $Domains = [regex]::Matches($labels, 'Host\(`([a-z0-9.-]+\.test)`\)') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
}
if (-not $Domains) { throw 'Nenhum dominio .test encontrado. A stack esta no ar?' }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    # o script e copiado para um caminho local porque o processo elevado nao enxerga \\wsl.localhost
    $copy = Join-Path $env:TEMP 'infra-local-hosts.ps1'
    Copy-Item $PSCommandPath $copy -Force
    $list = ($Domains | ForEach-Object { "'$_'" }) -join ','
    Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"& '$copy' -Domains $list`""
    return
}

$hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
$begin = '# infra-local BEGIN'
$end = '# infra-local END'
$kept = @()
$inside = $false
foreach ($line in Get-Content $hosts) {
    if ($line -eq $begin) { $inside = $true; continue }
    if ($line -eq $end) { $inside = $false; continue }
    if (-not $inside) { $kept += $line }
}
$block = @($begin) + ($Domains | ForEach-Object { "127.0.0.1 $_" }) + @($end)
Set-Content -Path $hosts -Value ($kept + $block) -Encoding ascii
