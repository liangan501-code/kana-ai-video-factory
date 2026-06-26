param(
  [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$PublicRoot = Join-Path $Root "public"
$ConfigPath = Join-Path $Root "config.json"
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$FontRegular = "C\:/Windows/Fonts/msyh.ttc"
$FontBold = "C\:/Windows/Fonts/msyhbd.ttc"
$FontMono = "C\:/Windows/Fonts/consola.ttf"

function Read-Utf8Json($Path) {
  $text = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
  return $text | ConvertFrom-Json
}

function Resolve-ProjectPath($PathValue) {
  if ([System.IO.Path]::IsPathRooted($PathValue)) {
    return $PathValue
  }
  $publicCandidate = Join-Path $PublicRoot $PathValue
  if (Test-Path -LiteralPath $publicCandidate) {
    return (Resolve-Path -LiteralPath $publicCandidate).Path
  }
  return (Join-Path $Root $PathValue)
}

function Resolve-OutputPath($PathValue) {
  if ([System.IO.Path]::IsPathRooted($PathValue)) {
    return $PathValue
  }
  return (Join-Path $Root $PathValue)
}

function Escape-FilterPath($PathValue) {
  return ($PathValue -replace "\\", "/" -replace ":", "\:")
}

function Write-TextFile($Dir, $Name, $Value) {
  $path = Join-Path $Dir $Name
  [System.IO.File]::WriteAllText($path, [string]$Value, $Utf8NoBom)
  return $Name
}

function Wrap-Text($Value, [int]$MaxChars) {
  $text = [string]$Value
  if ($text.Length -le $MaxChars) {
    return $text
  }
  $chunks = @()
  for ($i = 0; $i -lt $text.Length; $i += $MaxChars) {
    $length = [Math]::Min($MaxChars, $text.Length - $i)
    $chunks += $text.Substring($i, $length)
  }
  return ($chunks -join "`n")
}

function Get-ScriptLines($Config) {
  $scriptPath = Resolve-ProjectPath $Config.subtitles.scriptPath
  if (!(Test-Path -LiteralPath $scriptPath)) {
    return @($Config.brand.subtitle, $Config.brand.slogan, $Config.brand.ctaSubtitle)
  }

  $rawLines = [System.IO.File]::ReadAllLines($scriptPath, [System.Text.Encoding]::UTF8)
  $lines = @()
  foreach ($line in $rawLines) {
    $item = $line.Trim()
    if ($item.Length -eq 0) { continue }
    if ($item.StartsWith("#")) { continue }
    $item = $item -replace "^\s*[-*]\s*", ""
    $item = $item -replace "^\s*\d+[\.\)]\s*", ""
    if ($item.Length -gt 0) {
      $lines += $item
    }
  }
  if ($lines.Count -eq 0) {
    $lines += $Config.brand.subtitle
  }
  return $lines
}

function Add-Input {
  param(
    [ref]$ArgList,
    [string]$PathValue,
    [string]$Kind,
    [double]$Duration
  )
  $resolved = Resolve-ProjectPath $PathValue
  if (!(Test-Path -LiteralPath $resolved)) {
    return $null
  }
  $index = [int](($ArgList.Value | Where-Object { $_ -eq "-i" }).Count)
  if ($Kind -eq "image") {
    $ArgList.Value += @("-loop", "1", "-t", "$Duration", "-i", $resolved)
  } elseif ($Kind -eq "video") {
    $ArgList.Value += @("-stream_loop", "-1", "-i", $resolved)
  } else {
    $ArgList.Value += @("-stream_loop", "-1", "-i", $resolved)
  }
  return $index
}

function Get-FirstImages($Config) {
  $dir = Resolve-ProjectPath $Config.assets.caseImagesDir
  if (!(Test-Path -LiteralPath $dir)) {
    return @()
  }
  return @(Get-ChildItem -LiteralPath $dir -File |
    Where-Object { $_.Extension.ToLowerInvariant() -in @(".png", ".jpg", ".jpeg", ".webp") } |
    Sort-Object Name |
    Select-Object -First 3)
}

function Test-AudioStream($PathValue) {
  $resolved = Resolve-ProjectPath $PathValue
  if (!(Test-Path -LiteralPath $resolved)) {
    return $false
  }
  $probe = & ffprobe -v error -select_streams a:0 -show_entries stream=index -of csv=p=0 $resolved 2>$null
  return ($LASTEXITCODE -eq 0 -and ![string]::IsNullOrWhiteSpace(($probe | Out-String)))
}

function Add-Filter([ref]$Filters, [ref]$Current, [ref]$Step, [string]$Body) {
  $next = "v$($Step.Value)"
  $Filters.Value += "[$($Current.Value)]$Body[$next]"
  $Current.Value = $next
  $Step.Value++
}

function Add-DrawText([ref]$Filters, [ref]$Current, [ref]$Step, [string]$Font, [string]$TextFile, [int]$X, [int]$Y, [int]$Size, [string]$Color, [string]$Enable) {
  Add-Filter $Filters $Current $Step "drawtext=fontfile='$Font':textfile='$TextFile':x=${X}:y=${Y}:fontsize=${Size}:fontcolor=${Color}:line_spacing=12:enable='$Enable'"
}

function Add-DrawBox([ref]$Filters, [ref]$Current, [ref]$Step, [string]$X, [string]$Y, [string]$W, [string]$H, [string]$Color, [string]$Enable) {
  Add-Filter $Filters $Current $Step "drawbox=x=${X}:y=${Y}:w=${W}:h=${H}:color=${Color}:t=fill:enable='$Enable'"
}

function Add-MediaOverlay([ref]$Filters, [ref]$Current, [ref]$Step, [int]$InputIndex, [string]$Prefix, [int]$X, [int]$Y, [int]$W, [int]$H, [double]$Start, [double]$End) {
  $fit = "$Prefix`Fit"
  $Filters.Value += "[$InputIndex`:v]scale=$W`:$H`:force_original_aspect_ratio=increase,crop=$W`:$H,setsar=1,trim=duration=$End,setpts=PTS-STARTPTS[$fit]"
  $previous = $Current.Value
  $next = "v$($Step.Value)"
  $Filters.Value += "[$previous][$fit]overlay=x=${X}:y=${Y}:enable='between(t,$Start,$End)'[$next]"
  $Current.Value = $next
  $Step.Value++
}

function Render-Version($Config, $Version, $ScriptLines, [switch]$DryRun) {
  $duration = [double]$Config.duration
  $width = [int]$Version.width
  $height = [int]$Version.height
  $isVertical = $Version.name -eq "9x16"
  $outFile = Resolve-OutputPath $Version.output
  $outDir = Split-Path -Parent $outFile
  $workDir = Join-Path $outDir ".render-$($Version.name)"
  New-Item -ItemType Directory -Force -Path $outDir | Out-Null
  New-Item -ItemType Directory -Force -Path $workDir | Out-Null

  $titleFile = Write-TextFile $workDir "title.txt" $Config.brand.title
  $subtitleFile = Write-TextFile $workDir "subtitle.txt" $Config.brand.subtitle
  $sloganFile = Write-TextFile $workDir "slogan.txt" $Config.brand.slogan
  $ctaTitleFile = Write-TextFile $workDir "cta-title.txt" $Config.brand.ctaTitle
  $ctaSubtitleFile = Write-TextFile $workDir "cta-subtitle.txt" $Config.brand.ctaSubtitle
  $screenLabelFile = Write-TextFile $workDir "screen-label.txt" $Config.labels.screenArea
  $talkingLabelFile = Write-TextFile $workDir "talking-label.txt" $Config.labels.talkingHeadArea
  $caseLabelFile = Write-TextFile $workDir "case-label.txt" $Config.labels.caseArea
  $missingScreenFile = Write-TextFile $workDir "missing-screen.txt" $Config.labels.missingScreen
  $missingTalkingFile = Write-TextFile $workDir "missing-talking.txt" $Config.labels.missingTalkingHead
  $missingCaseFile = Write-TextFile $workDir "missing-case.txt" $Config.labels.missingCase
  $missingLogoFile = Write-TextFile $workDir "missing-logo.txt" $Config.labels.missingLogo
  $speakerTitleFile = Write-TextFile $workDir "speaker-title.txt" $(if ($Config.labels.speakerTitle) { $Config.labels.speakerTitle } else { "KANA AI" })
  $speakerStatusFile = Write-TextFile $workDir "speaker-status.txt" $(if ($Config.labels.speakingStatus) { $Config.labels.speakingStatus } else { "SPEAKING" })
  $speakerAudioFile = Write-TextFile $workDir "speaker-audio.txt" $(if ($Config.labels.screenAudioStatus) { $Config.labels.screenAudioStatus } else { "SCREEN AUDIO" })

  $ffmpegInputs = @("-y", "-f", "lavfi", "-i", "color=c=0x050806:s=$($width)x$($height):d=$duration`:r=$($Config.fps)", "-f", "lavfi", "-t", "$duration", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000")
  $argsRef = [ref]$ffmpegInputs
  $screenIndex = Add-Input $argsRef $Config.assets.screenRecording "video" $duration
  $screenHasAudio = ($screenIndex -ne $null -and (Test-AudioStream $Config.assets.screenRecording))
  $logoIndex = Add-Input $argsRef $Config.assets.logo "image" $duration
  $imageIndexes = @()
  foreach ($img in Get-FirstImages $Config) {
    $imageIndexes += Add-Input $argsRef $img.FullName "image" $duration
  }
  $bgmIndex = Add-Input $argsRef $Config.assets.backgroundMusic "audio" $duration
  $voiceIndex = Add-Input $argsRef $Config.assets.voiceover "audio" $duration

  $filters = @()
  $current = "bg"
  $step = 1
  $filters += "[0:v]format=rgba,drawgrid=width=96:height=96:thickness=1:color=0x19f59b@0.18,drawbox=x=0:y='mod(t*180\,ih)':w=iw:h=3:color=0x19f59b@0.55:t=fill,drawbox=x=0:y=0:w=iw:h=ih:color=0x020805@0.22:t=fill[$current]"
  $filtersRef = [ref]$filters
  $currentRef = [ref]$current
  $stepRef = [ref]$step

  if ($isVertical) {
    $captionSize = [int]$Config.subtitles.verticalFontSize
    $captionMaxChars = 12
    $titleX = 70; $titleY = 220; $subtitleY = 380; $sloganY = 480
    $screenX = 70; $screenY = 570; $screenW = 940; $screenH = 560
    $talkX = 70; $talkY = 1145; $talkW = 940; $talkH = 200
    $caseX = @(90, 90, 90); $caseY = @(610, 900, 1190); $caseW = 900; $caseH = 245
    $captionY = 1420
    $logoX = 70; $logoY = 68; $logoW = 190
  } else {
    $captionSize = [int]$Config.subtitles.horizontalFontSize
    $captionMaxChars = 24
    $titleX = 110; $titleY = 230; $subtitleY = 372; $sloganY = 455
    $screenX = 110; $screenY = 235; $screenW = 1120; $screenH = 540
    $talkX = 1390; $talkY = 325; $talkW = 360; $talkH = 450
    $caseX = @(125, 675, 1225); $caseY = @(365, 365, 365); $caseW = 430; $caseH = 355
    $captionY = 805
    $logoX = 84; $logoY = 64; $logoW = 170
  }

  $captionFiles = @()
  for ($i = 0; $i -lt $ScriptLines.Count; $i++) {
    $captionFiles += Write-TextFile $workDir ("caption-{0:D2}.txt" -f ($i + 1)) (Wrap-Text $ScriptLines[$i] $captionMaxChars)
  }
  $panelCaptionFiles = @()
  $panelCaptionMaxChars = $(if ($isVertical) { 11 } else { 11 })
  for ($i = 0; $i -lt $ScriptLines.Count; $i++) {
    $panelCaptionFiles += Write-TextFile $workDir ("panel-caption-{0:D2}.txt" -f ($i + 1)) (Wrap-Text $ScriptLines[$i] $panelCaptionMaxChars)
  }
  $captionStart = 0.0
  $captionDuration = [Math]::Max(3.0, ($duration / $captionFiles.Count))

  Add-DrawBox $filtersRef $currentRef $stepRef "54" "48" "$($width - 108)" "$($height - 96)" "0x19f59b@0.10" "between(t,0,$duration)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $titleFile $titleX $titleY $(if ($isVertical) { 82 } else { 92 }) "0xf2fff8" "between(t,0,8)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontRegular $subtitleFile $titleX $subtitleY $(if ($isVertical) { 44 } else { 46 }) "0xd7ffe9" "between(t,0,8)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontRegular $sloganFile $titleX $sloganY $(if ($isVertical) { 36 } else { 36 }) "0x7cffc8" "between(t,0,8)"

  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $titleFile $titleX 190 $(if ($isVertical) { 50 } else { 52 }) "0x7cffc8" "between(t,8,18)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $sloganFile $titleX $(if ($isVertical) { 330 } else { 315 }) $(if ($isVertical) { 54 } else { 66 }) "0xf2fff8" "between(t,8,18)"

  Add-DrawBox $filtersRef $currentRef $stepRef "$screenX" "$screenY" "$screenW" "$screenH" "0x07100b@0.92" "between(t,18,40)"
  Add-DrawBox $filtersRef $currentRef $stepRef "$screenX" "$screenY" "$screenW" "$screenH" "0x19f59b@0.14" "between(t,18,40)"
  if ($screenIndex -ne $null) {
    Add-MediaOverlay $filtersRef $currentRef $stepRef $screenIndex "screen" $screenX $screenY $screenW $screenH 18 40
  } else {
    Add-DrawText $filtersRef $currentRef $stepRef $FontBold $screenLabelFile ($screenX + 36) ($screenY + 36) $(if ($isVertical) { 42 } else { 38 }) "0x19f59b" "between(t,18,40)"
    Add-DrawText $filtersRef $currentRef $stepRef $FontRegular $missingScreenFile ($screenX + 36) ($screenY + 130) $(if ($isVertical) { 32 } else { 30 }) "0xd7ffe9" "between(t,18,40)"
  }

  Add-DrawBox $filtersRef $currentRef $stepRef "$talkX" "$talkY" "$talkW" "$talkH" "0x07100b@0.94" "between(t,18,40)"
  Add-DrawBox $filtersRef $currentRef $stepRef "$($talkX + 22)" "$($talkY + 22)" "$($talkW - 44)" "2" "0x19f59b@0.82" "between(t,18,40)"
  if ($isVertical) {
    $speakerLogoX = $talkX + 28; $speakerLogoY = $talkY + 46; $speakerLogoSize = 78
    $speakerTitleX = $talkX + 32; $speakerTitleY = $talkY + 60; $speakerTitleSize = 24
    $talkingLabelX = $talkX + 130; $talkingLabelY = $talkY + 44; $talkingLabelSize = 32
    $speakerAudioX = $talkX + 130; $speakerAudioY = $talkY + 90; $speakerAudioSize = 24
    $speakerStatusX = $talkX + 130; $speakerStatusY = $talkY + 138; $speakerStatusSize = 30
    $panelCaptionX = $talkX + 360; $panelCaptionY = $talkY + 46; $panelCaptionSize = 22
    $waveStartX = $talkX + 720; $waveBase = $talkY + 118; $waveStep = 23; $waveW = 8
  } else {
    $speakerLogoX = $talkX + 30; $speakerLogoY = $talkY + 52; $speakerLogoSize = 92
    $speakerTitleX = $talkX + 38; $speakerTitleY = $talkY + 71; $speakerTitleSize = 28
    $talkingLabelX = $talkX + 42; $talkingLabelY = $talkY + 165; $talkingLabelSize = 34
    $speakerAudioX = $talkX + 42; $speakerAudioY = $talkY + 214; $speakerAudioSize = 24
    $speakerStatusX = $talkX + 42; $speakerStatusY = $talkY + 378; $speakerStatusSize = 32
    $panelCaptionX = $talkX + 42; $panelCaptionY = $talkY + 255; $panelCaptionSize = 24
    $waveStartX = $talkX + 42; $waveBase = $talkY + 320; $waveStep = 30; $waveW = 12
  }
  Add-DrawBox $filtersRef $currentRef $stepRef "$speakerLogoX" "$speakerLogoY" "$speakerLogoSize" "$speakerLogoSize" "0x19f59b@0.92" "between(t,18,40)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $speakerTitleFile $speakerTitleX $speakerTitleY $speakerTitleSize "0x06100b" "between(t,18,40)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $talkingLabelFile $talkingLabelX $talkingLabelY $talkingLabelSize "0x7cffc8" "between(t,18,40)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontRegular $speakerAudioFile $speakerAudioX $speakerAudioY $speakerAudioSize "0xd7ffe9" "between(t,18,40)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $speakerStatusFile $speakerStatusX $speakerStatusY $speakerStatusSize "0xffef99" "between(t,18,40)"
  for ($i = 0; $i -lt 8; $i++) {
    $waveX = $waveStartX + ($i * $waveStep)
    $waveHeight = "'28+38*abs(sin(t*5.4+$i*0.74))'"
    $waveY = "'$waveBase-(14+19*abs(sin(t*5.4+$i*0.74)))'"
    Add-DrawBox $filtersRef $currentRef $stepRef "$waveX" $waveY "$waveW" $waveHeight "0x19f59b@0.86" "between(t,18,40)"
  }
  for ($i = 0; $i -lt $panelCaptionFiles.Count; $i++) {
    $start = [Math]::Round($captionStart + ($i * $captionDuration), 2)
    $end = [Math]::Round([Math]::Min($duration, $start + $captionDuration), 2)
    Add-DrawText $filtersRef $currentRef $stepRef $FontRegular $panelCaptionFiles[$i] $panelCaptionX $panelCaptionY $panelCaptionSize "0xf2fff8" "between(t,$start,$end)*between(t,18,40)"
  }

  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $caseLabelFile $titleX $(if ($isVertical) { 430 } else { 235 }) $(if ($isVertical) { 56 } else { 64 }) "0xf2fff8" "between(t,40,52)"
  for ($i = 0; $i -lt 3; $i++) {
    Add-DrawBox $filtersRef $currentRef $stepRef "$($caseX[$i])" "$($caseY[$i])" "$caseW" "$caseH" "0x0b1712@0.92" "between(t,40,52)"
    if ($i -lt $imageIndexes.Count -and $imageIndexes[$i] -ne $null) {
      Add-MediaOverlay $filtersRef $currentRef $stepRef $imageIndexes[$i] "case$i" $caseX[$i] $caseY[$i] $caseW $caseH 40 52
    } else {
      Add-DrawText $filtersRef $currentRef $stepRef $FontRegular $missingCaseFile ($caseX[$i] + 28) ($caseY[$i] + [Math]::Floor($caseH / 2) - 20) $(if ($isVertical) { 30 } else { 28 }) "0xd7ffe9" "between(t,40,52)"
    }
  }

  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $ctaTitleFile $titleX $(if ($isVertical) { 520 } else { 285 }) $(if ($isVertical) { 74 } else { 92 }) "0xf2fff8" "between(t,52,60)"
  Add-DrawText $filtersRef $currentRef $stepRef $FontBold $ctaSubtitleFile $titleX $(if ($isVertical) { 700 } else { 430 }) $(if ($isVertical) { 48 } else { 54 }) "0xffef99" "between(t,52,60)"

  if ($logoIndex -ne $null) {
    $logoFit = "logoFit"
    $filters += "[$logoIndex`:v]scale=$logoW`:-1,setsar=1,trim=duration=$duration,setpts=PTS-STARTPTS[$logoFit]"
    Add-Filter $filtersRef $currentRef $stepRef "overlay=x=$logoX:y=$logoY"
    $last = $filters[$filters.Count - 1]
    $filters[$filters.Count - 1] = $last -replace "^\[$current\]", "[$current][$logoFit]"
  } else {
    Add-DrawText $filtersRef $currentRef $stepRef $FontBold $missingLogoFile $logoX $logoY $(if ($isVertical) { 36 } else { 34 }) "0x7cffc8" "between(t,0,$duration)"
  }

  Add-DrawBox $filtersRef $currentRef $stepRef "0" "$(if ($isVertical) { 1370 } else { 775 })" "$width" "$(if ($isVertical) { 430 } else { 230 })" "0x020805@0.78" "between(t,0,$duration)"
  for ($i = 0; $i -lt $captionFiles.Count; $i++) {
    $start = [Math]::Round($captionStart + ($i * $captionDuration), 2)
    $end = [Math]::Round([Math]::Min($duration, $start + $captionDuration), 2)
    Add-DrawText $filtersRef $currentRef $stepRef $FontBold $captionFiles[$i] $(if ($isVertical) { 70 } else { 210 }) $captionY $captionSize "0xf4fff8" "between(t,$start,$end)"
  }

  Add-DrawBox $filtersRef $currentRef $stepRef "54" "$($height - 60)" "'(($($width - 108))*t/$duration)'" "6" "0x19f59b@0.95" "between(t,0,$duration)"
  Add-DrawBox $filtersRef $currentRef $stepRef "0" "$(if ($isVertical) { 520 } else { 800 })" "$width" "18" "0x19f59b@0.62" "between(t,7.7,8.0)+between(t,17.7,18.0)+between(t,39.7,40.0)+between(t,51.7,52.0)"
  Add-Filter $filtersRef $currentRef $stepRef "format=yuv420p"

  $audioFilters = @("[1:a]atrim=0:$duration,asetpts=PTS-STARTPTS,volume=0[silent]")
  $audioInputs = @("[silent]")
  if ($screenHasAudio) {
    $audioFilters += "[$screenIndex`:a]atrim=0:$duration,asetpts=PTS-STARTPTS,volume=1.0[screenAudio]"
    $audioInputs += "[screenAudio]"
  }
  if ($bgmIndex -ne $null) {
    $bgmVolume = $(if ($screenHasAudio) { "0.12" } else { "0.22" })
    $audioFilters += "[$bgmIndex`:a]atrim=0:$duration,asetpts=PTS-STARTPTS,volume=$bgmVolume[bgm]"
    $audioInputs += "[bgm]"
  }
  if ($voiceIndex -ne $null -and !$screenHasAudio) {
    $audioFilters += "[$voiceIndex`:a]atrim=0:$duration,asetpts=PTS-STARTPTS,volume=1.0[voice]"
    $audioInputs += "[voice]"
  }
  $audioFilters += "$($audioInputs -join '')amix=inputs=$($audioInputs.Count):duration=longest:dropout_transition=0[a]"

  $filterText = (($filters + $audioFilters) -join ";`n")
  $filterFile = Join-Path $workDir "filter.txt"
  [System.IO.File]::WriteAllText($filterFile, $filterText, $Utf8NoBom)

  if ($DryRun) {
    Write-Host "Prepared $($Version.label): $outFile"
    return
  }

  Push-Location $workDir
  try {
    $ffmpegArgs = $ffmpegInputs + @("-filter_complex_script", "filter.txt", "-map", "[$current]", "-map", "[a]", "-t", "$duration", "-c:v", $Config.render.videoCodec, "-pix_fmt", $Config.render.pixelFormat, "-r", "$($Config.fps)", "-c:a", $Config.render.audioCodec, "-shortest", $outFile)
    & ffmpeg @ffmpegArgs
    if ($LASTEXITCODE -ne 0) {
      throw "FFmpeg failed with exit code $LASTEXITCODE"
    }
  }
  finally {
    Pop-Location
  }
  Write-Host "Rendered $($Version.label): $outFile"
}

$config = Read-Utf8Json $ConfigPath
$scriptLines = Get-ScriptLines $config

foreach ($version in $config.versions) {
  Render-Version $config $version $scriptLines -DryRun:$DryRun
}
