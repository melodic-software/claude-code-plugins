#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.7.0' }

BeforeAll {
    . "$PSScriptRoot\..\..\helpers\Initialize-CheckSuite.ps1" -LibScript 'Merge-RemediationFailure.ps1' -MockHelpers
}

Describe 'Merge-RemediationFailure' -Tag 'lib' {
    It 'sets <Id> elevated=<Elevated> succeeded=<Succeeded> code=<Code> to <Severity> with notes <Notes>' -ForEach @(
        @{
            Id = 'restart-stopped-service'; Code = $null; Elevated = $true; Succeeded = $false
            Severity = 'CRIT'; Notes = 'kept; Restart-StoppedService failed for svc-a: boom'
        }
        @{
            Id = 'restart-stopped-service'; Code = $null; Elevated = $false; Succeeded = $false
            Severity = 'CRIT'; Notes = 'kept; Restart-StoppedService failed for svc-a: boom'
        }
        @{
            Id = 'restart-stopped-service'; Code = 1053; Elevated = $false; Succeeded = $false
            Severity = 'CRIT'; Notes = 'kept; Restart-StoppedService failed for svc-a: boom'
        }
        @{
            Id = 'restart-stopped-service'; Code = 5; Elevated = $false; Succeeded = $false
            Severity = 'WARN'; Notes = 'kept; Restart-StoppedService failed for svc-a: boom'
        }
        @{
            Id = 'restart-stopped-service'; Code = 5; Elevated = $true; Succeeded = $false
            Severity = 'CRIT'; Notes = 'kept; Restart-StoppedService failed for svc-a: boom'
        }
        @{
            Id = 'clear-temp-files'; Code = $null; Elevated = $false; Succeeded = $false
            Severity = 'CRIT'; Notes = 'kept; Remediation clear-temp-files failed: boom'
        }
        @{
            Id = 'restart-stopped-service'; Code = $null; Elevated = $true; Succeeded = $true
            Severity = 'WARN'; Notes = 'kept'
        }
    ) {
        $finding = [pscustomobject]@{ id = 'found'; severity = 'WARN'; notes = 'kept' }
        $attempt = [pscustomobject]@{
            id = $Id; target = 'svc-a'; finding_id = 'found'; succeeded = $Succeeded; error = 'boom'
        }
        if ($Code) { $attempt | Add-Member -NotePropertyName error_code -NotePropertyValue $Code }

        Merge-RemediationFailure -CheckResults @($finding) -Attempts @($attempt) -Elevated $Elevated

        $finding.severity | Should -Be $Severity
        $finding.notes | Should -BeExactly $Notes
    }
}
