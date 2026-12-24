#Requires -Version 7.4

function Get-ElevationMatrix {
    [CmdletBinding()]
    [OutputType([object[]])]
    param()

    return @(
        [pscustomobject]@{
            Feature       = 'SMART disk reliability counters (temp / wear)'
            CheckId       = 'disk-space'
            AdminRequired = $true
            Fields        = @('temperature_c', 'wear_pct', 'read_errors_total', 'write_errors_total')
            Reason        = 'Get-StorageReliabilityCounter requires admin on most drives.'
        }
        [pscustomobject]@{
            Feature       = 'Windows Update driver catalog query'
            CheckId       = 'drivers'
            AdminRequired = $true
            Fields        = @('pending_driver_updates')
            Reason        = 'PSWindowsUpdate Get-WindowsUpdate requires admin + WUA COM.'
        }
        [pscustomobject]@{
            Feature       = 'pnputil device problem codes'
            CheckId       = 'drivers'
            AdminRequired = $true
            Fields        = @('problem_devices')
            Reason        = 'pnputil /enum-devices /problem requires admin for full output.'
        }
        [pscustomobject]@{
            Feature       = 'TPM ownership + BitLocker volume status'
            CheckId       = 'tpm-bitlocker'
            AdminRequired = $true
            Fields        = @('tpm_owned', 'tpm_enabled', 'bitlocker_protection_status')
            Reason        = 'Get-Tpm + Get-BitLockerVolume require admin.'
        }
        [pscustomobject]@{
            Feature       = 'Windows Defender exclusion list audit'
            CheckId       = 'defender-exclusions'
            AdminRequired = $true
            Fields        = @(
                'exclusion_path_count'
                'exclusion_extension_count'
                'exclusion_process_count'
                'unexpected_path_count'
            )
            Reason        = 'Get-MpPreference returns a placeholder string for exclusion fields when non-elevated.'
        }
        [pscustomobject]@{
            Feature       = 'Complete logon-task inventory'
            CheckId       = 'startup-items'
            AdminRequired = $true
            Fields        = @('tasks_complete')
            Reason        = 'Get-ScheduledTask lists only part of the task store to a standard token.'
        }
        [pscustomobject]@{
            Feature       = 'Prefetch and BAM launch records'
            CheckId       = 'app-last-use'
            AdminRequired = $true
            Fields        = @('prefetch_state', 'bam_state')
            Reason        = 'The Prefetch folder and the BAM registry key refuse a standard token.'
        }
        [pscustomobject]@{
            Feature       = 'Restore points and system image versions'
            CheckId       = 'backup-status'
            AdminRequired = $true
            Fields        = @('restore_points', 'system_image')
            Reason        = 'The SystemRestore CIM class and wbadmin get versions refuse a non-elevated caller.'
        }
        [pscustomobject]@{
            Feature       = 'Listener owner image paths'
            CheckId       = 'network-listeners'
            AdminRequired = $true
            Fields        = @('unresolved_count')
            Reason        = 'OpenProcess refuses a standard token for system processes and service child processes.'
        }
    )
}
