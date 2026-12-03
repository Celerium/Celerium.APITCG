function Add-APITCGAPIKey {
<#
    .SYNOPSIS
        Sets the API key used to authenticate all API calls

    .DESCRIPTION
        The Add-APITCGAPIKey cmdlet sets the API key which is sent in the x-api-key header of
        every API call made to the APITCG API

        The API key is stored in memory as a SecureString and is only decrypted when a request is sent

        An APITCG API key is created for free in the Developer Platform
            https://apitcg.com/platform/api-key

        If neither ApiKey nor ApiKeySecureString is defined the cmdlet prompts you to enter the
        API key which is stored as a SecureString

    .PARAMETER ApiKey
        Defines your API key as plain text

        The API key can also be passed in from the pipeline

    .PARAMETER ApiKeySecureString
        Input a SecureString object containing the API key

    .EXAMPLE
        Add-APITCGAPIKey

        Prompts to enter in the API key which will be stored as a SecureString

    .EXAMPLE
        Add-APITCGAPIKey -ApiKey '1234567890'

        Converts the API key to a SecureString and stores it in a global variable

    .EXAMPLE
        '1234567890' | Add-APITCGAPIKey

        The API key is passed in from the pipeline

    .EXAMPLE
        Add-APITCGAPIKey -ApiKeySecureString (Read-Host -AsSecureString)

        Stores an existing SecureString object as the API key

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Add-APITCGAPIKey.html
#>

    [CmdletBinding(DefaultParameterSetName = 'AsPlainText')]
    [Alias('Set-APITCGAPIKey')]
    Param (
        [Parameter(Mandatory = $false, Position = 0, ValueFromPipeline = $true, ParameterSetName = 'AsPlainText')]
        [AllowEmptyString()]
        [string]$ApiKey,

        [Parameter(Mandatory = $true, ParameterSetName = 'AsSecureString')]
        [ValidateNotNullOrEmpty()]
        [securestring]$ApiKeySecureString
    )

    begin {}

    process {

        switch ($PSCmdlet.ParameterSetName) {

            'AsPlainText'       {
                if ($ApiKey -and $ApiKey.Trim()) {
                    $SecureString = ConvertTo-SecureString -String $ApiKey.Trim() -AsPlainText -Force
                }
                else {
                    $SecureString = Read-Host -Prompt 'Please enter your APITCG API key' -AsSecureString
                }
            }

            'AsSecureString'    { $SecureString = $ApiKeySecureString }

        }

        if ($null -eq $SecureString -or $SecureString.Length -eq 0) {
            throw 'The API key is empty, an API key is required to authenticate with the APITCG API'
        }

        Set-Variable -Name 'APITCGModuleApiKey' -Value $SecureString -Option ReadOnly -Scope Global -Force

    }

    end {}

}
