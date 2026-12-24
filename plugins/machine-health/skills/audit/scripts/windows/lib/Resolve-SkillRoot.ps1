#Requires -Version 7.4

function Resolve-SkillRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return Split-Path -Path $PSScriptRoot -Parent | Split-Path -Parent | Split-Path -Parent
}
