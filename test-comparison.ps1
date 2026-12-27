function New-ComparisonFixtureMap([string]$Id,[string]$Hash,[string]$Difficulty,[string]$Mode,[decimal]$Stars,[int]$RealmId,[string]$RealmName) {
    $num=switch($Difficulty){'Easy'{1}'Normal'{3}'Hard'{5}'Expert'{7}'ExpertPlus'{9}}
    return [pscustomobject]@{
        id=$Id; map=[pscustomobject]@{hash=$Hash;bsid='ab12';songName="Chart $Hash"}
        difficulty=[pscustomobject]@{rawDifficulty="_$($Difficulty)_Solo$Mode";difficulty=$num;gameMode="Solo$Mode"}
        realm=[pscustomobject]@{realmId=$RealmId;realmName=$RealmName;leaderboardStatus='RANKED';stars=$Stars}
    }
}
function Test-ComparisonIntegration([string]$Dir){
    $old=[Collections.Generic.List[object]]::new()
    $new=[Collections.Generic.List[object]]::new()
    for($i=1;$i -le 105;$i++){
        $hash='{0:x40}' -f $i
        $star=[decimal]5
        $gain=[decimal]$i/100
        $old.Add((New-ComparisonFixtureMap "$i" $hash 'Expert' 'Standard' $star 1 'Default'))
        # Deliberately change cross-realm leaderboard IDs.
        $new.Add((New-ComparisonFixtureMap "$($i+600)" $hash.ToUpperInvariant() 'Expert' 'Standard' ($star+$gain) 2 'PPv3'))
    }
    $hash1='{0:x40}' -f 105
    $old.Add((New-ComparisonFixtureMap '201' $hash1 'ExpertPlus' 'Standard' 8 1 'Default'))
    $new.Add((New-ComparisonFixtureMap '907' $hash1 'ExpertPlus' 'Standard' 11 2 'PPv3'))
    $old.Add((New-ComparisonFixtureMap '202' $hash1 'Expert' 'OneSaber' 12 1 'Default'))
    $new.Add((New-ComparisonFixtureMap '908' $hash1 'Expert' 'OneSaber' 14 2 'PPv3'))
    $old.Add((New-ComparisonFixtureMap '203' ('b'*40) 'Hard' 'Standard' 5 1 'Default'))
    $new.Add((New-ComparisonFixtureMap '909' ('b'*40) 'Hard' 'Standard' 5 2 'PPv3'))
    $old.Add((New-ComparisonFixtureMap '204' ('c'*40) 'Hard' 'Standard' 8 1 'Default'))
    $new.Add((New-ComparisonFixtureMap '910' ('c'*40) 'Hard' 'Standard' 7 2 'PPv3'))
    $old.Add((New-ComparisonFixtureMap '205' ('d'*40) 'Hard' 'Standard' 5 1 'Default'))
    $new.Add((New-ComparisonFixtureMap '205' ('e'*40) 'Hard' 'Standard' 15 2 'PPv3'))
    $date=[datetimeoffset]::UtcNow.ToString('o')
    $v3=@{Schema=1;Realm='PPv3';RealmId=2;At=$date;Rows=$new.ToArray()}
    Write-Ppv3Data $Dir 'ranked.json' $v3
    $p=Join-Path $Dir 'ranked.json'
    $before=(Get-FileHash -LiteralPath $p).Hash
    $calls=[Collections.Generic.List[string]]::new()
    $fixture=$old.ToArray()
    $limit=20
    function Invoke-ScoreSaber([string]$Path){
        $calls.Add($Path)
        if($Path -eq '/realms'){return ,@([pscustomobject]@{id=1;name='Default';hasPP=$true},[pscustomobject]@{id=2;name='PPv3';hasPP=$true})}
        if($Path -notmatch '^/leaderboards\?realmId=1&status=RANKED&limit=20&page=(\d+)$'){throw "Unexpected API call: $Path"}
        $page=[int]$Matches[1]
        $start=($page-1)*$limit
        return [pscustomobject]@{metadata=[pscustomobject]@{page=$page;itemsPerPage=$limit;totalItems=$fixture.Count;totalPages=[Math]::Ceiling($fixture.Count/$limit)};
            data=@($fixture | Select-Object -Skip $start -First $limit)}
    }
    $progress=@{Cancel=$false;Text=''}
    $f=Update-Ppv29Data $progress $Dir $limit
    if($f.Count -ne 110 -or $f.RealmId -ne 1 -or $calls.Count -ne 7 -or (Get-FileHash -LiteralPath $p).Hash -ne $before){
        throw 'PPv2.9 fetch must only save its own complete ranked dataset.'
    }
    $cached=Read-Ppv29Data $Dir
    if($cached.Rows.Count -ne 110 -or $cached.SourceRealm -ne 'Default'){throw 'PPv2.9 cache format is wrong.'}
    $c=Read-StarComparison $Dir
    if($calls.Count -ne 7 -or $c.Matched -ne 109 -or $c.Increased -ne 107 -or $c.Rows.Count -ne 100){throw 'Offline comparison counts/cap are wrong.'}
    if($c.Rows[0].Difficulty -ne 'ExpertPlus' -or $c.Rows[0].Increase -ne 3 -or $c.Rows[1].Characteristic -ne 'OneSaber' -or $c.Rows[1].Increase -ne 2 -or $c.Rows[2].Increase -ne 1.05 -or $c.Rows[99].Increase -ne .08){
        throw 'Incorrect matching, rank ordering or 100-chart cutoff.'
    }
    if((($c.Rows | ForEach-Object Rank) -join ',') -ne ((1..100) -join ',')){throw 'Ranks are incorrect.'}
    $v29path=Join-Path $Dir 'ranked-v29.json'
    $v29before=(Get-FileHash -LiteralPath $v29path).Hash
    $bad=$fixture.Clone()
    $bad[0]=$fixture[1]
    $fixture=$bad
    $failed=$false
    try{[void](Update-Ppv29Data $progress $Dir $limit)}catch{$failed=$true}
    if(!$failed -or (Get-FileHash -LiteralPath $v29path).Hash -ne $v29before -or (Get-FileHash -LiteralPath $p).Hash -ne $before){
        throw 'Invalid fetch replaced a valid cache.'
    }
    $progress.Cancel=$true
    $failed=$false
    try{[void](Update-Ppv29Data $progress $Dir $limit)}catch{$failed=$true}
    if(!$failed -or (Get-FileHash -LiteralPath $v29path).Hash -ne $v29before){throw 'Cancelled fetch replaced a valid cache.'}
    $badIndex=$cached.Rows.Clone()
    $badIndex[0]=New-ComparisonFixtureMap '740' $cached.Rows[1].map.hash 'Expert' 'Standard' 7 1 'Default'
    $failed=$false
    try{[void](Get-ComparisonMapIndex $badIndex 1 'PPv2.9' 'Default')}catch{$failed=$true}
    if(!$failed){throw 'Duplicate cross-realm chart identity accepted.'}
    $playlist=New-ComparisonPlaylist $c.Rows
    if($playlist.ChartCount -ne 100 -or $playlist.SongCount -ne 98 -or $playlist.Skipped -ne 0){throw 'Ranking playlist has incorrect count.'}
    if($playlist.Value.songs[0].hash -cne $hash1.ToUpperInvariant() -or ($playlist.Value.songs[0].difficulties.name -join ',') -ne 'ExpertPlus,Expert,Expert' -or ($playlist.Value.songs[0].difficulties.characteristic -join ',') -ne 'Standard,OneSaber,Standard'){
        throw 'Ranking playlist did not keep the top-ranked song and all matching difficulties.'
    }
    'Comparison acquisition, identity, positive gain, cutoff and playlist: PASS'
}
function Test-ComparisonWindow([string]$Dir){
    $window.FindName('OpenComparison').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    $d=$script:comparisonWindow
    if(!$d -or $d.FindName('Fetch29').Content -ne '2.9取得' -or $d.FindName('Compare3').Content -ne 'v3比較' -or $d.FindName('ExportComparison').IsEnabled){throw 'Comparison WPF window entry point failed.'}
    if(![object]::ReferenceEquals($d,(Open-ComparisonWindow -SmokeOnly))){throw 'Comparison window was duplicated.'}
    $d.FindName('Compare3').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    $clock=[Diagnostics.Stopwatch]::StartNew()
    while($script:comparisonJob -and $clock.Elapsed.TotalSeconds -lt 15){
        $frame=[Windows.Threading.DispatcherFrame]::new()
        [void]$window.Dispatcher.BeginInvoke([Action]{$frame.Continue=$false},[Windows.Threading.DispatcherPriority]::Background)
        [Windows.Threading.Dispatcher]::PushFrame($frame)
        Start-Sleep -Milliseconds 20
    }
    $grid=$d.FindName('ComparisonCharts')
    if($script:comparisonJob -or @($grid.ItemsSource).Count -ne 100 -or $grid.ItemsSource[0].Rank -ne 1 -or !$d.FindName('ExportComparison').IsEnabled){throw "Comparison WPF offline button failed: $($d.FindName('StatusComparison').Text)"}
    $path=Join-Path $Dir 'comparison-test.bplist'
    Export-ComparisonPlaylist $d $path
    if(![IO.File]::Exists($path)){throw "Comparison export failed: $($d.FindName('StatusComparison').Text)"}
    $j=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path))
    $count=0
    foreach($s in $j.songs){$count+=@($s.difficulties).Count}
    if($count -ne 100 -or $j.songs.Count -ne 98){throw 'Comparison exported playlist chart count is wrong.'}
    $d.Close()
    if($script:comparisonWindow -or $script:comparisonResult){throw 'Comparison close did not release its state.'}
    'Comparison WPF open/compare/export/close: PASS'
}
