[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [int]$Port = 0,
    [switch]$Stop,
    [switch]$Json,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'

function Show-Help {
    @'
PortPilot - inspecter et libérer des ports TCP locaux

Utilisation :
  .\PortPilot.ps1
  .\PortPilot.ps1 -Port 3000
  .\PortPilot.ps1 -Port 3000 -Stop
  .\PortPilot.ps1 -Port 3000 -Json
  .\PortPilot.ps1 -Port 3000 -Stop -WhatIf

L'arrêt demande toujours de saisir STOP. Seuls les ports TCP locaux sont
inspectés; le chemin du projet est une indication déduite des chemins connus.
'@
}

try {
    if ($Help) {
        Show-Help
        return
    }

    if ($Port -lt 0 -or $Port -gt 65535 -or ($PSBoundParameters.ContainsKey('Port') -and $Port -eq 0)) {
        throw 'Le port doit être compris entre 1 et 65535.'
    }
    if ($Stop -and $Port -eq 0) {
        throw 'Indiquez un port avec -Port avant de demander son arrêt.'
    }
    if ($Stop -and $Json) {
        throw 'Les modes -Stop et -Json ne peuvent pas être utilisés ensemble.'
    }

    Import-Module (Join-Path $PSScriptRoot 'PortPilot.psm1') -Force
    $listeners = @(Get-PortPilotListeners -Port $Port)

    if ($Json) {
        ConvertTo-Json -InputObject @($listeners) -Depth 4
        return
    }

    if ($listeners.Count -eq 0) {
        if ($Port -gt 0) {
            Write-Host "Aucun processus n'écoute sur le port TCP $Port."
        } else {
            Write-Host 'Aucun port TCP en écoute détecté.'
        }
        return
    }

    $listeners |
        Format-Table Protocol, LocalAddress, Port, ProcessId, ProcessName, ProjectPath -AutoSize

    if (-not $Stop) {
        Write-Host "`nPour libérer un port, relancez avec -Port <numero> -Stop."
        return
    }

    $processRows = @($listeners | Group-Object ProcessId | ForEach-Object { $_.Group[0] })
    foreach ($row in $processRows) {
        if ($row.ProcessId -le 4 -or $row.ProcessId -eq $PID) {
            Write-Warning "Arrêt refusé pour le processus protégé PID $($row.ProcessId)."
            continue
        }
        if (-not $row.ProcessName -or $row.ProcessName -eq '(inconnu)') {
            Write-Warning "Arrêt refusé : les informations du PID $($row.ProcessId) sont indisponibles."
            continue
        }

        $target = "PID $($row.ProcessId) ($($row.ProcessName)) sur le port $Port"
        $action = 'Arrêter le processus'
        if ($WhatIfPreference) {
            $null = $PSCmdlet.ShouldProcess($target, $action)
            continue
        }

        $answer = Read-Host "Tapez STOP pour arrêter $target"
        if ($answer -cne 'STOP') {
            Write-Host "Arrêt annulé pour le PID $($row.ProcessId)."
            continue
        }
        if (-not $PSCmdlet.ShouldProcess($target, $action)) {
            continue
        }

        $current = @(
            Get-PortPilotListeners -Port $Port |
                Where-Object {
                    $_.ProcessId -eq $row.ProcessId -and
                    $_.ProcessName -eq $row.ProcessName -and
                    $_.ExecutablePath -eq $row.ExecutablePath -and
                    $_.StartedAt -eq $row.StartedAt
                }
        )
        if ($current.Count -eq 0) {
            Write-Warning "Le propriétaire du port a changé depuis le scan; le PID $($row.ProcessId) n'a pas été arrêté."
            continue
        }

        try {
            Stop-Process -Id $row.ProcessId -ErrorAction Stop
            Write-Host "Demande d'arrêt envoyée au PID $($row.ProcessId)."
        } catch {
            Write-Error "Impossible d'arrêter le PID $($row.ProcessId) : $($_.Exception.Message)"
        }
    }

    $remaining = @()
    for ($attempt = 0; $attempt -lt 8; $attempt++) {
        Start-Sleep -Milliseconds 250
        $remaining = @(Get-PortPilotListeners -Port $Port)
        if ($remaining.Count -eq 0) {
            break
        }
    }

    if ($remaining.Count -eq 0) {
        Write-Host "Le port TCP $Port est maintenant libre."
    } else {
        Write-Warning "Le port TCP $Port est toujours occupé (un autre processus peut l'avoir repris)."
    }
} catch {
    [Console]::Error.WriteLine("Erreur : $($_.Exception.Message)")
    exit 1
}
