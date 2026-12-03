function Get-APITCGHistoryPrice {
<#
    .SYNOPSIS
        Price history of a product

    .DESCRIPTION
        The Get-APITCGHistoryPrice cmdlet invokes the GET method of the /api/history-prices/{productId} endpoint (Price history of a product)

        Returns the daily price history of a product, newest first: one record per day, with that day's TCGplayer prices and the printing they belong to. An unknown product returns an empty array.

            GET /api/history-prices/9804?from=2026-10-01&limit=30

        The price history is returned newest first, one record per day. -From & -To are dates, the time of the date is ignored & the dates are sent in the format yyyy-MM-dd. Products can be piped in from Get-APITCGProduct

    .PARAMETER ProductId
        Numeric product ID.

    .PARAMETER From
        Only records from this day on (ISO 8601, e.g. '2026-10-01').

        Only the date is used, the time is ignored. The date is sent in the format yyyy-MM-dd

    .PARAMETER To
        Only records up to this day (ISO 8601).

        Only the date is used, the time is ignored. The date is sent in the format yyyy-MM-dd

    .PARAMETER Limit
        Maximum number of records (default '100').

        Default value: 100

    .PARAMETER Raw
        Returns the full API response (success, data, total, & fallback) instead of only the data

    .EXAMPLE
        Get-APITCGHistoryPrice -ProductId 9804

        Returns the result of the /api/history-prices/{productId} endpoint

    .EXAMPLE
        Get-APITCGHistoryPrice -ProductId 9804 -From (Get-Date).AddDays(-30)

        Returns the price history of the last 30 days of the product

    .NOTES
        Endpoint : GET /api/history-prices/{productId}

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/HistoryPrice/Get-APITCGHistoryPrice.html
#>

    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true)]
        [Alias('Id', '_id')]
        [ValidateNotNullOrEmpty()]
        [long]$ProductId,

        [Parameter(Mandatory = $false)]
        [datetime]$From,

        [Parameter(Mandatory = $false)]
        [datetime]$To,

        [Parameter(Mandatory = $false)]
        [int]$Limit,

        [Parameter(Mandatory = $false)]
        [switch]$Raw
    )

    begin {

        $FunctionName   = $MyInvocation.InvocationName
        $ParameterName  = $FunctionName + '_Parameters' -replace '-','_'

    }

    process {

        Write-Verbose "[ $FunctionName ] - Running the [ $($PSCmdlet.ParameterSetName) ] parameterSet"

        $ResourceUri = "/api/history-prices/$([System.Uri]::EscapeDataString($ProductId))"
        $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters -Exclude 'ProductId'
        if ($PSBoundParameters.ContainsKey('From')) { $UriParameters['from'] = $From.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }
        if ($PSBoundParameters.ContainsKey('To')) { $UriParameters['to'] = $To.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }

        $InvokeParams = @{
            Method      = 'GET'
            ResourceURI = $ResourceUri
            UriFilter   = $UriParameters
            Raw         = $Raw
        }

        Set-Variable -Name $ParameterName -Value $InvokeParams -Scope Global -Force -Confirm:$false -WhatIf:$false

        Invoke-APITCGRequest @InvokeParams

    }

    end {}

}
