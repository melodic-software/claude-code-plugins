#Requires -Version 7

function Test-Candidate([string]$tmp) {
    $w = "$tmp\w\x\y"
    $os = "$w\ownonly\Win64"; Put "$os\game.exe" 'exe'; Put "$os\OptiScaler\amd_fidelityfx_dx12.dll" 'fsr'; Put "$os\OptiScaler\libxess.dll" 'xess'
    Assert 'assess: upscaler DLLs only under OptiScaler\ is not-a-candidate' (((Do-Assess $os) | ConvertFrom-Json).verdict -eq 'not-a-candidate')

    $c = "$w\c\Win64"; Put "$c\game.exe" 'exe'; Put "$c\dxgi.dll" 'game-own-dxgi'; Put "$c\libxess.dll" 'xess'
    Assert 'collision fails before copying' (Throws { Do-Apply $c } '*collision*')
    Assert 'collision dir untouched, no state' (@(Get-ChildItem -LiteralPath $c -Recurse -File).Count -eq 3 -and -not (Test-Path -LiteralPath (StateDir $c)))

    $nc = "$w\nc\Win64"; Put "$nc\game.exe" 'exe'
    foreach ($d in 'nvngx_dlssnr.dll', 'nvngx_dlssg.dll', 'nvngx_dlssd.dll', 'libxess_fg.dll', 'amd_fidelityfx_framegeneration_dx12.dll') { Put "$nc\$d" 'x' }
    $before = Tree $nc
    Assert 'no upscaler DLL: apply refuses as not a candidate' (Throws { Do-Apply $nc } '*not a candidate*')
    Assert 'not-a-candidate refusal writes nothing' ((SameTree (Tree $nc) $before) -and -not (Test-Path -LiteralPath (StateDir $nc)))
    $nca = (Do-Assess $nc) | ConvertFrom-Json
    Assert 'assess: no upscaler DLL is not-a-candidate with a reason' ($nca.verdict -eq 'not-a-candidate' -and @($nca.refusals | Where-Object { $_ -like '*no upscaler to hook*' }).Count -eq 1 -and @($nca.upscalers).Count -eq 0)
    $fs = "$w\fsr\Win64"; Put "$fs\game.exe" 'exe'; Put "$fs\AMD_FidelityFX_DX12.dll" 'fsr'
    $fsa = (Do-Assess $fs) | ConvertFrom-Json
    Assert 'assess: FSR-only fixture is eligible' ($fsa.verdict -eq 'eligible' -and @($fsa.upscalers).Count -eq 1 -and $fsa.upscalers[0].family -eq 'FSR')
    $xs = "$w\xess\Win64"; Put "$xs\game.exe" 'exe'; Put "$xs\sub\libxess.dll" 'xess'
    $xsa = (Do-Assess $xs) | ConvertFrom-Json
    Assert 'assess: XeSS-only fixture is eligible' ($xsa.verdict -eq 'eligible' -and $xsa.upscalers[0].family -eq 'XeSS' -and $xsa.upscalers[0].file -eq 'sub\libxess.dll')
    $un = "$w\unreal\Proj\Binaries\Win64"; Put "$un\Proj-Win64-Shipping.exe" 'exe'
    Put "$w\unreal\Engine\Plugins\Runtime\Nvidia\DLSS\Binaries\ThirdParty\Win64\nvngx_dlss.dll" 'dlss'
    Assert 'assess: non-Steam Unreal finds DLSS under Engine\Plugins' (((Do-Assess $un) | ConvertFrom-Json).verdict -eq 'eligible')
    Assert 'assess: an exe that is not a PE image leaves dx12 and bitness unknown' ($null -eq $fsa.dx12 -and $fsa.bitness -eq 'unknown' -and $fsa.executables[0].dx12Basis -like 'unreadable: no MZ header*')

    $x86 = "$w\pe\x86"; New-PeFixture "$x86\AI.exe" -Magic 0x10b -Machine 0x14C -Imports 'KERNEL32.dll', 'd3d11.dll', 'dxgi.dll'; Put "$x86\nvngx_dlss.dll" 'dlss'
    $xa = (Do-Assess $x86) | ConvertFrom-Json
    Assert 'assess: a PE32 x86 exe is not-a-candidate for its bitness alone' ($xa.verdict -eq 'not-a-candidate' -and $xa.bitness -eq '32-bit' -and @($xa.refusals).Count -eq 1 -and $xa.refusals[0] -like '*32-bit (PE32)*no 32-bit Windows NGX*' -and $xa.executables[0].machine -eq '0x14C' -and $xa.executables[0].format -eq 'PE32')
    $before = Tree $x86
    Assert 'apply refuses a 32-bit exe before any write' ((Throws { Do-Apply $x86 } '*32-bit (PE32)*') -and (SameTree (Tree $x86) $before) -and -not (Test-Path -LiteralPath (StateDir $x86)))
    $wi = "$w\pe\bin\x64_dx12"; New-PeFixture "$wi\witcher3.exe" -Imports 'KERNEL32.dll', 'd3d12.dll', 'dxgi.dll'
    $wa = (Do-Assess $wi) | ConvertFrom-Json
    Assert 'assess: an x64 exe importing d3d12.dll is dx12 with no d3d12*.dll beside it' ($wa.dx12 -eq $true -and $wa.bitness -eq '64-bit' -and $wa.executables[0].dx12Basis -eq 'imports d3d12.dll' -and $wa.executables[0].machine -eq '0x8664')
    $me = "$w\pe\Game\ME1\Binaries\Win64"; New-PeFixture "$me\MassEffect1.exe" -Imports 'd3d11.dll', 'dxgi.dll', 'WINMM.dll'; Put "$me\d3d12.dll" 'proxy'
    $ma = (Do-Assess $me) | ConvertFrom-Json
    Assert 'assess: a D3D11 exe under Binaries\Win64 beside a d3d12.dll is not dx12' ($ma.dx12 -eq $false -and $ma.bitness -eq '64-bit' -and $ma.executables[0].dx12Basis -like 'imports d3d11.dll*')
    $dl = "$w\pe\delay"; New-PeFixture "$dl\game.exe" -Imports 'dxgi.dll' -DelayImports 'D3D12.dll'
    Assert 'assess: d3d12.dll in the delay-load table only is dx12, any case' ((((Do-Assess $dl) | ConvertFrom-Json).executables[0].dx12Basis -eq 'delay-loads d3d12.dll'))
    $va = "$w\pe\delayva"; New-PeFixture "$va\game.exe" -Magic 0x10b -Machine 0x14C -DelayImports 'd3d12.dll' -VaDelay
    Assert 'Read-PeImage: a pre-VC7 delay-load descriptor (virtual addresses) still resolves its name' (@((Read-PeImage "$va\game.exe").delayImports) -contains 'd3d12.dll')
    $ag = "$w\pe\agility"; New-PeFixture "$ag\game.exe" -Imports 'dxgi.dll' -Exports 'NvOptimusEnablement', 'D3D12SDKVersion', 'AmdPowerXpressRequestHighPerformance', 'D3D12SDKPath'
    $aa = (Do-Assess $ag) | ConvertFrom-Json
    Assert 'assess: a D3D12SDKVersion export is dx12 (Agility SDK)' ($aa.dx12 -eq $true -and $aa.executables[0].dx12Basis -eq 'exports D3D12SDKVersion (Agility SDK)')
    $rl = "$w\pe\runtime"; New-PeFixture "$rl\game.exe" -Imports 'KERNEL32.dll', 'dxgi.dll' -Exports 'NvOptimusEnablement', 'D3D12SDKPath'
    $ra = (Do-Assess $rl) | ConvertFrom-Json
    Assert 'assess: dxgi.dll alone with no D3D12SDKVersion export is dx12 unknown, with its basis' ($null -eq $ra.dx12 -and $ra.executables[0].dx12Basis -like '*may load at run time')
    $mx = "$w\pe\mixed"; New-PeFixture "$mx\game.exe" -Imports 'd3d11.dll'; New-PeFixture "$mx\helper32.exe" -Magic 0x10b -Machine 0x14C; Put "$mx\nvngx_dlss.dll" 'dlss'
    $xm = (Do-Assess $mx) | ConvertFrom-Json
    Assert 'assess: a 32-bit helper beside a 64-bit game is mixed, not refused; one unknown exe leaves dx12 unknown' ($xm.bitness -eq 'mixed' -and $xm.verdict -eq 'eligible' -and $null -eq $xm.dx12 -and @($xm.executables).Count -eq 2)
    $cl = "$w\pe\clr"; New-PeFixture "$cl\game.exe" -Magic 0x10b -Machine 0x14C -Clr; Put "$cl\nvngx_dlss.dll" 'dlss'
    $ca = (Do-Assess $cl) | ConvertFrom-Json
    Assert 'assess: a managed PE32 exe is bitness unknown, not refused' ($ca.bitness -eq 'unknown' -and $ca.verdict -eq 'eligible' -and $ca.executables[0].managed -eq $true)
    $arm = "$w\pe\arm64"; New-PeFixture "$arm\game.exe" -Machine 0xAA64 -Imports 'd3d12.dll'; Put "$arm\nvngx_dlss.dll" 'dlss'
    $am = (Do-Assess $arm) | ConvertFrom-Json
    Assert 'assess: an ARM64 PE32+ exe is 64-bit and not refused' ($am.bitness -eq '64-bit' -and $am.verdict -eq 'eligible' -and $am.executables[0].machine -eq '0xAA64')
    $tr = "$w\pe\trunc"; New-PeFixture "$tr\game.exe" -Imports 'd3d12.dll'; [IO.File]::WriteAllBytes("$tr\game.exe", [byte[]][IO.File]::ReadAllBytes("$tr\game.exe")[0..0x5F])
    $ta = (Do-Assess $tr) | ConvertFrom-Json
    Assert 'assess: a truncated PE is unknown with its reason, not an error' ($null -eq $ta.dx12 -and $ta.bitness -eq 'unknown' -and $ta.executables[0].dx12Basis -like 'unreadable: truncated*')

    $a = "$tmp\ac\a\b\c"; Put "$a\game.exe" 'exe'; Put "$a\nvngx_dlss.dll" 'dlss'
    New-Item -ItemType Directory -Force -Path "$tmp\ac\EasyAntiCheat" | Out-Null
    $script:AcceptAntiCheatRisk = $null
    Assert 'EasyAntiCheat three levels above the exe dir refuses without an acknowledgement' (Throws { Do-Apply $a } "*anti-cheat status 'signals'*on disk*EasyAntiCheat*")
    Assert 'anti-cheat refusal copies nothing' (@(Get-ChildItem -LiteralPath $a -Recurse -File).Count -eq 2 -and -not (Test-Path -LiteralPath (StateDir $a)))

    $x = "$w\noexe"; Put "$x\readme.txt" 'r'
    Assert 'directory with no *.exe refuses' (Throws { Do-Apply $x } '*no `*.exe*')

    $f = "$w\f\Win64"; Put "$f\game.exe" 'exe'; Put "$f\nvngx_dlss.dll" 'dlss'
    $before = Tree $f
    $script:Proxy = '..\escape.dll'
    Assert 'proxy outside the allow-list refuses' (Throws { Do-Apply $f } '*unknown proxy*')
    $script:Proxy = 'dxgi.dll'
    Assert 'proxy refusal writes nothing' (-not (Test-Path -LiteralPath "$w\f\escape.dll") -and -not (Test-Path -LiteralPath (StateDir $f)))
    $script:FaultAfter = 3
    Ack $f
    Assert 'copy fault midway rethrows' (Throws { Do-Apply $f } '*injected*')
    $script:FaultAfter = 0
    Assert 'copy fault leaves tree byte-identical' ((SameTree (Tree $f) $before) -and -not (Test-Path -LiteralPath "$f\OptiScaler"))
    Assert 'copy fault leaves no pending.json or manifest' (-not (Test-Path -LiteralPath "$(StateDir $f)\pending.json") -and -not (Test-Path -LiteralPath "$(StateDir $f)\manifest.json"))
}
