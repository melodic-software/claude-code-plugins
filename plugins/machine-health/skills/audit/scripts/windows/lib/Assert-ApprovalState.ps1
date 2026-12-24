#Requires -Version 7.4

function Assert-ApprovalState {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory, Position = 0)] $State,
        [string] $Because
    )

    if ($null -eq $State) { throw 'ApprovalState is null.' }
    $ctx = if ($Because) { " ($Because)" } else { '' }

    $required = @('schema_version', 'remediations')
    foreach ($k in $required) {
        if ($null -eq $State.PSObject.Properties[$k]) {
            throw "ApprovalState missing required field '$k'$ctx."
        }
    }

    if ($State.schema_version -ne '1.0') {
        throw "ApprovalState schema_version '$($State.schema_version)' is not supported (expected '1.0')$ctx."
    }

    if ($null -eq $State.remediations) {
        throw "ApprovalState.remediations is null$ctx."
    }

    foreach ($prop in $State.remediations.PSObject.Properties) {
        $name = $prop.Name
        $value = $prop.Value
        if ($null -eq $value) {
            throw "ApprovalState.remediations['$name'] is null$ctx."
        }
        if ($null -eq $value.PSObject.Properties['approved']) {
            throw "ApprovalState.remediations['$name'] missing required field 'approved'$ctx."
        }
        if ($value.approved -isnot [bool]) {
            throw "ApprovalState.remediations['$name'].approved must be a boolean$ctx."
        }
    }

    if ($State.PSObject.Properties['reviewed_checks']) {
        if ($null -eq $State.reviewed_checks) {
            throw "ApprovalState.reviewed_checks is null$ctx."
        }
        foreach ($prop in $State.reviewed_checks.PSObject.Properties) {
            $name = $prop.Name
            $value = $prop.Value
            if ($null -eq $value -or $null -eq $value.PSObject.Properties['reviewed']) {
                throw "ApprovalState.reviewed_checks['$name'] missing required field 'reviewed'$ctx."
            }
            if ($value.reviewed -isnot [bool]) {
                throw "ApprovalState.reviewed_checks['$name'].reviewed must be a boolean$ctx."
            }
        }
    }

    if ($State.PSObject.Properties['migration']) {
        $mig = $State.migration
        if ($null -ne $mig -and $mig.PSObject.Properties['migrated_from_todo_md'] -and
            $mig.migrated_from_todo_md -isnot [bool]) {
            throw "ApprovalState.migration.migrated_from_todo_md must be a boolean$ctx."
        }
    }

    return $true
}
