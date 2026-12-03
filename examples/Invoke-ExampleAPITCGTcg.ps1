<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Invoke-ExampleAPITCGTcg.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2026-12-03
        EMAIL:   celerium@Celerium.org

.SYNOPSIS
    Lists the trading card games of the APITCG API & their sets

.DESCRIPTION
    The Invoke-ExampleAPITCGTcg script checks that the API is up (Get-APITCGHealth), lists the
    trading card games (Get-APITCGTcg) & returns the sets of each game (Get-APITCGSet)

    Every request is a read-only GET request

    API requests used (each one that succeeds counts against the monthly quota of the API key):
        Health check          0 (no API key is needed)
        List of games         1
        Sets                  1 per game, the sets of every game are listed when -Tcg is not used (21 requests)

    The API key can be defined with the -ApiKey parameter, the Add-APITCGAPIKey cmdlet, a saved
    configuration (Export-APITCGModuleSettings), or the APITCG_API_KEY environment variable

    The Celerium.APITCG module is imported from the repository when it is not installed

.PARAMETER Tcg
    The slug(s) of the game(s) to list the sets of, such as one-piece

    Default value: every game returned by the API

.PARAMETER SkipSets
    Only list the games, the sets are not requested

.PARAMETER ApiKey
    The APITCG API key as a SecureString

.EXAMPLE
    .\Invoke-ExampleAPITCGTcg.ps1 -SkipSets

    Returns the list of games (2 requests)

.EXAMPLE
    .\Invoke-ExampleAPITCGTcg.ps1 -Tcg 'one-piece', 'lorcana' -Verbose

    Returns the sets of One Piece & Lorcana, the progress is shown (4 requests)

.EXAMPLE
    .\Invoke-ExampleAPITCGTcg.ps1 -Tcg 'pokemon' | Sort-Object -Property ReleaseDate -Descending | Select-Object -First 5

    Returns the 5 newest Pokemon sets

.INPUTS
    N/A

.OUTPUTS
    PSCustomObject

.LINK
    https://github.com/Celerium/Celerium.APITCG

#>

#Requires -Version 5.1

#Region     [ Parameters ]

    [CmdletBinding()]
    param (
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string[]]$Tcg,

        [Parameter()]
        [switch]$SkipSets,

        [Parameter()]
        [securestring]$ApiKey
    )

#EndRegion  [ Parameters ]

    Write-Verbose ''
    Write-Verbose "START - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
    Write-Verbose ''
    Write-Verbose " - (0/3) - $(Get-Date -Format MM-dd-HH:mm) - Setting up prerequisites"

#Region     [ Prerequisites ]

    # Use the module that is already loaded, then an installed module, then the module of this repository
    if (-not (Get-Module -Name Celerium.APITCG)) {
        if (Get-Module -Name Celerium.APITCG -ListAvailable) {
            Import-Module -Name Celerium.APITCG -Verbose:$false
        }
        else {
            $RepoModule = Join-Path -Path (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Celerium.APITCG') -ChildPath 'Celerium.APITCG.psd1'
            Import-Module -Name $RepoModule -Verbose:$false
        }
    }

    if ($ApiKey) { Add-APITCGAPIKey -ApiKeySecureString $ApiKey }

#EndRegion  [ Prerequisites ]

    Write-Verbose " - (1/3) - $(Get-Date -Format MM-dd-HH:mm) - Checking the API status"

#Region     [ Example Code ]

    # The health check does not need an API key, so it is a quick way to check the connection
    $Health = Get-APITCGHealth
    Write-Verbose "The API is up: $($Health.message) - version $($Health.version)"

    if (-not (Get-APITCGAPIKey -WarningAction SilentlyContinue)) {
        throw 'The APITCG API key is not set. Run Add-APITCGAPIKey, use -ApiKey, or set the APITCG_API_KEY environment variable'
    }

    Write-Verbose " - (2/3) - $(Get-Date -Format MM-dd-HH:mm) - Getting the games"

    $Games = @(Get-APITCGTcg)

    if ($Tcg) {
        $Games = @($Games | Where-Object { $_._id -in $Tcg })

        foreach ($Slug in $Tcg) {
            if ($Slug -notin $Games._id) { Write-Warning "The game [ $Slug ] was not found" }
        }
    }

    if ($SkipSets) {
        Write-Verbose " - (3/3) - $(Get-Date -Format MM-dd-HH:mm) - Done, found [ $($Games.Count) ] games"

        $Games | ForEach-Object {
            [PSCustomObject]@{
                Tcg         = $_._id
                Name        = $_.name
                Description = $_.description
            }
        }
    }
    else {
        Write-Verbose " - (3/3) - $(Get-Date -Format MM-dd-HH:mm) - Getting the sets of [ $($Games.Count) ] games"

        foreach ($Game in $Games) {

            $Sets = @(Get-APITCGSet -Tcg $Game._id)
            Write-Verbose "[ $($Game._id) ] has [ $($Sets.Count) ] sets"

            foreach ($Set in $Sets) {
                [PSCustomObject]@{
                    Tcg         = $Game._id
                    TcgName     = $Game.name
                    SetId       = $Set._id
                    SetName     = $Set.name
                    Code        = $Set.code
                    ReleaseDate = $Set.release_date
                }
            }
        }
    }

#EndRegion  [ Example Code ]

Write-Verbose ''
Write-Verbose "END - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''
