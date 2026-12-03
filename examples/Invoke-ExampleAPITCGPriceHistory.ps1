<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Invoke-ExampleAPITCGPriceHistory.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2026-12-03
        EMAIL:   celerium@Celerium.org

.SYNOPSIS
    Returns the price history of a product & optionally saves it to a CSV file

.DESCRIPTION
    The Invoke-ExampleAPITCGPriceHistory script finds a product (Get-APITCGProduct) by its ID or
    by a game & a part of its name, pipes it to Get-APITCGHistoryPrice & returns the daily TCGplayer
    prices of the last days, newest first

    Every request is a read-only GET request. Each request that succeeds counts against the monthly
    quota of the API key: 1 request to find the product (none when -ProductId is used) & 1 request
    for the price history of each product (-Limit only changes the size of the response)

    The API key can be defined with the -ApiKey parameter, the Add-APITCGAPIKey cmdlet, a saved
    configuration (Export-APITCGModuleSettings), or the APITCG_API_KEY environment variable

    The Celerium.APITCG module is imported from the repository when it is not installed

.PARAMETER ProductId
    The numeric ID of the product, the search by -Tcg & -Name is not used when this is set

.PARAMETER Tcg
    The slug of the game to search for the product

    Default value: pokemon

.PARAMETER Name
    The part of the product name to search for, the first -Count matches are used

    Default value: charizard

.PARAMETER Count
    The number of products found by the search to return the price history of

    Default value: 1

.PARAMETER Days
    The number of days of price history to return

    Default value: 30

.PARAMETER Path
    Saves the price history to this CSV file

.PARAMETER ApiKey
    The APITCG API key as a SecureString

.EXAMPLE
    .\Invoke-ExampleAPITCGPriceHistory.ps1

    Returns the price history of the last 30 days of the first Pokemon product with charizard in its name

.EXAMPLE
    .\Invoke-ExampleAPITCGPriceHistory.ps1 -ProductId 9804 -Days 90 -Path .\PriceHistory.csv -Verbose

    Saves the price history of the last 90 days of product 9804 to a CSV file

.EXAMPLE
    .\Invoke-ExampleAPITCGPriceHistory.ps1 -Tcg 'one-piece' -Name 'luffy' -Count 3

    Returns the price history of the first 3 One Piece products with luffy in their name

.INPUTS
    N/A

.OUTPUTS
    PSCustomObject

.LINK
    https://github.com/Celerium/Celerium.APITCG

#>

#Requires -Version 5.1

#Region     [ Parameters ]

    [CmdletBinding(DefaultParameterSetName = 'Search')]
    param (
        [Parameter(Mandatory = $true, ParameterSetName = 'ById')]
        [ValidateRange(0, [long]::MaxValue)]
        [long]$ProductId,

        [Parameter(ParameterSetName = 'Search')]
        [ValidateNotNullOrEmpty()]
        [string]$Tcg = 'pokemon',

        [Parameter(ParameterSetName = 'Search')]
        [ValidateNotNullOrEmpty()]
        [string]$Name = 'charizard',

        [Parameter(ParameterSetName = 'Search')]
        [ValidateRange(1, 25)]
        [int]$Count = 1,

        [Parameter()]
        [ValidateRange(1, 3650)]
        [int]$Days = 30,

        [Parameter()]
        [string]$Path,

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

    if (-not (Get-APITCGAPIKey -WarningAction SilentlyContinue)) {
        throw 'The APITCG API key is not set. Run Add-APITCGAPIKey, use -ApiKey, or set the APITCG_API_KEY environment variable'
    }

#EndRegion  [ Prerequisites ]

#Region     [ Example Code ]

    function ConvertTo-DateText {
        # The date of a record is midnight UTC, only the date part is used
        param ($Date)

        if ($Date -is [datetime]) { return $Date.ToUniversalTime().ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }
        return ([string]$Date).Substring(0, [math]::Min(10, ([string]$Date).Length))
    }

    Write-Verbose " - (1/3) - $(Get-Date -Format MM-dd-HH:mm) - Finding the product(s)"

    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        $Products = @(Get-APITCGProduct -Id $ProductId)
    }
    else {
        $Products = @(Get-APITCGProduct -Tcg $Tcg -Name $Name -Type card -Limit $Count)
    }

    Write-Verbose " - (2/3) - $(Get-Date -Format MM-dd-HH:mm) - Getting the price history of [ $($Products.Count) ] product(s)"

    $History = foreach ($Product in $Products) {

        # Get-APITCGHistoryPrice also accepts products from the pipeline: $Products | Get-APITCGHistoryPrice
        $Records = @(Get-APITCGHistoryPrice -ProductId $Product._id -From (Get-Date).AddDays(-$Days) -Limit $Days)
        Write-Verbose "[ $($Product._id) ] $($Product.name) has [ $($Records.Count) ] price records"

        foreach ($Record in $Records) {
            $Prices = $Record.markets.tcgplayer.prices

            [PSCustomObject]@{
                ProductId   = $Product._id
                Name        = $Product.name
                Date        = ConvertTo-DateText -Date $Record.date
                Printing    = $Record.markets.tcgplayer.printing
                Low         = $Prices.low
                Mid         = $Prices.mid
                High        = $Prices.high
                Market      = $Prices.market
            }
        }

    }

    if ($Path -and $History) {
        $History | Export-Csv -Path $Path -NoTypeInformation
        Write-Verbose "Saved [ $(@($History).Count) ] price records to [ $Path ]"
    }

#EndRegion  [ Example Code ]

    Write-Verbose " - (3/3) - $(Get-Date -Format MM-dd-HH:mm) - Done, found [ $(@($History).Count) ] price records"

    $History

Write-Verbose ''
Write-Verbose "END - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''
