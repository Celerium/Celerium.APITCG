function Get-APITCGHealth {
<#
    .SYNOPSIS
        Health check

    .DESCRIPTION
        The Get-APITCGHealth cmdlet invokes the GET method of the / endpoint (Health check)

        Checks that the API is up and returns version information.

        The health check does not need an API key

    .PARAMETER Raw
        Returns the full API response (success, data, total, & fallback) instead of only the data

    .EXAMPLE
        Get-APITCGHealth

        Returns the result of the / endpoint

    .NOTES
        Endpoint : GET /

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Health/Get-APITCGHealth.html
#>

    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $false)]
        [switch]$Raw
    )

    begin {

        $FunctionName   = $MyInvocation.InvocationName
        $ParameterName  = $FunctionName + '_Parameters' -replace '-','_'

    }

    process {

        Write-Verbose "[ $FunctionName ] - Running the [ $($PSCmdlet.ParameterSetName) ] parameterSet"

        $ResourceUri = "/"
        $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters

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
