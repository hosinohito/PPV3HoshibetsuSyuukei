function Resolve-Ppv3Realm($Realms) {
    # Windows PowerShell and PowerShell 7 enumerate a top-level JSON array differently.
    foreach($record in @($Realms)) {
        foreach($r in @($record)){
            if($r.name -eq 'PPv3' -and $r.hasPP -eq $true){$r}
        }
    }
}
function ConvertTo-PlayerId([string]$InputText) {
    $id=$InputText.Trim()
    if($id -match '^https://(?:www\.)?scoresaber\.com/(?:u|player)/([0-9]{1,24})/?(?:[?#].*)?$'){$id=$Matches[1]}
    if($id -notmatch '^[0-9]{1,24}$'){throw 'ScoreSaberの数値IDかプロフィールURLを入力してください。'}
    return $id
}
function Invoke-ScoreSaber([string]$Path) {
    for($i=0;$i -lt 4;$i++){
        try{return Invoke-RestMethod -Uri ('https://scoresaber.com/api/v2'+$Path) -Method Get -TimeoutSec 22 -Headers @{Accept='application/json'} -ErrorAction Stop}
        catch{
            $status=0
            try{$status=[int]$_.Exception.Response.StatusCode}catch{}
            if($status -eq 404){throw 'ScoreSaberでこのIDが見つかりません。'}
            if($i -eq 3 -or ($status -gt 0 -and $status -notin 429,500,502,503,504)){
                if($status){throw "ScoreSaberへの接続に失敗しました (HTTP $status)。"}
                throw 'ScoreSaberから応答がありません。接続を確認してもう一度お試しください。'
            }
            $wait=[int][Math]::Pow(2,$i+1)
            try{
                $raw=[string]$_.Exception.Response.Headers['Retry-After']
                $secs=0
                if([int]::TryParse($raw,[ref]$secs)){
                    if($secs -gt 25){throw 'RATE_WAIT'}
                    $wait=[Math]::Max($wait,$secs)
                }
            }catch { if($_.Exception.Message -eq 'RATE_WAIT'){throw 'ScoreSaberの取得回数制限に達しました。少し時間をおいて再試行してください。'} }
            Start-Sleep -Seconds $wait
        }
    }
}
function Get-ScoreSaberPages([string]$Path,[string]$Label,[hashtable]$Progress) {
    $all=[System.Collections.Generic.List[object]]::new()
    $page=1
    do {
        if($Progress.Cancel){throw 'キャンセルしました。'}
        $Progress.Text="$Label $page ページ目を取得中…"
        $res=Invoke-ScoreSaber "$Path&page=$page"
        $m=$res.metadata
        if($null -eq $m -or $null -eq $res.PSObject.Properties['data'] -or [int]$m.page -ne $page -or $m.totalPages -gt 2000){
            throw 'ScoreSaberの応答形式が変わったため、集計を中止しました。'
        }
        $n=[int]$m.totalPages
        if($page -eq 1){$last=[Math]::Max(1,$n);$total=[int]$m.totalItems}
        if([int]$m.totalItems -ne $total -or [Math]::Max(1,$n) -ne $last){
            throw '取得中にScoreSaberの件数が変わりました。もう一度集計してください。'
        }
        $rows=@($res.data)
        if($rows.Count -and $null -eq $rows[0]){$rows=@()}
        foreach($v in $rows){$all.Add($v)}
        if($page -lt $last -and $rows.Count -ne [int]$m.itemsPerPage){throw '一覧の取得が途中で途切れました。再試行してください。'}
        $Progress.Text="$Label $page / $last ページ"
        $page++
    } while($page -le $last)
    if($all.Count -ne $total){throw '一覧の取得件数が一致しません。再試行してください。'}
    return ,$all.ToArray()
}
function Get-RankedMapIndex([object[]]$Rows,[int]$RealmId,[string]$Label='PPv3') {
    $maps=@{}
    foreach($row in $Rows){
        if([int]$row.realm.realmId -ne $RealmId -or $row.realm.leaderboardStatus -ne 'RANKED' -or $null -eq $row.realm.stars){
            throw "$Label 以外の譜面が返されたため、混在を避けて集計を中止しました。"
        }
        $key=[string]$row.id
        if(!$key -or $maps.ContainsKey($key)){throw 'ランク譜面一覧に重複がありました。再試行してください。'}
        $star=[decimal]$row.realm.stars
        if($star -lt 0){throw '星の値が不正です。'}
        $raw=[string]$row.difficulty.rawDifficulty
        $hash=[string]$row.map.hash
        $bsr=[string]$row.map.bsid
        $mode=[string]$row.difficulty.gameMode
        $difficulty=''
        if($raw -match '\A_?(ExpertPlus|Expert|Hard|Normal|Easy)_([A-Za-z][A-Za-z0-9]*)\z'){
            $difficulty=$Matches[1]
            if(!$mode){$mode=$Matches[2]}
        }
        if(!$difficulty){
            $difficulty=switch([string]$row.difficulty.difficulty){'1'{'Easy'}'3'{'Normal'}'5'{'Hard'}'7'{'Expert'}'9'{'ExpertPlus'}default{''}}
        }
        $mode=$mode -creplace '^Solo',''
        if($bsr -notmatch '\A[0-9a-fA-F]{1,16}\z'){$bsr=''}
        $maps[$key]=[pscustomobject]@{Key=$key;Stars=$star;Song=[string]$row.map.songName;Cover=[string]$row.map.coverUrl;Diff=$raw.TrimStart('_').Replace('_',' / ');
            Hash=$hash;BsrKey=$bsr.ToLowerInvariant();Difficulty=$difficulty;Characteristic=$mode}
    }
    return $maps
}
function Find-PersonalClears([object[]]$Rows,[hashtable]$Maps,[int]$RealmId,[switch]$ZeroPpIsFail) {
    $best=@{}
    foreach($e in $Rows){
        $key=[string]$e.leaderboard.id
        if(!$Maps.ContainsKey($key) -or [int]$e.leaderboard.realm.realmId -ne $RealmId -or $e.score.playOutcome -ne 'CLEAR'){continue}
        $s=$e.score
        if($null -eq $s.accuracy -or $null -eq $s.pp){throw 'クリア記録に精度またはPPがないため、平均を確定できません。'}
        $a=[double]$s.accuracy;$p=[double]$s.pp
        if([double]::IsNaN($a) -or $a -lt 0 -or $a -gt 1 -or [double]::IsNaN($p) -or [double]::IsInfinity($p) -or $p -lt 0){throw 'スコアの精度またはPPの値が不正です。'}
        if($ZeroPpIsFail -and $p -eq 0){continue}
        $this=[pscustomobject]@{Personal=($s.personalBest -eq $true);Pp=$p;Acc=$a;Score=[long]$s.modifiedScore;ScoreId=[string]$s.id;HasReplay=($s.hasReplay -eq $true)}
        if(!$best.ContainsKey($key)){$best[$key]=$this;continue}
        $old=$best[$key]
        if(($this.Personal -and !$old.Personal) -or ($this.Personal -eq $old.Personal -and ($p -gt $old.Pp -or ($p -eq $old.Pp -and $this.Score -gt $old.Score)))){$best[$key]=$this}
    }
    return $best
}
function Find-PersonalFails([object[]]$Rows,[hashtable]$Maps,[int]$RealmId,[switch]$ZeroPpIsFail) {
    $counts=@{}
    $seen=[System.Collections.Generic.HashSet[string]]::new()
    foreach($e in $Rows){
        $key=[string]$e.leaderboard.id
        if(!$Maps.ContainsKey($key) -or [int]$e.leaderboard.realm.realmId -ne $RealmId){continue}
        $s=$e.score
        $isZeroClear=$ZeroPpIsFail -and $s.playOutcome -eq 'CLEAR' -and $null -ne $s.pp -and [double]$s.pp -eq 0
        if($s.playOutcome -notin @('FAIL','FAILED') -and !$isZeroClear){continue}
        $sid=[string]$e.score.id
        if($sid -and !$seen.Add($sid)){continue}
        $counts[$key]=[int]$counts[$key]+1
    }
    return $counts
}
function Format-StarPp($Value,[int]$Cleared,[int]$Awarded) {
    if(!$Cleared){return '—'}
    if(!$Awarded){return '付与なし'}
    if($Value -gt 0 -and $Value -lt .005){return '<0.01'}
    return ('{0:N2}' -f $Value)
}
function Get-StarRows([hashtable]$Maps,[hashtable]$Clears,[decimal]$Step,[hashtable]$Failures=@{}) {
    $bins=@{}
    foreach($m in $Maps.Values){
        $low=[decimal]::Floor($m.Stars/$Step)*$Step
        if(!$bins.ContainsKey($low)){
            $bins[$low]=[pscustomobject]@{Low=$low;Total=0;Cleared=0;Failed=0;AccSum=0.0;PpSum=0.0;PpAwarded=0;PpValues=[System.Collections.Generic.List[double]]::new()}
        }
        $v=$bins[$low]; $v.Total++; $v.Failed += [int]$Failures[$m.Key]
        if($Clears.ContainsKey($m.Key)){
            $s=$Clears[$m.Key];$v.Cleared++;$v.AccSum+=$s.Acc;$v.PpSum+=$s.Pp;$v.PpValues.Add($s.Pp);if($s.Pp -gt 0){$v.PpAwarded++}
        }
    }
    foreach($v in ($bins.Values | Sort-Object Low)){
        $label=('{0:0.0#} ～ {1:0.0#} 未満' -f $v.Low,($v.Low+$Step))
        $pp=if($v.Cleared){$v.PpSum/$v.Cleared}else{$null}
        $min=$median=$max=$null
        if($v.Cleared){
            $v.PpValues.Sort()
            $mid=[int][Math]::Floor($v.Cleared/2)
            $min=$v.PpValues[0];$max=$v.PpValues[$v.Cleared-1]
            $median=if($v.Cleared % 2){$v.PpValues[$mid]}else{($v.PpValues[$mid-1]/2)+($v.PpValues[$mid]/2)}
        }
        $ppDisplay=Format-StarPp $pp $v.Cleared $v.PpAwarded
        $ppDetail=if($v.Cleared){'PP付与あり {0:N0} / {1:N0} クリア。平均の分母は全クリア。' -f $v.PpAwarded,$v.Cleared}else{'クリアなし'}
        [pscustomobject]@{Low=$v.Low;Band=$label;Total=$v.Total;Cleared=$v.Cleared;Failed=$v.Failed;Rate=([double]$v.Cleared/$v.Total);
            Acc=if($v.Cleared){$v.AccSum/$v.Cleared}else{$null};Pp=$pp;PpDisplay=$ppDisplay;PpDetail=$ppDetail;
            PpMedian=$median; PpMin=$min; PpMax=$max;
            PpMedianDisplay=(Format-StarPp $median $v.Cleared $v.PpAwarded);
            PpMinDisplay=(Format-StarPp $min $v.Cleared $v.PpAwarded);
            PpMaxDisplay=(Format-StarPp $max $v.Cleared $v.PpAwarded)}
    }
}

function Get-CacheFile([string]$Dir,[string]$Name,[switch]$Create) {
    if($Name -notmatch '\A(ranked|ranked-v29|scores-[0-9]{1,24}|last-player|playlist-options)\.json\z'){throw '保存ファイル名が不正です。'}
    if($Create){[void][IO.Directory]::CreateDirectory($Dir)}
    $d=Get-Item -LiteralPath $Dir -Force -ErrorAction SilentlyContinue
    if($null -eq $d){return (Join-Path $Dir $Name)}
    if(!$d.PSIsContainer -or ($d.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'dataフォルダーは通常のフォルダーにしてください。'}
    $p=Join-Path $Dir $Name
    $f=Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    if($f -and ($f.PSIsContainer -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint))){throw '保存データが通常のファイルではありません。'}
    return $p
}
function Read-Ppv3Data([string]$Dir,[string]$Name) {
    $p=Get-CacheFile $Dir $Name
    if(![IO.File]::Exists($p)){return}
    $v=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($p)) -ErrorAction Stop
    if($v.Schema -ne 1 -or $v.Realm -ne 'PPv3' -or !$v.RealmId -or !$v.At -or $null -eq $v.PSObject.Properties['Rows'] -or $null -eq $v.Rows){throw '保存データの形式が不正です。全件再取得してください。'}
    return $v
}
function Write-Ppv3Data([string]$Dir,[string]$Name,$Data) {
    $p=Get-CacheFile $Dir $Name -Create
    $tmp=Join-Path $Dir ('.write-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try{
        $json=ConvertTo-Json -InputObject $Data -Depth 24 -Compress
        [IO.File]::WriteAllText($tmp,$json,[Text.UTF8Encoding]::new($false))
        if([IO.File]::Exists($p)){[IO.File]::Replace($tmp,$p,[System.Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($tmp,$p)}
    }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
}
function Read-LastPlayerId([string]$Dir) {
    try {
        $p=Get-CacheFile $Dir 'last-player.json'
        $f=Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        if(!$f -or $f.Length -gt 256){return ''}
        $v=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($p)) -ErrorAction Stop
        if($v -and $v.PlayerId -is [string] -and $v.PlayerId -cmatch '\A[0-9]{1,24}\z'){return $v.PlayerId}
    }catch{}
    return ''
}
function Save-LastPlayerId([string]$Dir,[string]$PlayerId) {
    if($PlayerId -cnotmatch '\A[0-9]{1,24}\z'){return}
    if((Read-LastPlayerId $Dir) -cne $PlayerId){
        Write-Ppv3Data $Dir 'last-player.json' @{PlayerId=$PlayerId}
    }
}
function Get-Ppv3Date($Value) {
    if($Value -is [datetime]){return ([datetimeoffset]$Value).UtcTicks}
    $parsed=[datetimeoffset]::MinValue
    if([datetimeoffset]::TryParse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)){return $parsed.UtcTicks}
    return [long]0
}
function Get-RecentDelta([string]$Path,[object[]]$Old,[hashtable]$Progress,[int]$PageSize) {
    if(!$Old.Count){return}
    $original=@{}
    $cut=[long]0
    foreach($r in $Old){
        $id=[string]$r.score.id;$tick=Get-Ppv3Date $r.score.createdAt
        if(!$id -or !$tick -or $original.ContainsKey($id)){return}
        $original[$id]=$r
        if($tick -gt $cut){$cut=$tick}
    }
    $seen=@{}; $total=-1; $prev=[long]::MaxValue
    $overlap=$false
    for($page=1;$page -le 2000;$page++){
        if($Progress.Cancel){throw 'キャンセルしました。'}
        $Progress.Text="差分スコア $page ページ目を取得中…"
        $p=Invoke-ScoreSaber "$Path&page=$page"
        $m=$p.metadata
        if($null -eq $m -or $null -eq $m.totalItems -or [int]$m.page -ne $page -or [int]$m.totalPages -gt 2000){return}
        if($page -eq 1){$total=[int]$m.totalItems;$last=[Math]::Max(1,[int]$m.totalPages)}
        if([int]$m.totalItems -ne $total -or [Math]::Max(1,[int]$m.totalPages) -ne $last -or $total -lt $Old.Count){return}
        $passed=$false
        foreach($r in @($p.data)){
            $id=[string]$r.score.id;$tick=Get-Ppv3Date $r.score.createdAt
            if(!$id -or !$tick -or $tick -gt $prev -or $seen.ContainsKey($id)){return}
            $prev=$tick
            if($original.ContainsKey($id)){
                $overlap=$true
                if($tick -ne (Get-Ppv3Date $original[$id].score.createdAt)){return}
            }elseif($tick -lt $cut){return}
            $seen[$id]=$r
            if($tick -lt $cut){$passed=$true}
        }
        if($page -eq $last -or ($overlap -and $passed)){break}
        if(@($p.data).Count -ne $PageSize){return}
    }
    if(!$overlap){return}
    $added=0
    foreach($id in $seen.Keys){if(!$original.ContainsKey($id)){$added++};$original[$id]=$seen[$id]}
    if($original.Count -ne $total){return}
    return [pscustomobject]@{Rows=@($original.Values);Added=$added;Pages=$page}
}
function Test-RankedSnapshot($Saved,[string]$Path) {
    if(!$Saved -or !$Saved.Rows.Count){return $false}
    $p=Invoke-ScoreSaber "$Path&page=1"
    if($null -eq $p.metadata.totalItems -or [int]$p.metadata.totalItems -ne $Saved.Rows.Count){return $false}
    $n=[Math]::Min([int]$p.metadata.itemsPerPage,$Saved.Rows.Count)
    if(!$n -or @($p.data).Count -ne $n){return $false}
    for($i=0;$i -lt $n;$i++){
        $a=$Saved.Rows[$i];$b=$p.data[$i]
        if([string]$a.id -ne [string]$b.id -or [decimal]$a.realm.stars -ne [decimal]$b.realm.stars -or $a.realm.leaderboardStatus -ne $b.realm.leaderboardStatus){return $false}
    }
    return $true
}
function Get-Ppv3Result($Ranked,$Scores,[string]$Id) {
    if(!$Ranked -or !$Scores){throw 'このIDの保存データがありません。先に「取得」を押してください。'}
    if([string]$Scores.PlayerId -ne $Id -or $Ranked.RealmId -ne $Scores.RealmId){throw '保存データが一致しません。「全件再取得」を押してください。'}
    $rid=[int]$Ranked.RealmId
    $maps=Get-RankedMapIndex $Ranked.Rows $rid
    if(!$maps.Count){throw 'PPv3のランク譜面がありません。'}
    return [pscustomobject]@{Name=$Scores.Name;Id=$Id;RealmId=$rid;RawScores=$Scores.Rows;Maps=$maps;Clears=(Find-PersonalClears $Scores.Rows $maps $rid);Failures=(Find-PersonalFails $Scores.Rows $maps $rid);ClearsNoZero=(Find-PersonalClears $Scores.Rows $maps $rid -ZeroPpIsFail);FailuresWithZero=(Find-PersonalFails $Scores.Rows $maps $rid -ZeroPpIsFail);At=[datetimeoffset]::Parse([string]$Scores.At).LocalDateTime;MapsAt=[datetimeoffset]::Parse([string]$Ranked.At).LocalDateTime}
}
function Read-SavedPpv3Result([string]$Id,[string]$Dir) {
    $id=ConvertTo-PlayerId $Id
    return Get-Ppv3Result (Read-Ppv3Data $Dir 'ranked.json') (Read-Ppv3Data $Dir "scores-$id.json") $id
}
function Update-Ppv3Data([string]$Id,[hashtable]$Progress,[string]$Dir,[bool]$Full,[int]$PageSize=100) {
    $id=ConvertTo-PlayerId $Id
    $Progress.Text='ScoreSaberのPPv3を確認中…'
    if($Progress.Cancel){throw 'キャンセルしました。'}
    $realm=@(Resolve-Ppv3Realm (Invoke-ScoreSaber '/realms'))
    if($realm.Count -ne 1){throw 'ScoreSaberでPPv3を特定できません。他のランキングには切り替えません。'}
    $rid=[int]$realm[0].id
    $Player=Invoke-ScoreSaber "/players/$Id/basic?realmId=$rid"
    $name=[string]$Player.name
    if(!$name -and $Player.player){$name=[string]$Player.player.name}
    if(!$name){$name=$Id}
    $mapPath="/leaderboards?realmId=$rid&status=RANKED&limit=$PageSize"
    $scorePath="/players/$Id/scores?realmId=$rid&limit=$PageSize&sort=recent"
    $ranked=$null;$oldScores=$null;$delta=$null
    if(!$Full -and $Dir){
        try{$ranked=Read-Ppv3Data $Dir 'ranked.json';$oldScores=Read-Ppv3Data $Dir "scores-$id.json"}catch{$ranked=$null;$oldScores=$null}
    }
    if($oldScores -and $oldScores.RealmId -eq $rid -and [string]$oldScores.PlayerId -eq $id){$delta=Get-RecentDelta $scorePath $oldScores.Rows $Progress $PageSize}
    if($delta){$plays=$delta.Rows}else{$plays=Get-ScoreSaberPages $scorePath 'スコア' $Progress}
    $now=[datetimeoffset]::UtcNow.ToString('o')
    $refreshMap=$true
    if($ranked -and $ranked.RealmId -eq $rid){
        $Progress.Text='ランク譜面の変更を確認中…'
        $refreshMap=!(Test-RankedSnapshot $ranked $mapPath)
    }
    if(!$refreshMap -and $delta){
        $ids=Get-RankedMapIndex $ranked.Rows $rid
        foreach($e in $plays){
            if([int]$e.leaderboard.realm.realmId -eq $rid -and $e.leaderboard.realm.leaderboardStatus -eq 'RANKED' -and !$ids.ContainsKey([string]$e.leaderboard.id)){$refreshMap=$true;break}
        }
    }
    if($refreshMap){
        $list=Get-ScoreSaberPages $mapPath 'ランク譜面' $Progress
        if(!$list.Count){throw 'PPv3のランク譜面が取得できませんでした。'}
        $ranked=[ordered]@{Schema=1;Realm='PPv3';RealmId=$rid;At=[datetimeoffset]::UtcNow.ToString('o');Rows=$list}
    }
    $scores=[ordered]@{Schema=1;Realm='PPv3';RealmId=$rid;PlayerId=$id;Name=$name;At=$now;Rows=$plays}
    $result=Get-Ppv3Result $ranked $scores $id
    if($Progress.Cancel){throw 'キャンセルしました。'}
    if($Dir){
        $Progress.Text='元データを保存中…'
        [void](Get-CacheFile $Dir "scores-$id.json")
        if($refreshMap){Write-Ppv3Data $Dir 'ranked.json' $ranked}
        Write-Ppv3Data $Dir "scores-$id.json" $scores
    }
    $result | Add-Member -NotePropertyName FetchNote -NotePropertyValue $(if($delta){"差分：スコア +$($delta.Added)件（$($delta.Pages)ページ）"}else{"全件：スコア $($plays.Count)件"})
    $result | Add-Member -NotePropertyName MapNote -NotePropertyValue $(if($refreshMap){'譜面一覧を更新'}else{'譜面一覧を再利用'})
    return $result
}

function Get-PlayerScoreSearchUrl([string]$PlayerId,[string]$Title) {
    if($PlayerId -notmatch '^[0-9]{1,24}$'){return}
    $q=($Title -replace '\s+',' ').Trim()
    if(!$q -or $q.Length -gt 1024){return}
    $escaped=[uri]::EscapeDataString($q).Replace('%20','+')
    return "https://scoresaber.com/u/$PlayerId" + '?search=' + $escaped
}
function Get-BandDetails($Result,[decimal]$Low,[decimal]$High,[bool]$ZeroPpIsFail) {
    if(!$Result -or $High -le $Low){return}
    $selected=@{}
    foreach($m in $Result.Maps.Values){if($m.Stars -ge $Low -and $m.Stars -lt $High){$selected[$m.Key]=$m}}
    if(!$selected.Count){return}
    $best=if($ZeroPpIsFail){$Result.ClearsNoZero}else{$Result.Clears}
    $faults=@{}
    foreach($rec in $Result.RawScores){
        $id=[string]$rec.leaderboard.id
        if(!$selected.ContainsKey($id) -or [int]$rec.leaderboard.realm.realmId -ne $Result.RealmId){continue}
        $s=$rec.score
        if($s.playOutcome -notin @('FAIL','FAILED') -and !($ZeroPpIsFail -and $s.playOutcome -eq 'CLEAR' -and $null -ne $s.pp -and [double]$s.pp -eq 0)){continue}
        $tick=Get-Ppv3Date $s.createdAt
        $old=$faults[$id]
        if(!$old -or $tick -gt $old.Tick -or ($tick -eq $old.Tick -and [long]$s.id -gt [long]$old.ScoreId)){
            $faults[$id]=[pscustomobject]@{ScoreId=[string]$s.id;HasReplay=($s.hasReplay -eq $true);Acc=$s.accuracy;Pp=$s.pp;Tick=$tick}
        }
    }
    foreach($m in ($selected.Values | Sort-Object Stars,Song,Diff,Key)){
        $clear=$best[$m.Key]
        $record=$clear
        if(!$record){$record=$faults[$m.Key]}
        $scoreId=[string]$record.ScoreId
        $url=$null;$play=$null
        if($record){$url=Get-PlayerScoreSearchUrl $Result.Id $m.Song}
        if($scoreId -match '^[0-9]{1,18}$' -and $record.HasReplay){
            $play="https://watch.scoresaber.com/?scoreId=$scoreId"
        }
        $cover=$null
        if([string]$m.Cover -match '^https://cdn\.scoresaber\.com/covers/[0-9A-Fa-f]{40}\.(?:png|jpg|jpeg|webp)$'){$cover=[uri]$m.Cover}
        [pscustomobject]@{Key=$m.Key;Song=if($m.Song){$m.Song}else{"譜面 #$($m.Key)"};Diff=('{0:0.00} ★  ·  {1}' -f $m.Stars,$m.Diff);
            Cover=$cover;Hash=$m.Hash;Stars=$m.Stars;IsClear=[bool]$clear;BsrKey=$m.BsrKey;CanBsr=[bool]$m.BsrKey;Difficulty=$m.Difficulty;Characteristic=$m.Characteristic;Acc=if($null -ne $record.Acc){[double]$record.Acc}else{$null};Pp=if($null -ne $record.Pp){[double]$record.Pp}else{$null};
            DetailUrl=$url;ReplayUrl=$play;CanDetail=($null -ne $url);CanReplay=($null -ne $play);
            State=if($clear){'クリア'}elseif($record){'フェイル'}else{'記録なし'}}
    }
}
