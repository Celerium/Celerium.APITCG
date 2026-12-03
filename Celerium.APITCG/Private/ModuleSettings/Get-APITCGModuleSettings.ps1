function Get-APITCGModuleSettings {
<#
    .SYNOPSIS
        Gets the saved APITCG configuration settings

    .DESCRIPTION
        The Get-APITCGModuleSettings cmdlet gets the saved APITCG configuration settings
        from the local system

        By default the configuration file is stored in the following location:
            $env:USERPROFILE\Celerium.APITCG

    .PARAMETER APITCGConfigPath
        Define the location to store the APITCG configuration file

        By default the configuration file is stored in the following location:
            $env:USERPROFILE\Celerium.APITCG

    .PARAMETER APITCGConfigFile
        Define the name of the APITCG configuration file

        By default the configuration file is named:
            config.psd1

    .PARAMETER OpenConfigFile
        Opens the APITCG configuration file

    .EXAMPLE
        Get-APITCGModuleSettings

        Gets the contents of the configuration file that was created with the
        Export-APITCGModuleSettings

        The default location of the APITCG configuration file is:
            $env:USERPROFILE\Celerium.APITCG\config.psd1

    .EXAMPLE
        Get-APITCGModuleSettings -APITCGConfigPath C:\Celerium.APITCG -APITCGConfigFile MyConfig.psd1 -OpenConfigFile

        Opens the configuration file from the defined location in the default editor

        The location of the APITCG configuration file in this example is:
            C:\Celerium.APITCG\MyConfig.psd1

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGModuleSettings.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Index')]
    Param (
        [Parameter()]
        [Alias('APITCGConfPath')]
        [string]$APITCGConfigPath = $(Join-Path -Path $home -ChildPath $(if ($IsWindows -or $PSEdition -eq 'Desktop') {"Celerium.APITCG"}else{".Celerium.APITCG"}) ),

        [Parameter()]
        [Alias('APITCGConfFile')]
        [string]$APITCGConfigFile = 'config.psd1',

        [Parameter()]
        [Alias('OpenConfFile')]
        [switch]$OpenConfigFile
    )

    begin {
        $APITCGConfig = Join-Path -Path $APITCGConfigPath -ChildPath $APITCGConfigFile
    }

    process {

        if (Test-Path -Path $APITCGConfig) {

            if($OpenConfigFile) {
                Invoke-Item -Path $APITCGConfig
            }
            else{
                Import-LocalizedData -BaseDirectory $APITCGConfigPath -Filename $APITCGConfigFile
            }

        }
        else{
            Write-Verbose "No configuration file found at [ $APITCGConfig ]"
        }

    }

    end {}

}