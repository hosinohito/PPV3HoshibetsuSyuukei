function Read-PlaylistOptions([string]$Dir) {
    try{
        $p=Get-CacheFile $Dir 'playlist-options.json'
        $f=Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        if($f -and $f.Length -le 512){
            $v=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($p)) -ErrorAction Stop
            if($v.Uncleared -is [bool] -and $v.Cleared -is [bool]){
                return @{Uncleared=$v.Uncleared;Cleared=$v.Cleared}
            }
        }
    }catch{}
    return @{Uncleared=$true;Cleared=$false}
}
function Get-PlaylistSelection($Items,$Options) {
    if($Options.Uncleared){
        $Items | Where-Object {!$_.IsClear} | Sort-Object Stars,Song,Diff,Key
    }
    if($Options.Cleared){
        $Items | Where-Object {$_.IsClear} | Sort-Object Acc,Stars,Song,Diff,Key
    }
}
function Get-StarCover([string]$Label) {
    $size=128
    $visual=[Windows.Media.DrawingVisual]::new()
    $g=$visual.RenderOpen()
    try{
        $dark=[Windows.Media.BrushConverter]::new().ConvertFromString('#14233D')
        $steel=[Windows.Media.BrushConverter]::new().ConvertFromString('#1F3756')
        $sky=[Windows.Media.BrushConverter]::new().ConvertFromString('#9DE5E2')
        $g.DrawRectangle($dark,$null,[Windows.Rect]::new(0,0,$size,$size))
        $g.DrawRoundedRectangle($steel,$null,[Windows.Rect]::new(8,8,112,112),12,12)
        $font=[Windows.Media.Typeface]::new('Segoe UI Semibold')
        $culture=[Globalization.CultureInfo]::InvariantCulture
        $dir=[Windows.FlowDirection]::LeftToRight
        $value=[Windows.Media.FormattedText]::new($Label,$culture,$dir,$font,31,[Windows.Media.Brushes]::White,1.0)
        if($value.Width -gt 101){$value.SetFontSize(31*101/$value.Width)}
        $star=[Windows.Media.FormattedText]::new('★',$culture,$dir,$font,24,$sky,1.0)
        $g.DrawText($star,[Windows.Point]::new(($size-$star.Width)/2,19))
        $g.DrawText($value,[Windows.Point]::new(($size-$value.Width)/2,55))
        $small=[Windows.Media.FormattedText]::new('PPv3',$culture,$dir,$font,12,$sky,1.0)
        $g.DrawText($small,[Windows.Point]::new(($size-$small.Width)/2,96))
    }finally{$g.Close()}
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($size,$size,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($visual)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $buffer=[IO.MemoryStream]::new()
    try{$encoder.Save($buffer);return 'data:image/png;base64,'+[Convert]::ToBase64String($buffer.ToArray())}finally{$buffer.Dispose()}
}
function New-StarPlaylist($Items,$Options,[string]$Band) {
    $rows=@(Get-PlaylistSelection $Items $Options)
    $label=($Band -replace '[^0-9.\-–〜～]','')
    if(!$label){$label='PPv3'}
    New-OrderedChartPlaylist $rows "PPv3 $Band" '未クリアは星の昇順、クリア済みは精度の昇順。' $label
}
function New-OrderedChartPlaylist($rows,[string]$Title,[string]$Description,[string]$CoverLabel) {
    $byHash=@{}
    $songs=[Collections.Generic.List[object]]::new()
    $seen=@{}
    $skipped=0
    foreach($r in $rows){
        $hash=[string]$r.Hash
        $mode=[string]$r.Characteristic
        $difficulty=[string]$r.Difficulty
        if($hash -notmatch '\A[0-9A-Fa-f]{40}\z' -or $mode -notmatch '\A[A-Za-z][A-Za-z0-9]{0,30}\z' -or $difficulty -cnotin @('Easy','Normal','Hard','Expert','ExpertPlus')){
            $skipped++;continue
        }
        $hash=$hash.ToUpperInvariant()
        $unique="$hash|$mode|$difficulty"
        if($seen.ContainsKey($unique)){continue}
        $seen[$unique]=$true
        if(!$byHash.ContainsKey($hash)){
            $song=[ordered]@{hash=$hash;songName=$r.Song;difficulties=[Collections.Generic.List[object]]::new()}
            if($r.BsrKey){$song['key']=$r.BsrKey}
            $songs.Add($song)
            $byHash[$hash]=$song
        }
        $byHash[$hash]['difficulties'].Add([ordered]@{characteristic=$mode;name=$difficulty})
    }
    $value=$null
    if($songs.Count){
        $value=[ordered]@{
            playlistTitle=$Title;playlistAuthor='PPv3 Stars'
            playlistDescription=$Description
            image=(Get-StarCover $CoverLabel);songs=$songs.ToArray()
        }
    }
    return [pscustomobject]@{Value=$value;SongCount=$songs.Count;ChartCount=$seen.Count;Skipped=$skipped}
}
function Get-StarPlaylistExports($Items,$Options,[string]$Band) {
    $id=($Band -replace '[^0-9.]+','-').Trim('-')
    foreach($category in @(
        @{Key='Uncleared';Label='未クリア';Suffix='uncleared';Description='未クリア譜面を星の低い順に並べたリストです。'},
        @{Key='Cleared';Label='クリア済み';Suffix='cleared';Description='クリア済み譜面を精度の低い順に並べたリストです。'}
    )){
        if(!$Options[$category.Key]){continue}
        $playlist=New-StarPlaylist $Items @{$category.Key=$true} $Band
        if($playlist.Value){
            $playlist.Value.playlistTitle="PPv3 $Band $($category.Label)"
            $playlist.Value.playlistDescription=$category.Description
        }
        [pscustomobject]@{Label=$category.Label;FileName="PPv3-$id-$($category.Suffix).bplist";Playlist=$playlist}
    }
}
function Write-StarPlaylist([string]$Path,$Playlist) {
    if([IO.Path]::GetExtension($Path) -ine '.bplist' -or !$Playlist.Value){throw 'プレイリストの形式か保存先が正しくありません。'}
    [IO.File]::WriteAllText($Path,(ConvertTo-Json -InputObject $Playlist.Value -Depth 8 -Compress),[Text.UTF8Encoding]::new($false))
}
function Get-BsrCommand([string]$Key) {
    if($Key -match '\A[0-9a-fA-F]{1,16}\z'){return '!bsr '+$Key.ToLowerInvariant()}
    return ''
}