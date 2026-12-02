param(
    [int] $Port = 8787,
    [string] $BindAddress = '0.0.0.0'
)

$ErrorActionPreference = 'Stop'
$AppServer = Join-Path $PSScriptRoot 'server'
$env:HOST = $BindAddress
$env:PORT = [string] $Port
$env:DATA_DIR = Join-Path $AppServer 'data'
Write-Host 'AvtoIcma local server'
Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -match '^(192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)' } |
    ForEach-Object { Write-Host ("  {0,-18} http://{1}:{2}" -f $_.InterfaceAlias, $_.IPAddress, $Port) }
node (Join-Path $AppServer 'main.mjs')
exit $LASTEXITCODE