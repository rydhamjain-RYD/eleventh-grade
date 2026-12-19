# Builds the browser demo (tutorial + first story fight) into build/web_demo/.
# Needs: Godot 4.8 editor + the 4.8 export templates installed (web_release.zip), and demo_assets.txt
# (one res:// path per line, produced by running the demo fights with the env var EG_ASSETLOG=1).
# Usage: powershell -File tools/build_web_demo.ps1 -Godot <path to Godot_v4.8-stable_win64_console.exe> -Assets <demo_assets.txt>
param([Parameter(Mandatory)][string]$Godot, [Parameter(Mandatory)][string]$Assets)
$ErrorActionPreference = 'Stop'
$root = Resolve-Path "$PSScriptRoot\.."
$stage = Join-Path $root 'build\web_stage'
$out = Join-Path $root 'build\web_demo'
Remove-Item $stage, $out -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $stage, $out | Out-Null

Copy-Item "$root\project.godot", "$root\main.tscn" $stage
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
foreach ($d in 'assets\fonts', 'assets\shaders', 'assets\fx', 'assets\props', 'assets\audio') { Copy-Item "$root\$d" "$stage\$d" -Recurse }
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
@'
[preset.0]

name="Web"
platform="Web"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter=""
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
html/experimental_virtual_keyboard=false
progressive_web_app/enabled=false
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
Get-ChildItem $out | Select-Object Name, @{n = 'MB'; e = { [math]::Round($_.Length / 1MB, 1) } }
