---
document type: cmdlet
external help file: Celerium.APITCG-Help.xml
grand_parent: TCG
HelpUri: https://celerium.github.io/Celerium.APITCG/site/TCG/Get-APITCGTcg.html
Locale: en-US
Module Name: Celerium.APITCG
parent: GET
PlatyPS schema version: 2024-05-01
title: Get-APITCGTcg
---

# Get-APITCGTcg

## SYNOPSIS

List all TCGs / Get a TCG by ID

## SYNTAX

### Index (Default)

```
Get-APITCGTcg [-Limit <int>] [-SortBy <string>] [-SortOrder <string>] [-Raw] [<CommonParameters>]
```

### ById

```
Get-APITCGTcg [-Id] <string> [-Raw] [<CommonParameters>]
```

## ALIASES

This cmdlet has the following aliases,
  - None

## DESCRIPTION

Parameter set [ Index ] - The Get-APITCGTcg cmdlet invokes the GET method of the /api/tcgs endpoint (List all TCGs)

Returns the list of registered trading card games.
Each TCG's '_id' is its slug, used across the other routes.

Parameter set [ ById ] - The Get-APITCGTcg cmdlet invokes the GET method of the /api/tcgs/{id} endpoint (Get a TCG by ID)

Returns a TCG by its '_id' (slug).

The list of trading card games is not paged

## EXAMPLES

### EXAMPLE 1

```powershell
Get-APITCGTcg
```

Returns the result of the /api/tcgs endpoint

### EXAMPLE 2

```powershell
Get-APITCGTcg -Id 'one-piece'
```

Returns the result of the /api/tcgs/{id} endpoint

## PARAMETERS

### -Id

TCG slug.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases:
- _id
ParameterSets:
- Name: ById
  Position: 0
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: true
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Limit

Maximum number of results to return (1-100).

Default value: 25

```yaml
Type: System.Int32
DefaultValue: 0
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Index
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Raw

Returns the full API response (success, data, total, & fallback) instead of only the data

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases: []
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

### -SortBy

Field to sort the results by.

Default value: name

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Index
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -SortOrder

Sort direction.

Default value: asc

Allowed values:
'asc', 'desc'

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Index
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

### System.String

{{ Fill in the Description }}

## OUTPUTS

## NOTES

Endpoint : GET /api/tcgs
Endpoint : GET /api/tcgs/{id}


## RELATED LINKS

- [https://celerium.github.io/Celerium.APITCG/site/TCG/Get-APITCGTcg.html](https://celerium.github.io/Celerium.APITCG/site/TCG/Get-APITCGTcg.html)
