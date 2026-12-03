function Get-APITCGTcg {
<#
    .SYNOPSIS
        List all TCGs / Get a TCG by ID

    .DESCRIPTION
        Parameter set [ Index ] - The Get-APITCGTcg cmdlet invokes the GET method of the /api/tcgs endpoint (List all TCGs)

        Returns the list of registered trading card games. Each TCG's '_id' is its slug, used across the other routes.

        Parameter set [ ById ] - The Get-APITCGTcg cmdlet invokes the GET method of the /api/tcgs/{id} endpoint (Get a TCG by ID)

        Returns a TCG by its '_id' (slug).

        The list of trading card games is not paged

    .PARAMETER Limit
        Maximum number of results to return (1-100).

        Default value: 25

    .PARAMETER SortBy
        Field to sort the results by.

        Default value: name

    .PARAMETER SortOrder
        Sort direction.

        Default value: asc

        Allowed values:
        'asc', 'desc'

    .PARAMETER Id
        TCG slug.

    .PARAMETER Raw
        Returns the full API response (success, data, total, & fallback) instead of only the data

    .EXAMPLE
        Get-APITCGTcg

        Returns the result of the /api/tcgs endpoint

    .EXAMPLE
        Get-APITCGTcg -Id 'one-piece'

        Returns the result of the /api/tcgs/{id} endpoint

    .NOTES
        Endpoint : GET /api/tcgs
        Endpoint : GET /api/tcgs/{id}

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/TCG/Get-APITCGTcg.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Index')]
    param (
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ById')]
        [Alias('_id')]
        [ValidateNotNullOrEmpty()]
        [string]$Id,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateRange(1, 100)]
        [int]$Limit,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [string]$SortBy,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateSet('asc', 'desc')]
        [string]$SortOrder,

        [Parameter(Mandatory = $false)]
        [switch]$Raw
    )

    begin {

        $FunctionName   = $MyInvocation.InvocationName
        $ParameterName  = $FunctionName + '_Parameters' -replace '-','_'

    }

    process {

        Write-Verbose "[ $FunctionName ] - Running the [ $($PSCmdlet.ParameterSetName) ] parameterSet"

        switch ($PSCmdlet.ParameterSetName) {
            'Index' {
                $ResourceUri = "/api/tcgs"
                $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters
            }
            'ById' {
                $ResourceUri = "/api/tcgs/$([System.Uri]::EscapeDataString($Id))"
                $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters -Exclude 'Id'
            }
        }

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
