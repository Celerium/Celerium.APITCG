<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Invoke-ExampleAPITCGProduct.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2026-12-03
        EMAIL:   celerium@Celerium.org

.SYNOPSIS
    Shows common ways to search the APITCG product catalog

.DESCRIPTION
    The Invoke-ExampleAPITCGProduct script runs one of the following product searches
    (Get-APITCGProduct) & returns a summary of the products found

        Name        Search the products of a game by a part of their name
        Code        Search the products of every game by the exact card code
        Naruto      Naruto Card Game cards that are on the market (not the previews)
        Sealed      Sealed products & their description
        Sync        Incremental sync, every product that changed since a date (-UpdatedSince)
                    paged with a cursor (-AllResults)

    Every request is a read-only GET request. Each request that succeeds counts against the monthly
    quota of the API key. The Name, Code, Naruto, & Sealed searches use a single request, the Sync
    search uses 1 request per 100 products that changed, which can be a lot of requests

    The API key can be defined with the -ApiKey parameter, the Add-APITCGAPIKey cmdlet, a saved
    configuration (Export-APITCGModuleSettings), or the APITCG_API_KEY environment variable

    The Celerium.APITCG module is imported from the repository when it is not installed

.PARAMETER Scenario
    The search to run

    Allowed values: 'Name', 'Code', 'Naruto', 'Sealed', 'Sync'

    Default value: Name

.PARAMETER Tcg
    The slug of the game to search, the Naruto scenario always uses naruto-card-game

    Default value: one-piece

.PARAMETER Name
    The part of the name to search for (Name scenario)

    Default value: luffy

.PARAMETER Code
    The exact, case-sensitive card code (Code scenario)

    Default value: OP03-070

.PARAMETER Days
    Sync scenario, only the products updated in the last days are returned

    Default value: 1

.PARAMETER Limit
    The number of products to return, 1 to 100. Not used by the Sync scenario

    Default value: 10

.PARAMETER Path
    Sync scenario, saves the products to this CSV file

.PARAMETER ApiKey
    The APITCG API key as a SecureString

.EXAMPLE
    .\Invoke-ExampleAPITCGProduct.ps1

    Returns the first 10 One Piece products with luffy in their name

.EXAMPLE
    .\Invoke-ExampleAPITCGProduct.ps1 -Scenario Name -Tcg 'pokemon' -Name 'charizard' -Limit 25 -Verbose

    Returns the first 25 Pokemon products with charizard in their name

.EXAMPLE
    .\Invoke-ExampleAPITCGProduct.ps1 -Scenario Code -Code 'OP03-070'

    Returns the card with the code OP03-070 of any game

.EXAMPLE
    .\Invoke-ExampleAPITCGProduct.ps1 -Scenario Sealed -Tcg 'riftbound'

    Returns sealed Riftbound products & their description

.EXAMPLE
    .\Invoke-ExampleAPITCGProduct.ps1 -Scenario Sync -Days 1 -Path .\ProductsChanged.csv

    Saves every product that changed in the last day to a CSV file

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
        [ValidateSet('Name', 'Code', 'Naruto', 'Sealed', 'Sync')]
        [string]$Scenario = 'Name',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Tcg = 'one-piece',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Name = 'luffy',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Code = 'OP03-070',

        [Parameter()]
        [ValidateRange(1, 3650)]
        [int]$Days = 1,

        [Parameter()]
        [ValidateRange(1, 100)]
        [int]$Limit = 10,

        [Parameter()]
        [string]$Path,

        [Parameter()]
        [securestring]$ApiKey
    )

#EndRegion  [ Parameters ]

    Write-Verbose ''
    Write-Verbose "START - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
    Write-Verbose ''
    Write-Verbose " - (0/2) - $(Get-Date -Format MM-dd-HH:mm) - Setting up prerequisites"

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

    if (-not (Get-APITCGAPIKey -WarningAction SilentlyContinue)) {
        throw 'The APITCG API key is not set. Run Add-APITCGAPIKey, use -ApiKey, or set the APITCG_API_KEY environment variable'
    }

#EndRegion  [ Prerequisites ]

    Write-Verbose " - (1/2) - $(Get-Date -Format MM-dd-HH:mm) - Running the [ $Scenario ] scenario"

#Region     [ Example Code ]

    function ConvertTo-PlainText {
        # The descriptions of sealed products may contain light HTML
        param ([string]$Text)

        if (-not $Text) { return $null }
        return (($Text -replace '<[^>]+>', ' ') -replace '&nbsp;', ' ' -replace '\s+', ' ').Trim()
    }

    function Get-IdOrValue {
        # The tcg & set of a product are full documents with an _id, but could also be a plain id
        param ($Reference)

        if ($null -eq $Reference) { return $null }
        if ($Reference -is [string]) { return $Reference }
        return $Reference._id
    }

    switch ($Scenario) {

        'Name' {
            # name matches any part of the name & ignores case, if nothing matches a fuzzy search runs
            $Products = @(Get-APITCGProduct -Tcg $Tcg -Name $Name -Type card -Limit $Limit)
        }

        'Code' {
            # code is the exact card code & can be used without a game to search every game
            $Products = @(Get-APITCGProduct -Code $Code -Limit $Limit)
        }

        'Naruto' {
            # Only the cards on the market, the previews (demo, artwork-preview, announced) are left out
            $Products = @(Get-APITCGProduct -Tcg 'naruto-card-game' -NarutoStatus released -Limit $Limit)
        }

        'Sealed' {
            # The description of a sealed product is in attributes.Description
            $Products = @(Get-APITCGProduct -Tcg $Tcg -Type sealed -Limit $Limit)
        }

        'Sync' {
            # Incremental sync: only products updated since the last sync, paged with a cursor
            $Since = (Get-Date).AddDays(-$Days)
            Write-Verbose "Getting every product updated since [ $($Since.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) ] this can take many requests"

            $SyncParams = @{
                UpdatedSince = $Since
                AllResults   = $true
            }
            if ($PSBoundParameters.ContainsKey('Tcg')) { $SyncParams['Tcg'] = $Tcg }

            $Products = @(Get-APITCGProduct @SyncParams)
        }

    }

    Write-Verbose " - (2/2) - $(Get-Date -Format MM-dd-HH:mm) - Done, found [ $($Products.Count) ] products"

    $Summary = foreach ($Product in $Products) {
        [PSCustomObject]@{
            Id          = $Product._id
            Tcg         = Get-IdOrValue -Reference $Product.tcg
            Set         = Get-IdOrValue -Reference $Product.set
            Type        = $Product.type
            Name        = $Product.name
            Code        = $Product.code
            Rarity      = $Product.attributes.Rarity
            Market      = $Product.markets.tcgplayer.prices.market
            Description = $(if ($Scenario -eq 'Sealed') { ConvertTo-PlainText -Text $Product.attributes.Description })
            UpdatedAt   = $Product.updatedAt
        }
    }

    if ($Scenario -eq 'Sync' -and $Path) {
        $Summary | Select-Object -Property * -ExcludeProperty Description | Export-Csv -Path $Path -NoTypeInformation
        Write-Verbose "Saved [ $($Products.Count) ] products to [ $Path ]"
    }

#EndRegion  [ Example Code ]

    $Summary

Write-Verbose ''
Write-Verbose "END - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''
