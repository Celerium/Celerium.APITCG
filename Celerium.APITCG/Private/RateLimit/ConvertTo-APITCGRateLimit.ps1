function ConvertTo-APITCGRateLimit {
<#
    .SYNOPSIS
        Converts the rate limit headers of a response into a rate limit object

    .DESCRIPTION
        The ConvertTo-APITCGRateLimit cmdlet reads the RateLimit & RateLimit-Policy headers that
        the APITCG API returns with every response & converts them into an object

        Each IP address can make 300 requests per minute

            RateLimit-Policy: 300;w=60
            RateLimit: limit=300, remaining=292, reset=28

        $null is returned when the response does not have a RateLimit header

        This is an internal helper function that is used by Invoke-APITCGRequest & Test-APITCGAPIKey

    .PARAMETER Headers
        The headers object of a web response, both Windows PowerShell & PowerShell 7+ shapes are supported

    .EXAMPLE
        ConvertTo-APITCGRateLimit -Headers $WebResponse.Headers

        Returns an object with the Limit, Remaining, ResetSeconds, Policy, ResetAt, & RetrievedAt properties

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/ConvertTo-APITCGRateLimit.html
#>

    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param (
        [Parameter(Mandatory = $false, Position = 0)]
        [AllowNull()]
        $Headers
    )

    begin {}

    process {

        $RateLimit  = Get-APITCGResponseHeader -Headers $Headers -Name 'RateLimit'
        $Policy     = Get-APITCGResponseHeader -Headers $Headers -Name 'RateLimit-Policy'

        if (-not $RateLimit) { return $null }

        $Limit      = if ($RateLimit -match '(?i)\blimit=(\d+)')        { [int]$Matches[1] } else { $null }
        $Remaining  = if ($RateLimit -match '(?i)\bremaining=(\d+)')    { [int]$Matches[1] } else { $null }
        $Reset      = if ($RateLimit -match '(?i)\breset=(\d+)')        { [int]$Matches[1] } else { $null }

        # The header does not use any of the known names
        if ($null -eq $Limit -and $null -eq $Remaining -and $null -eq $Reset) { return $null }

        $Now = [datetime]::UtcNow

        [PSCustomObject]@{
            Limit           = $Limit
            Remaining       = $Remaining
            ResetSeconds    = $Reset
            Policy          = $Policy
            ResetAt         = if ($null -ne $Reset) { $Now.AddSeconds($Reset) } else { $null }
            RetrievedAt     = $Now
        }

    }

    end {}

}
