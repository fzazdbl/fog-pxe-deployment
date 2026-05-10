<#
.SYNOPSIS
    Configure un scope DHCP complet pour le déploiement PXE (BIOS + UEFI) avec FOG.
.DESCRIPTION
    Crée le scope DHCP, les vendor classes, les policies et les options nécessaires
    pour le boot PXE BIOS (option 66/67 avec undionly.kpxe) et UEFI (ipxe.efi).
    Compatible Windows Server DHCP Role.
    Auteur : Mohamed Chahid Echattioui (@fzazdbl)
.PARAMETER ScopeID
    Adresse réseau du scope DHCP (ex: 192.168.1.0).
.PARAMETER StartRange
    Première adresse IP de la plage (ex: 192.168.1.100).
.PARAMETER EndRange
    Dernière adresse IP de la plage (ex: 192.168.1.200).
.PARAMETER SubnetMask
    Masque de sous-réseau (défaut: 255.255.255.0).
.PARAMETER Router
    Passerelle par défaut (ex: 192.168.1.1).
.PARAMETER DNSServer
    Serveur DNS (ex: 192.168.1.10).
.PARAMETER FOGServer
    IP du serveur FOG / TFTP (ex: 192.168.1.10).
.PARAMETER ScopeName
    Nom du scope DHCP (défaut: "FOG-PXE-Scope").
.PARAMETER WhatIf
    Simulation sans modification réelle.
.EXAMPLE
    .\Configure-DHCP.ps1 -ScopeID 192.168.1.0 -StartRange 192.168.1.100 -EndRange 192.168.1.200 `
        -Router 192.168.1.1 -DNSServer 192.168.1.10 -FOGServer 192.168.1.10
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$ScopeID,
    [Parameter(Mandatory)][string]$StartRange,
    [Parameter(Mandatory)][string]$EndRange,
    [string]$SubnetMask   = "255.255.255.0",
    [Parameter(Mandatory)][string]$Router,
    [Parameter(Mandatory)][string]$DNSServer,
    [Parameter(Mandatory)][string]$FOGServer,
    [string]$ScopeName    = "FOG-PXE-Scope",
    [string]$LeaseDays    = "1",
    [switch]$WhatIf
)

#Requires -Modules DhcpServer

function Write-OK   { param($m) Write-Host "  [OK]  $m" -ForegroundColor Green }
function Write-INFO { param($m) Write-Host "  [-->] $m" -ForegroundColor Cyan }
function Write-WARN { param($m) Write-Host "  [!!]  $m" -ForegroundColor Yellow }
function Write-ERR  { param($m) Write-Host "  [XX]  $m" -ForegroundColor Red }
function Write-Step { param($m) Write-Host "`n  === $m ===" -ForegroundColor Magenta }

function Write-Banner {
    Write-Host ""
    Write-Host "  ╔═══════════════════════════════════════════════════════╗" -ForegroundColor Magenta
    Write-Host "  ║   CONFIGURE DHCP FOR PXE/FOG  |  @fzazdbl             ║" -ForegroundColor Magenta
    Write-Host "  ╚═══════════════════════════════════════════════════════╝" -ForegroundColor Magenta
    Write-Host ""
}

function Invoke-DHCP {
    param([scriptblock]$Action, [string]$Description)
    if ($WhatIf) {
        Write-INFO "[WHATIF] $Description"
    } else {
        try {
            & $Action
            Write-OK $Description
        } catch {
            Write-WARN "$Description — $_"
        }
    }
}

# ── Main ───────────────────────────────────────────────────────────────────────
Write-Banner
if ($WhatIf) { Write-WARN "MODE SIMULATION — aucune modification DHCP ne sera effectuée`n" }

Write-INFO "Scope        : $ScopeID / $SubnetMask"
Write-INFO "Plage        : $StartRange — $EndRange"
Write-INFO "Passerelle   : $Router"
Write-INFO "DNS          : $DNSServer"
Write-INFO "Serveur FOG  : $FOGServer"
Write-Host ""

# ─── ÉTAPE 1 : Créer le scope DHCP ────────────────────────────────────────────
Write-Step "ÉTAPE 1 — Création du scope DHCP"

Invoke-DHCP -Description "Création scope $ScopeID ($ScopeName)" -Action {
    Add-DhcpServerv4Scope `
        -Name        $ScopeName `
        -StartRange  $StartRange `
        -EndRange    $EndRange `
        -SubnetMask  $SubnetMask `
        -LeaseDuration (New-TimeSpan -Days ([int]$LeaseDays)) `
        -State       Active `
        -ErrorAction Stop
}

# ─── ÉTAPE 2 : Options de scope (passerelle, DNS, NTP) ────────────────────────
Write-Step "ÉTAPE 2 — Options de scope"

Invoke-DHCP -Description "Option 3 (Router) : $Router" -Action {
    Set-DhcpServerv4OptionValue -ScopeId $ScopeID -OptionId 3 -Value $Router -ErrorAction Stop
}
Invoke-DHCP -Description "Option 6 (DNS) : $DNSServer" -Action {
    Set-DhcpServerv4OptionValue -ScopeId $ScopeID -OptionId 6 -Value $DNSServer -ErrorAction Stop
}
Invoke-DHCP -Description "Option 15 (Domain Name) : lab.local" -Action {
    Set-DhcpServerv4OptionValue -ScopeId $ScopeID -OptionId 15 -Value "lab.local" -ErrorAction Stop
}

# ─── ÉTAPE 3 : Options PXE globales (BIOS legacy) ─────────────────────────────
Write-Step "ÉTAPE 3 — Options PXE BIOS (options 66/67)"

Invoke-DHCP -Description "Option 66 (TFTP Server) : $FOGServer" -Action {
    Set-DhcpServerv4OptionValue -ScopeId $ScopeID -OptionId 66 -Value $FOGServer -ErrorAction Stop
}
Invoke-DHCP -Description "Option 67 (Bootfile) BIOS : undionly.kpxe" -Action {
    Set-DhcpServerv4OptionValue -ScopeId $ScopeID -OptionId 67 -Value "undionly.kpxe" -ErrorAction Stop
}

# ─── ÉTAPE 4 : Vendor Classes pour UEFI ───────────────────────────────────────
Write-Step "ÉTAPE 4 — Vendor Classes (UEFI PXE)"

$vendorClasses = @(
    @{ Name = "PXEClient-UEFI-x64"; Data = "PXEClient:Arch:00007" }
    @{ Name = "PXEClient-UEFI-x86"; Data = "PXEClient:Arch:00006" }
    @{ Name = "PXEClient-BIOS";     Data = "PXEClient:Arch:00000" }
)
foreach ($vc in $vendorClasses) {
    Invoke-DHCP -Description "Vendor Class : $($vc.Name)" -Action {
        Add-DhcpServerv4Class `
            -Name $vc.Name `
            -Type Vendor `
            -Data $vc.Data `
            -ErrorAction SilentlyContinue
    }
}

# ─── ÉTAPE 5 : Policies DHCP pour UEFI ────────────────────────────────────────
Write-Step "ÉTAPE 5 — Policies DHCP (UEFI → ipxe.efi, BIOS → undionly.kpxe)"

# Policy UEFI x64
Invoke-DHCP -Description "Policy UEFI x64 — ipxe.efi" -Action {
    Add-DhcpServerv4Policy `
        -Name     "PXE-UEFI-x64" `
        -ScopeId  $ScopeID `
        -Condition Or `
        -VendorClass EQ,"PXEClient-UEFI-x64" `
        -ErrorAction SilentlyContinue

    Set-DhcpServerv4PolicyOptionValue `
        -PolicyName "PXE-UEFI-x64" `
        -ScopeId    $ScopeID `
        -OptionId   67 `
        -Value      "ipxe.efi" `
        -ErrorAction SilentlyContinue
}

# Policy UEFI x86
Invoke-DHCP -Description "Policy UEFI x86 — ipxe.efi" -Action {
    Add-DhcpServerv4Policy `
        -Name     "PXE-UEFI-x86" `
        -ScopeId  $ScopeID `
        -Condition Or `
        -VendorClass EQ,"PXEClient-UEFI-x86" `
        -ErrorAction SilentlyContinue

    Set-DhcpServerv4PolicyOptionValue `
        -PolicyName "PXE-UEFI-x86" `
        -ScopeId    $ScopeID `
        -OptionId   67 `
        -Value      "ipxe.efi" `
        -ErrorAction SilentlyContinue
}

# Policy BIOS explicite
Invoke-DHCP -Description "Policy BIOS — undionly.kpxe" -Action {
    Add-DhcpServerv4Policy `
        -Name     "PXE-BIOS" `
        -ScopeId  $ScopeID `
        -Condition Or `
        -VendorClass EQ,"PXEClient-BIOS" `
        -ErrorAction SilentlyContinue

    Set-DhcpServerv4PolicyOptionValue `
        -PolicyName "PXE-BIOS" `
        -ScopeId    $ScopeID `
        -OptionId   67 `
        -Value      "undionly.kpxe" `
        -ErrorAction SilentlyContinue
}

# ─── ÉTAPE 6 : Exclure l'IP du serveur FOG ────────────────────────────────────
Write-Step "ÉTAPE 6 — Exclusion de l'IP FOG ($FOGServer)"

Invoke-DHCP -Description "Exclusion $FOGServer/$FOGServer du scope" -Action {
    Add-DhcpServerv4ExclusionRange -ScopeId $ScopeID -StartRange $FOGServer -EndRange $FOGServer -ErrorAction SilentlyContinue
}

# ─── ÉTAPE 7 : Activer le scope et autoriser le serveur DHCP ─────────────────
Write-Step "ÉTAPE 7 — Activation"

Invoke-DHCP -Description "Activation du scope $ScopeID" -Action {
    Set-DhcpServerv4Scope -ScopeId $ScopeID -State Active -ErrorAction Stop
}
Invoke-DHCP -Description "Autorisation du serveur DHCP dans AD" -Action {
    Add-DhcpServerInDC -ErrorAction SilentlyContinue
}
Invoke-DHCP -Description "Notification DHCP Server Service" -Action {
    Restart-Service -Name DHCPServer -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "  ────────────────────────────────────────────────────────" -ForegroundColor DarkGray
if ($WhatIf) {
    Write-WARN "Simulation terminée. Retirez -WhatIf pour appliquer."
} else {
    Write-OK "Configuration DHCP/PXE terminée !"
    Write-Host ""
    Write-INFO "Prochaines étapes :"
    Write-Host "    1. Vérifier que le serveur FOG ($FOGServer) écoute sur TFTP (port 69 UDP)" -ForegroundColor Gray
    Write-Host "    2. Vérifier la présence de undionly.kpxe et ipxe.efi dans /tftproot/" -ForegroundColor Gray
    Write-Host "    3. Tester le boot PXE d'un client BIOS et UEFI" -ForegroundColor Gray
}
Write-Host ""
