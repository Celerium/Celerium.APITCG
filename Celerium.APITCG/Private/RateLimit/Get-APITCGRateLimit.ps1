function Get-APITCGRateLimit {
<#
    .SYNOPSIS
        Gets the last rate limit observed by the module

    .DESCRIPTION
        The Get-APITCGRateLimit cmdlet returns the rate limit information that the APITCG API sent
        with the last response. No API request is made

        Each IP address can make 300 requests per minute. Separately from that limit each API key has
        a monthly request quota (Free plan = 1,000 requests per month) which is not part of the headers

        The returned object has the following properties:
            Limit           The requests allowed per window
            Remaining       The requests left in the current window
            ResetSeconds    The seconds until the window resets when the response was received
            Policy          The RateLimit-Policy header (300;w=60)
            ResetAt         When the window resets (UTC)
            RetrievedAt     When the response was received (UTC)

    .EXAMPLE
        Get-APITCGRateLimit

        Returns the rate limit information of the last API response

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGRateLimit.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Index')]
    [OutputType([PSCustomObject])]
    Param ()

    begin {}

    process {

        if ($APITCGModuleRateLimit) { $APITCGModuleRateLimit }
        else { Write-Warning 'No rate limit has been observed yet. Make an API request (such as Get-APITCGTcg) first' }

    }

    end {}

}
