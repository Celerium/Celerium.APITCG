function Get-APITCGResponseHeader {
<#
    .SYNOPSIS
        Gets the value of a header from the headers of a web response

    .DESCRIPTION
        The Get-APITCGResponseHeader cmdlet reads one header from the headers of a web response
        and always returns the value as a single string (or $null when the header does not exist)

        Windows PowerShell & PowerShell 7+ expose the response headers differently, both for
        successful responses & for the responses of failed requests:

            Windows PowerShell success  Dictionary[string,string]
            Windows PowerShell error    WebHeaderCollection (System.Net.HttpWebResponse)
            PowerShell 7+ success       Dictionary[string,string[]]
            PowerShell 7+ error         HttpResponseHeaders (System.Net.Http.HttpResponseMessage)

        Multiple values are joined with a comma & a space

        This is an internal helper function that is used by Invoke-APITCGRequest & Test-APITCGAPIKey

    .PARAMETER Headers
        The headers object of a web response

    .PARAMETER Name
        The name of the header, the name is not case sensitive

    .EXAMPLE
        Get-APITCGResponseHeader -Headers $WebResponse.Headers -Name 'RateLimit'

        Returns 'limit=300, remaining=292, reset=28'

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGResponseHeader.html
#>

    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $false, Position = 0)]
        [AllowNull()]
        $Headers,

        [Parameter(Mandatory = $true, Position = 1)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    begin {}

    process {

        if ($null -eq $Headers) { return $null }

        $Value = $null

        try {

            if ($Headers.PSObject.Methods.Match('TryGetValues').Count -gt 0) {
                # HttpResponseHeaders (PowerShell 7+), the headers of a failed request
                $Values = $null
                if ($Headers.TryGetValues($Name, [ref]$Values)) { $Value = $Values }
            }
            elseif ($Headers -is [System.Collections.IDictionary]) {
                # Dictionary (PowerShell 7+ & Windows PowerShell success) & hashtable, the key is not always case insensitive
                foreach ($Key in @($Headers.Keys)) {
                    if ("$Key" -ieq $Name) { $Value = $Headers[$Key]; break }
                }
            }
            else {
                # WebHeaderCollection (Windows PowerShell failed request)
                $Value = $Headers[$Name]
            }

        }
        catch {
            Write-Verbose "Unable to read the [ $Name ] header - $($_.Exception.Message)"
            return $null
        }

        if ($null -eq $Value) { return $null }

        if ($Value -is [string]) { return $Value }

        if ($Value -is [System.Collections.IEnumerable]) {
            return (@($Value | Where-Object { $null -ne $_ } | ForEach-Object { "$_" }) -join ', ')
        }

        return "$Value"

    }

    end {}

}
