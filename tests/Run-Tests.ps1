$ErrorActionPreference = 'Stop'
$modulePath = Join-Path $PSScriptRoot '..\PortPilot.psm1'
$module = Import-Module $modulePath -Force -PassThru

function Assert-Equal {
    param(
        [string]$Name,
        [object]$Expected,
        [object]$Actual
    )

    if ($Expected -ne $Actual) {
        throw "$Name failed. Expected '$Expected', got '$Actual'."
    }
    Write-Host "PASS $Name"
}

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ("PortPilot.Tests." + [guid]::NewGuid().ToString('N'))
try {
    $projectRoot = Join-Path $testRoot 'sample'
    $nestedPackage = Join-Path $projectRoot 'node_modules\example\bin'
    $scriptPath = Join-Path $nestedPackage 'server.js'
    New-Item -ItemType Directory -Path $nestedPackage -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $projectRoot 'package.json') -Value '{}'
    Set-Content -LiteralPath (Join-Path $nestedPackage '..\package.json') -Value '{}'
    Set-Content -LiteralPath $scriptPath -Value ''

    $commandLine = 'node "' + $scriptPath + '"'
    $actual = Get-PortPilotProjectPath -CommandLine $commandLine
    Assert-Equal -Name 'project root excludes node_modules' -Expected $projectRoot -Actual $actual

    $actual = Get-PortPilotProjectPath -CommandLine 'node server.js'
    Assert-Equal -Name 'relative command line has no guessed project' -Expected $null -Actual $actual

    $script:mockCommandLine = 'node "' + $scriptPath + '"'
    function global:Get-NetTCPConnection {
        [CmdletBinding()]
        param(
            [string]$State,
            [int]$LocalPort
        )

        if ($LocalPort -eq 0 -or $LocalPort -eq 43210) {
            [pscustomobject]@{
                LocalAddress  = '127.0.0.1'
                LocalPort     = 43210
                OwningProcess = 9001
            }
        }
    }
    function global:Get-CimInstance {
        [CmdletBinding()]
        param([string]$ClassName)

        [pscustomobject]@{
            ProcessId     = 9001
            Name          = 'node.exe'
            ExecutablePath = 'C:\node.exe'
            CommandLine   = $script:mockCommandLine
            CreationDate  = [datetime]'2026-01-01T12:00:00'
        }
    }

    $listeners = @(Get-PortPilotListeners)
    Assert-Equal -Name 'scan maps listener to process and project' -Expected 1 -Actual $listeners.Count
    Assert-Equal -Name 'scan infers project root' -Expected $projectRoot -Actual $listeners[0].ProjectPath
    Assert-Equal -Name 'scan does not return process command line' -Expected $false -Actual ($listeners[0].PSObject.Properties.Name -contains 'CommandLine')
    Assert-Equal -Name 'port filter returns no unrelated listener' -Expected 0 -Actual @(Get-PortPilotListeners -Port 3000).Count
    Remove-Item Function:\Get-NetTCPConnection, Function:\Get-CimInstance -ErrorAction SilentlyContinue

    $liveListener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    $liveListener.Start()
    try {
        $livePort = $liveListener.LocalEndpoint.Port
        $liveRows = @(Get-PortPilotListeners -Port $livePort)
        Assert-Equal -Name 'live localhost listener is detected' -Expected 1 -Actual $liveRows.Count
        Assert-Equal -Name 'live listener is attributed to the current process' -Expected $PID -Actual $liveRows[0].ProcessId

        $entryPoint = Join-Path $PSScriptRoot '..\PortPilot.ps1'
        $jsonOutput = (& $entryPoint -Port $livePort -Json | Out-String).Trim()
        $jsonRows = @($jsonOutput | ConvertFrom-Json)
        Assert-Equal -Name 'JSON entrypoint returns the listener' -Expected $livePort -Actual $jsonRows[0].Port
    } finally {
        $liveListener.Stop()
    }

    $parsedFiles = @(
        (Join-Path $PSScriptRoot '..\PortPilot.ps1'),
        $modulePath,
        $PSCommandPath
    )
    foreach ($file in $parsedFiles) {
        $tokens = $null
        $errors = $null
        [System.Management.Automation.Language.Parser]::ParseFile(
            (Resolve-Path -LiteralPath $file).Path,
            [ref]$tokens,
            [ref]$errors
        ) | Out-Null
        Assert-Equal -Name "PowerShell syntax: $(Split-Path $file -Leaf)" -Expected 0 -Actual $errors.Count
    }
} finally {
    Remove-Module $module.Name -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    }
}
