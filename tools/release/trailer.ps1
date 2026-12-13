# Cut only the recorded game and its own stereo mix. The capture script runs at 30 fps.
param([Parameter(Mandatory)][string]$Recording,[Parameter(Mandatory)][string]$Output)
$ErrorActionPreference = 'Stop'
$Recording = (Resolve-Path -LiteralPath $Recording).Path
if (Test-Path -LiteralPath $Output) {throw 'Choose a new output file.'}
$probe = & ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate,nb_frames -of json $Recording | ConvertFrom-Json
$v = $probe.streams[0]
if ($v.width -ne 1920 -or $v.height -ne 1080 -or $v.r_frame_rate -ne '30/1' -or [int]$v.nb_frames -ne 1523) {
    throw 'Capture tools/release/capture.gd in a disposable 1920x1080 project at 30 FPS before editing.'
}
$cuts = @(@(34,141),@(155,239),@(272,370),@(684,838),@(411,522),@(893,959),@(998,1162),@(1270,1447),@(1466,1522))
$filter = @()
$join = ''
$frames = 0
for ($i=0; $i -lt $cuts.Count; $i++) {
    $start,$end = $cuts[$i]
    $frames += $end-$start
    $fade = [Math]::Round(($end-$start)/30-0.1,3).ToString([cultureinfo]::InvariantCulture)
    $filter += "[0:v]trim=start_frame=$start" + ":end_frame=$end,setpts=PTS-STARTPTS[v$i]"
    $filter += "[0:a]atrim=start_sample=$($start*1600):end_sample=$($end*1600),asetpts=PTS-STARTPTS,afade=t=in:d=0.03,afade=t=out:st=$fade" + ":d=0.1[a$i]"
    $join += "[v$i][a$i]"
}
$filter += $join + "concat=n=$($cuts.Count):v=1:a=1[film][mix]"
$filter += "[film]fade=t=in:s=0:n=5,fade=t=out:s=$($frames-14):n=14,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[out]"
$filter += "[mix]acompressor=threshold=0.08:ratio=3:attack=10:release=180:makeup=2.6,alimiter=limit=0.91:level=false[sound]"
& ffmpeg -nostdin -loglevel error -threads 3 -i $Recording -filter_complex_threads 3 -filter_complex ($filter -join ';') -map '[out]' -map '[sound]' -threads 4 -c:v libx264 -preset fast -b:v 14M -maxrate 20M -bufsize 28M -colorspace bt709 -color_range tv -c:a aac -b:a 256k -movflags +faststart $Output
if ($LASTEXITCODE -ne 0) {throw 'Trailer encoding failed.'}
