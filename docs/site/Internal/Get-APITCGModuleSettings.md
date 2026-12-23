---
document type: cmdlet
external help file: Celerium.APITCG-Help.xml
grand_parent: Internal
HelpUri: https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGModuleSettings.html
Locale: en-US
Module Name: Celerium.APITCG
parent: GET
PlatyPS schema version: 2024-05-01
title: Get-APITCGModuleSettings
---

# Get-APITCGModuleSettings

## SYNOPSIS

Gets the saved APITCG configuration settings

## SYNTAX

### Index (Default)

```
Get-APITCGModuleSettings [[-APITCGConfigPath] <string>] [[-APITCGConfigFile] <string>]
 [-OpenConfigFile] [<CommonParameters>]
```

## ALIASES

This cmdlet has the following aliases,
  - None

## DESCRIPTION

The Get-APITCGModuleSettings cmdlet gets the saved APITCG configuration settings
from the local system

By default the configuration file is stored in the following location:
    $env:USERPROFILE\Celerium.APITCG

## EXAMPLES

### EXAMPLE 1

```powershell
Get-APITCGModuleSettings
```

Gets the contents of the configuration file that was created with the
Export-APITCGModuleSettings

The default location of the APITCG configuration file is:
    $env:USERPROFILE\Celerium.APITCG\config.psd1

### EXAMPLE 2

```powershell
Get-APITCGModuleSettings -APITCGConfigPath C:\Celerium.APITCG -APITCGConfigFile MyConfig.psd1 -OpenConfigFile
```

Opens the configuration file from the defined location in the default editor

The location of the APITCG configuration file in this example is:
    C:\Celerium.APITCG\MyConfig.psd1

## PARAMETERS

### -APITCGConfigFile

Define the name of the APITCG configuration file

By default the configuration file is named:
    config.psd1

```yaml
Type: System.String
DefaultValue: config.psd1
SupportsWildcards: false
Aliases:
- APITCGConfFile
ParameterSets:
- Name: (All)
  Position: 1
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -APITCGConfigPath

Define the location to store the APITCG configuration file

By default the configuration file is stored in the following location:
    $env:USERPROFILE\Celerium.APITCG

```yaml
Type: System.String
DefaultValue: $(Join-Path -Path $home -ChildPath $(if ($IsWindows -or $PSEdition -eq 'Desktop') {"Celerium.APITCG"}else{".Celerium.APITCG"}) )
SupportsWildcards: false
Aliases:
- APITCGConfPath
ParameterSets:
- Name: (All)
  Position: 0
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -OpenConfigFile

Opens the APITCG configuration file

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases:
- OpenConfFile
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

N/A


## RELATED LINKS

- [https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGModuleSettings.html](https://celerium.github.io/Celerium.APITCG/site/Internal/Get-APITCGModuleSettings.html)
