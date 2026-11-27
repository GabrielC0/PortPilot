Set-StrictMode -Version Latest

function Get-PortPilotProjectPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$CommandLine
    )

    $matches = [regex]::Matches(
        $CommandLine,
        '"(?<quoted>[A-Za-z]:\\[^"]+)"|(?<bare>[A-Za-z]:\\[^\s"]+)'
    )

    foreach ($match in $matches) {
        $candidate = if ($match.Groups['quoted'].Success) {
            $match.Groups['quoted'].Value
        } else {
            $match.Groups['bare'].Value
        }

        if (-not (Test-Path -LiteralPath $candidate)) {
            continue
        }

        $directory = if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            [IO.Path]::GetDirectoryName($candidate)
        } else {
            $candidate
        }

        while ($directory) {
            if ($directory -notmatch '(?i)(^|[\\/])node_modules([\\/]|$)') {
                $markers = @(
                    'package.json',
                    'pyproject.toml',
                    'Cargo.toml',
                    'go.mod',
                    'composer.json',
                    '.git'
                )
                $isProject = $false
                foreach ($marker in $markers) {
                    if (Test-Path -LiteralPath (Join-Path $directory $marker)) {
                        $isProject = $true
                        break
                    }
                }

                if (-not $isProject) {
                    $isProject = @(
                        Get-ChildItem -LiteralPath $directory -File -Filter '*.sln' -ErrorAction SilentlyContinue
                    ).Count -gt 0
                }
                if (-not $isProject) {
                    $isProject = @(
                        Get-ChildItem -LiteralPath $directory -File -Filter '*.csproj' -ErrorAction SilentlyContinue
                    ).Count -gt 0
                }

                if ($isProject) {
                    return $directory
                }
            }

            $parentDirectory = [IO.Directory]::GetParent($directory)
            if (-not $parentDirectory) {
                break
            }
            $directory = $parentDirectory.FullName
        }
    }

    return $null
}

function Get-PortPilotListeners {
    [CmdletBinding()]
    param(
        [ValidateRange(0, 65535)]
        [int]$Port = 0
    )

    if (-not (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
        try {
            Import-Module NetTCPIP -ErrorAction Stop
        } catch {
            throw "Le module Windows NetTCPIP est indisponible : $($_.Exception.Message)"
        }
    }

    try {
        if ($Port -gt 0) {
            $connections = @(
                Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction Stop |
                    Sort-Object LocalPort, OwningProcess, LocalAddress
            )
        } else {
            $connections = @(
                Get-NetTCPConnection -State Listen -ErrorAction Stop |
                    Sort-Object LocalPort, OwningProcess, LocalAddress
            )
        }
    } catch {
        throw "Impossible de lire les ports TCP locaux : $($_.Exception.Message)"
    }

    if ($connections.Count -eq 0) {
        return
    }

    try {
        $processes = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop)
    } catch {
        throw "Impossible de lire les informations des processus : $($_.Exception.Message)"
    }

    $processById = @{}
    foreach ($process in $processes) {
        $processById[[int]$process.ProcessId] = $process
    }

    foreach ($connection in $connections) {
        $process = $processById[[int]$connection.OwningProcess]
        $processName = if ($process -and $process.Name) {
            [IO.Path]::GetFileNameWithoutExtension($process.Name)
        } else {
            '(inconnu)'
        }

        [pscustomobject]@{
            Protocol      = 'TCP'
            LocalAddress  = $connection.LocalAddress
            Port          = [int]$connection.LocalPort
            ProcessId     = [int]$connection.OwningProcess
            ProcessName   = $processName
            ExecutablePath = if ($process) { $process.ExecutablePath } else { $null }
            ProjectPath   = if ($process) {
                Get-PortPilotProjectPath -CommandLine ([string]$process.CommandLine)
            } else {
                $null
            }
            StartedAt     = if ($process) { $process.CreationDate } else { $null }
        }
    }
}

Export-ModuleMember -Function Get-PortPilotListeners, Get-PortPilotProjectPath
