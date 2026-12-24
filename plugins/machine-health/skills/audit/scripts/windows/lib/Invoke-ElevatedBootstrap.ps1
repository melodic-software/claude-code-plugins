#Requires -Version 7.4

function Test-ElevatedPassPath {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory = $true)] [AllowEmptyString()] [string] $RelativePath)

    return $RelativePath -cmatch '^(?:[A-Za-z0-9][A-Za-z0-9._-]*\\)*[A-Za-z0-9][A-Za-z0-9._-]*\z'
}

function Get-SystemEnvironmentVariable {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    if (-not ('MachineHealth.SystemEnvironmentNative' -as [type])) {
        Add-Type -Namespace 'MachineHealth' -Name 'SystemEnvironmentNative' -MemberDefinition @'
[DllImport("userenv.dll", SetLastError = true)]
public static extern bool CreateEnvironmentBlock(out IntPtr environment, IntPtr token, bool inherit);
[DllImport("userenv.dll", SetLastError = true)]
public static extern bool DestroyEnvironmentBlock(IntPtr environment);
'@
    }
    $block = [IntPtr]::Zero
    if (-not [MachineHealth.SystemEnvironmentNative]::CreateEnvironmentBlock([ref]$block, [IntPtr]::Zero, $false)) {
        throw [System.ComponentModel.Win32Exception]::new([System.Runtime.InteropServices.Marshal]::GetLastWin32Error())
    }
    try {
        $variables = @{}
        $offset = 0
        while ($true) {
            $entry = [System.Runtime.InteropServices.Marshal]::PtrToStringUni([IntPtr]::Add($block, $offset))
            if ([string]::IsNullOrEmpty($entry)) { break }
            $offset += ($entry.Length + 1) * 2
            $separator = $entry.IndexOf('=')
            if ($separator -gt 0) { $variables[$entry.Substring(0, $separator)] = $entry.Substring($separator + 1) }
        }
        return $variables
    } finally {
        [void][MachineHealth.SystemEnvironmentNative]::DestroyEnvironmentBlock($block)
    }
}

function Get-ElevatedPassEnvironment {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [string[]] $UserVariableName,
        [Parameter(Mandatory = $true)] [hashtable] $SystemVariable,
        [Parameter(Mandatory = $true)] [string] $PSHomePath,
        [Parameter(Mandatory = $true)] [string] $ProgramFilesPath
    )

    $pinned = [ordered]@{ Path = $SystemVariable['Path'] }
    foreach ($name in $UserVariableName) {
        if ($name -ne 'PSModulePath') { $pinned[$name] = $SystemVariable[$name] }
    }
    $folders = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $candidates = @([System.IO.Path]::Join($ProgramFilesPath, 'PowerShell\Modules'),
        [System.IO.Path]::Join($PSHomePath, 'Modules')) +
    @("$($SystemVariable['PSModulePath'])".Split(';', [StringSplitOptions]::RemoveEmptyEntries))
    foreach ($folder in $candidates) {
        if ($seen.Add($folder.TrimEnd('\'))) { $folders.Add($folder) }
    }
    $pinned['PSModulePath'] = $folders -join ';'
    return $pinned
}

function New-ElevatedStagingFolder {
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param()

    Add-Type -AssemblyName 'System.IO.FileSystem.AccessControl'
    $parent = [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonApplicationData)
    $path = [System.IO.Path]::Join($parent, "machine-health-elevated-$([guid]::NewGuid().ToString('N'))")
    if ([System.IO.Directory]::Exists($path)) { throw "Refused: '$path' already exists." }
    if (-not $PSCmdlet.ShouldProcess($path, 'Create a folder only Administrators can open')) {
        throw "Refused: '$path' was not created."
    }
    $admins = [System.Security.Principal.SecurityIdentifier]::new(
        [System.Security.Principal.WellKnownSidType]::BuiltinAdministratorsSid, $null)
    $system = [System.Security.Principal.SecurityIdentifier]::new(
        [System.Security.Principal.WellKnownSidType]::LocalSystemSid, $null)
    $security = [System.Security.AccessControl.DirectorySecurity]::new()
    $security.SetOwner($admins)
    $security.SetAccessRuleProtection($true, $false)
    foreach ($sid in $admins, $system) {
        $security.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new($sid,
                [System.Security.AccessControl.FileSystemRights]::FullControl,
                [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit',
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow))
    }
    $folder = [System.IO.FileSystemAclExtensions]::CreateDirectory($security, $path)
    $owner = [System.IO.FileSystemAclExtensions]::GetAccessControl(
        $folder).GetOwner([System.Security.Principal.SecurityIdentifier])
    if ($owner -ne $admins -or $folder.Attributes.HasFlag([System.IO.FileAttributes]::ReparsePoint)) {
        throw "Refused: '$path' is not a new folder owned by Administrators."
    }
    return $folder.FullName
}

function Invoke-ElevatedBootstrap {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)] [string] $SourceRoot,
        [Parameter(Mandatory = $true)] [System.Collections.IDictionary] $Manifest,
        [Parameter(Mandatory = $true)] [string] $OutputBase,
        [Parameter(Mandatory = $true)] [string] $StateBase,
        [Parameter(Mandatory = $true)] [string] $ResultPath,
        [Parameter(Mandatory = $true)] [string] $ResultFileId,
        [scriptblock] $NewStagingFolder = { New-ElevatedStagingFolder }
    )

    [Environment]::SetEnvironmentVariable('PSModulePath', [System.IO.Path]::Join($PSHOME, 'Modules'))
    $pinned = Get-ElevatedPassEnvironment -SystemVariable (Get-SystemEnvironmentVariable) -PSHomePath $PSHOME `
        -UserVariableName ([string[]]@([Environment]::GetEnvironmentVariables(
                [EnvironmentVariableTarget]::User).Keys)) `
        -ProgramFilesPath ([Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles))
    foreach ($name in $pinned.Keys) { [Environment]::SetEnvironmentVariable($name, $pinned[$name]) }

    $orchestrator = 'scripts\windows\Invoke-MachineHealthCheck.ps1'
    if (-not $Manifest.Contains($orchestrator)) {
        [Console]::Error.WriteLine("[machine-health] elevated pass refused: the manifest lists no '$orchestrator'.")
        return 4
    }
    $files = [System.Collections.Generic.List[object]]::new()
    foreach ($relative in @($Manifest.Keys)) {
        if (-not (Test-ElevatedPassPath $relative)) {
            [Console]::Error.WriteLine("[machine-health] elevated pass refused: '$relative' is not a path under " +
                'the skill root.')
            return 4
        }
        try {
            $bytes = [System.IO.File]::ReadAllBytes([System.IO.Path]::Join($SourceRoot, $relative))
        } catch {
            [Console]::Error.WriteLine("[machine-health] elevated pass refused: '$relative' could not be read: " +
                "$($_.Exception.Message)")
            return 4
        }
        if ([Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes)) -cne $Manifest[$relative]) {
            [Console]::Error.WriteLine("[machine-health] elevated pass refused: '$relative' changed after the " +
                'launcher was prepared.')
            return 4
        }
        $files.Add([pscustomobject]@{ Relative = $relative; Bytes = $bytes })
    }

    $staging = [string](& $NewStagingFolder)
    try {
        foreach ($file in $files) {
            $target = [System.IO.Path]::Join($staging, $file.Relative)
            [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($target))
            [System.IO.File]::WriteAllBytes($target, $file.Bytes)
        }
        $null = & ([System.IO.Path]::Join($staging, $orchestrator)) -OutputBase $OutputBase -StateBase $StateBase `
            -RunMode on-demand -SkipBanner -ResultPath $ResultPath -ResultFileId $ResultFileId
        return [int]$LASTEXITCODE
    } finally {
        try {
            [System.IO.Directory]::Delete($staging, $true)
        } catch {
            [Console]::Error.WriteLine("[machine-health] elevated pass left '$staging': $($_.Exception.Message)")
        }
    }
}
