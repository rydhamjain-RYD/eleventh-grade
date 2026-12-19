# Builds the phone/browser demo (tutorial + first story fight).
#   -Target web     -> build/web_demo/  (Vercel-ready, installable as a home-screen web app)
#   -Target android -> build/android/EleventhGrade.apk  (debug-signed; needs JDK 17 + Android SDK, see docs/MOBILE.md)
# Needs: Godot 4.8 editor + the 4.8 export templates, and the asset list tools/web_demo_assets.txt
# (one res:// path per line; regenerate by running the demo fights with the env var EG_ASSETLOG=1).
# Usage: powershell -File tools/build_web_demo.ps1 -Godot <Godot_v4.8-stable_win64_console.exe> -Assets tools/web_demo_assets.txt [-Target web|android]
param([Parameter(Mandatory)][string]$Godot, [Parameter(Mandatory)][string]$Assets, [ValidateSet('web', 'android')][string]$Target = 'web')
$ErrorActionPreference = 'Stop'
$root = Resolve-Path "$PSScriptRoot\.."
$stage = Join-Path $root "build\stage_$Target"
$out = Join-Path $root ($(if ($Target -eq 'web') { 'build\web_demo' } else { 'build\android' }))
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
if ($Target -eq 'web') { Get-ChildItem $out -Exclude '.vercel', '.env.local' -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force } else { Remove-Item $out -Recurse -Force -ErrorAction SilentlyContinue }
New-Item -ItemType Directory -Force $stage, $out | Out-Null

Copy-Item "$root\project.godot", "$root\main.tscn", "$root\icon.svg" $stage
Copy-Item "$root\scripts" "$stage\scripts" -Recurse
Get-ChildItem "$stage\scripts" -Recurse -Include 'telemetry.cfg' | Remove-Item -ErrorAction SilentlyContinue
# keep a real telemetry.cfg (if the author made one) so the demo records play data
if (Test-Path "$root\scripts\autoload\telemetry.cfg") { Copy-Item "$root\scripts\autoload\telemetry.cfg" "$stage\scripts\autoload\" }

function Stage-File($rel) {
  $src = Join-Path $root $rel
  if (-not (Test-Path $src)) { return }
  $dst = Join-Path $stage $rel
  New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
  Copy-Item $src $dst -Force
}
# always-needed folders
foreach ($d in 'assets\fonts', 'assets\shaders', 'assets\fx', 'assets\props', 'assets\audio', 'assets\ui\touch') {
  New-Item -ItemType Directory -Force (Split-Path "$stage\$d") | Out-Null
  Copy-Item "$root\$d" "$stage\$d" -Recurse
}
# files the demo fights loaded, plus the json next to character art and stages
$dirs = @{}
foreach ($line in Get-Content $Assets) {
  $rel = $line.Trim() -replace '^res://', '' -replace '/', '\'
  if ($rel -eq '') { continue }
  Stage-File $rel
  $dirs[(Split-Path $rel)] = 1
}
foreach ($d in $dirs.Keys) {
  $base = $d -replace '\\(frames|busts)$', ''
  foreach ($j in Get-ChildItem (Join-Path $root $base) -Filter *.json -ErrorAction SilentlyContinue) { Stage-File ($j.FullName.Substring($root.Path.Length + 1)) }
}
Stage-File 'assets\stages\floors.json'
# "keep" importer: ship image/audio/font files byte-for-byte (the game decodes them itself at runtime)
Get-ChildItem "$stage\assets" -Recurse -File -Include *.png, *.jpg, *.wav, *.ogg, *.mp3, *.ttf | ForEach-Object {
  Set-Content -Path "$($_.FullName).import" -Value "[remap]`n`nimporter=`"keep`"`n" -Encoding ascii
}

if ($Target -eq 'web') {
@'
[preset.0]

name="Web"
platform="Web"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="scripts/autoload/telemetry.cfg"
exclude_filter=""
export_path="../web_demo/index.html"
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false

[preset.0.options]

custom_template/debug=""
custom_template/release=""
variant/extensions_support=false
variant/thread_support=true
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
html/export_icon=true
html/custom_html_shell=""
html/head_include=""
html/canvas_resize_policy=2
html/focus_canvas_on_start=true
html/experimental_virtual_keyboard=true
progressive_web_app/enabled=true
progressive_web_app/ensure_cross_origin_isolation_headers=true
progressive_web_app/offline_page=""
progressive_web_app/display=1
progressive_web_app/orientation=2
progressive_web_app/icon_144x144=""
progressive_web_app/icon_180x180=""
progressive_web_app/icon_512x512=""
progressive_web_app/background_color=Color(0.1, 0.1, 0.14, 1)
'@ | Set-Content "$stage\export_presets.cfg" -Encoding ascii
  & $Godot --headless --path $stage --import 2>&1 | Select-Object -Last 3
  & $Godot --headless --path $stage --export-release "Web" "$out\index.html" 2>&1 | Select-Object -Last 8
@'
{
  "headers": [
    {"source": "/(.*)", "headers": [
      {"key": "Cross-Origin-Opener-Policy", "value": "same-origin"},
      {"key": "Cross-Origin-Embedder-Policy", "value": "require-corp"}
    ]}
  ]
}
'@ | Set-Content "$out\vercel.json" -Encoding ascii
} else {
@'
[preset.0]

name="Android"
platform="Android"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="scripts/autoload/telemetry.cfg"
exclude_filter=""
export_path="../android/EleventhGrade.apk"
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false

[preset.0.options]

custom_template/debug=""
custom_template/release=""
gradle_build/use_gradle_build=false
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
version/code=1
version/name="0.1"
package/unique_name="com.rydhamjain.eleventhgrade"
package/name="Eleventh Grade"
package/signed=true
screen/immersive_mode=true
screen/orientation=0
permissions/internet=true
'@ | Set-Content "$stage\export_presets.cfg" -Encoding ascii
  & $Godot --headless --path $stage --import 2>&1 | Select-Object -Last 3
  & $Godot --headless --path $stage --export-debug "Android" "$out\EleventhGrade.apk" 2>&1 | Select-Object -Last 10
}
Get-ChildItem $out | Select-Object Name, @{n = 'MB'; e = { [math]::Round($_.Length / 1MB, 1) } }
