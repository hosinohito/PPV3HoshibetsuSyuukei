function Test-PlaylistIntegration([string]$Dir) {
    $hash1='a'*40;$hash2='b'*40;$hash3='c'*40
    $items=@(
        [pscustomobject]@{Key='2';Song='A';Stars=9.2;Acc=.99;IsClear=$true;Hash=$hash1;BsrKey='1a';Characteristic='Standard';Difficulty='ExpertPlus'},
        [pscustomobject]@{Key='3';Song='Z';Stars=9.3;Acc=$null;IsClear=$false;Hash=$hash2;BsrKey='2b';Characteristic='OneSaber';Difficulty='Hard'},
        [pscustomobject]@{Key='1';Song='A';Stars=9.1;Acc=.03;IsClear=$false;Hash=$hash1;BsrKey='1a';Characteristic='Standard';Difficulty='Expert'},
        [pscustomobject]@{Key='4';Song='B';Stars=9.5;Acc=.72;IsClear=$true;Hash=$hash3;BsrKey='3c';Characteristic='Standard';Difficulty='Normal'},
        [pscustomobject]@{Key='5';Song='C';Stars=9.6;Acc=$null;IsClear=$false;Hash='bad';BsrKey='';Characteristic='Standard';Difficulty='Easy'}
    )
    $all=@{Uncleared=$true;Cleared=$true}
    if((@(Get-PlaylistSelection $items $all).Key -join ',') -cne '1,3,5,4,2'){throw 'Playlist order is wrong.'}
    if((@(Get-PlaylistSelection $items @{Uncleared=$false;Cleared=$true}).Key -join ',') -cne '4,2'){throw 'Only-cleared order is wrong.'}
    if(@(Get-PlaylistSelection $items @{Uncleared=$false;Cleared=$false}).Count){throw 'Unchecked categories should export nothing.'}
    $out=New-StarPlaylist $items $all '9.0–10.0 ★'
    if($out.SongCount -ne 3 -or $out.ChartCount -ne 4 -or $out.Skipped -ne 1){throw 'Playlist counts/deduplication are wrong.'}
    $path=Join-Path $Dir 'test-export.bplist'
    Write-StarPlaylist $path $out
    $raw=[IO.File]::ReadAllBytes($path)
    if($raw[0] -ne 123){throw 'Playlist must start with a JSON object, without a BOM.'}
    $j=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path,[Text.Encoding]::UTF8))
    if(($j.songs.key -join ',') -cne '1a,2b,3c' -or ($j.songs[0].difficulties.name -join ',') -cne 'Expert,ExpertPlus' -or $j.songs[1].difficulties[0].characteristic -cne 'OneSaber'){throw 'Playlist hash grouping or difficulty metadata is wrong.'}
    $prefix='data:image/png;base64,'
    if(!$j.image.StartsWith($prefix)){throw 'Playlist cover URI is wrong.'}
    $png=[Convert]::FromBase64String($j.image.Substring($prefix.Length))
    $ms=[IO.MemoryStream]::new($png)
    try{
        $cover=[Windows.Media.Imaging.PngBitmapDecoder]::new($ms,[Windows.Media.Imaging.BitmapCreateOptions]::None,[Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
        if($cover.Frames[0].PixelWidth -ne 128 -or $cover.Frames[0].PixelHeight -ne 128 -or $png.Length -gt 16000){throw 'Playlist cover size is wrong.'}
    }finally{$ms.Dispose()}
    $exports=@(Get-StarPlaylistExports $items $all '9.0–10.0 ★')
    if(($exports.FileName -join ',') -cne 'PPv3-9.0-10.0-uncleared.bplist,PPv3-9.0-10.0-cleared.bplist'){throw 'Both categories need distinct default filenames.'}
    if($exports[0].Playlist.Skipped -ne 1 -or $exports[1].Playlist.Skipped -ne 0){throw 'Skipped charts must be counted in their own category.'}
    $expected=@('1a,2b','3c,1a')
    $expectedDifficulties=@('Expert,Hard','Normal,ExpertPlus')
    for($i=0;$i -lt $exports.Count;$i++){
        $path=Join-Path $Dir $exports[$i].FileName
        Write-StarPlaylist $path $exports[$i].Playlist
        $list=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path,[Text.Encoding]::UTF8))
        if(($list.songs.key -join ',') -cne $expected[$i] -or (($list.songs | ForEach-Object {$_.difficulties.name}) -join ',') -cne $expectedDifficulties[$i]){throw 'Split export leaked a chart, lost a chart, or changed order.'}
        if($list.playlistTitle -notlike "*$($exports[$i].Label)" -or !$list.image.StartsWith($prefix)){throw 'Split export title or cover is wrong.'}
    }
    $only=@(Get-StarPlaylistExports $items @{Cleared=$true} '9.0–10.0 ★')
    if($only.Count -ne 1 -or $only[0].FileName -cne 'PPv3-9.0-10.0-cleared.bplist'){throw 'One checked category must export one file.'}
    $none=@(Get-StarPlaylistExports $items @{} '9.0–10.0 ★')
    if($none.Count){throw 'Unchecked categories must not export.'}
    $empty=@(Get-StarPlaylistExports @($items | Where-Object IsClear) $all '9.0–10.0 ★')
    if($empty.Count -ne 2 -or $empty[0].Playlist.Value -or !$empty[1].Playlist.Value){throw 'An empty selected category must not create a file.'}
    'Split playlist export: PASS'
    if((Get-BsrCommand '4aBE') -cne '!bsr 4abe' -or (Get-BsrCommand 'https://beatsaver.com/maps/1')){throw 'BSR command is wrong.'}
    "Playlist format/order/cover: PASS ($($png.Length) B)"
}