function Resolve-Ppv29Realm($Realms) {
    # The pre-PPv3 ranking is called Default by ScoreSaber's v2 API.
    foreach($record in @($Realms)){
        foreach($r in @($record)){
            if($r.name -cin @('Default','PPv2.9') -and $r.hasPP -eq $true){$r}
        }
    }
}
function Read-Ppv29Data([string]$Dir) {
    $p=Get-CacheFile $Dir 'ranked-v29.json'
    if(![IO.File]::Exists($p)){return}
    $v=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($p)) -ErrorAction Stop
    if($v.Schema -ne 1 -or $v.Realm -cne 'PPv2.9' -or $v.SourceRealm -cnotin @('Default','PPv2.9') -or [int]$v.RealmId -le 0 -or !(Get-Ppv3Date $v.At) -or !$v.Rows.Count){
        throw 'PPv2.9の保存データの形式が不正です。「2.9取得」で取り直してください。'
    }
    return $v
}
function Get-ComparisonMapIndex([object[]]$Rows,[int]$RealmId,[string]$Label,[string]$SourceRealm) {
    if($RealmId -le 0 -or !$Rows.Count){throw "$Label のランク譜面がありません。"}
    $maps=Get-RankedMapIndex $Rows $RealmId $Label
    $byChart=@{}
    foreach($row in $Rows){
        if($row.realm.realmName -and [string]$row.realm.realmName -cne $SourceRealm){throw "$Label 以外のRealmが混在しています。"}
        $m=$maps[[string]$row.id]
        $m.Stars=[decimal]::Parse([Convert]::ToString($row.realm.stars,[Globalization.CultureInfo]::InvariantCulture),[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture)
        if($m.Hash -notmatch '\A[0-9A-Fa-f]{40}\z' -or $m.Characteristic -notmatch '\A[A-Za-z][A-Za-z0-9]{0,30}\z' -or $m.Difficulty -cnotin @('Easy','Normal','Hard','Expert','ExpertPlus')){
            throw "$Label の譜面識別情報が不正です。取り直してください。"
        }
        # An ID alone is not a cross-realm identity. Check redundant difficulty fields if supplied.
        $raw=[string]$row.difficulty.rawDifficulty
        if($raw){
            if($raw -notmatch '\A_?(ExpertPlus|Expert|Hard|Normal|Easy)_([A-Za-z][A-Za-z0-9]*)\z'){
                throw "$Label の難易度情報が不正です。"
            }
            if($m.Difficulty -ine $Matches[1] -or $m.Characteristic -ine ($Matches[2] -creplace '^Solo','')){
                throw "$Label の難易度とモードの情報が一致しません。"
            }
        }
        $numeric=[string]$row.difficulty.difficulty
        if($numeric){
            $d=switch($numeric){'1'{'Easy'}'3'{'Normal'}'5'{'Hard'}'7'{'Expert'}'9'{'ExpertPlus'}default{''}}
            if($d -cne $m.Difficulty){throw "$Label の難易度番号と名前が一致しません。"}
        }
        $key=$m.Hash.ToUpperInvariant()+'|'+$m.Characteristic.ToLowerInvariant()+'|'+$m.Difficulty.ToLowerInvariant()
        if($byChart.ContainsKey($key)){throw "$Label の同一譜面が重複しています。取り直してください。"}
        $byChart[$key]=$m
    }
    return $byChart
}
function Update-Ppv29Data([hashtable]$Progress,[string]$Dir,[int]$PageSize=100) {
    $Progress.Text='ScoreSaberのPPv2.9を確認中…'
    if($Progress.Cancel){throw 'キャンセルしました。'}
    $realm=@(Resolve-Ppv29Realm (Invoke-ScoreSaber '/realms'))
    if($realm.Count -ne 1 -or [int]$realm[0].id -le 0){throw 'ScoreSaberでPPv2.9 (Default) を特定できません。他のRealmには切り替えません。'}
    $rid=[int]$realm[0].id
    $source=[string]$realm[0].name
    $list=Get-ScoreSaberPages "/leaderboards?realmId=$rid&status=RANKED&limit=$PageSize" 'PPv2.9 ランク譜面' $Progress
    [void](Get-ComparisonMapIndex $list $rid 'PPv2.9' $source)
    if($Progress.Cancel){throw 'キャンセルしました。'}
    $stamp=[datetimeoffset]::UtcNow.ToString('o')
    $saved=[ordered]@{Schema=1;Realm='PPv2.9';SourceRealm=$source;RealmId=$rid;At=$stamp;Rows=$list}
    if($Dir){
        $Progress.Text='PPv2.9の譜面一覧を保存中…'
        Write-Ppv3Data $Dir 'ranked-v29.json' $saved
    }
    return [pscustomobject]@{Count=$list.Count;At=[datetimeoffset]::Parse($stamp).LocalDateTime;RealmId=$rid}
}
function Compare-StarRatings($Old,$New) {
    if(!$Old){throw 'PPv2.9の保存データがありません。先に「2.9取得」を押してください。'}
    if(!$New){throw 'PPv3の保存データがありません。メイン画面の「取得」を押してください。'}
    if($Old.Realm -cne 'PPv2.9' -or $Old.SourceRealm -cnotin @('Default','PPv2.9') -or $New.Realm -cne 'PPv3' -or [int]$Old.RealmId -eq [int]$New.RealmId){
        throw 'PPv2.9とPPv3の保存データを区別できません。取り直してください。'
    }
    $a=Get-ComparisonMapIndex $Old.Rows $Old.RealmId 'PPv2.9' $Old.SourceRealm
    $b=Get-ComparisonMapIndex $New.Rows $New.RealmId 'PPv3' 'PPv3'
    $matched=0
    $rising=[Collections.Generic.List[object]]::new()
    foreach($key in $b.Keys){
        if(!$a.ContainsKey($key)){continue}
        $matched++
        $u=$a[$key];$v=$b[$key]
        $increase=$v.Stars-$u.Stars
        if($increase -le 0){continue}
        $rising.Add([pscustomobject]@{
            Rank=0;Key=$key;Song=if($v.Song){$v.Song}else{"譜面 #$($v.Key)"}
            Diff="$($v.Difficulty) / $($v.Characteristic)"
            Stars29=$u.Stars;Stars3=$v.Stars;Increase=$increase
            Hash=$v.Hash;BsrKey=if($v.BsrKey){$v.BsrKey}else{$u.BsrKey}
            Difficulty=$v.Difficulty;Characteristic=$v.Characteristic
        })
    }
    $top=@($rising | Sort-Object @{Expression='Increase';Descending=$true},@{Expression='Key';Descending=$false} | Select-Object -First 100)
    $rank=0
    foreach($r in $top){$r.Rank=++$rank}
    return [pscustomobject]@{
        Rows=$top;Matched=$matched;Increased=$rising.Count;OldCount=$a.Count;NewCount=$b.Count
        OldAt=[datetimeoffset]::Parse([string]$Old.At).LocalDateTime
        NewAt=[datetimeoffset]::Parse([string]$New.At).LocalDateTime
    }
}
function Read-StarComparison([string]$Dir) {
    Compare-StarRatings (Read-Ppv29Data $Dir) (Read-Ppv3Data $Dir 'ranked.json')
}
function New-ComparisonPlaylist($Items) {
    $rows=@($Items | Sort-Object Rank | Select-Object -First 100)
    New-OrderedChartPlaylist $rows 'PPv2.9 → PPv3 星上昇 Top 100' '両Realmでランク済みの譜面を、PPv3の星の上昇幅が大きい順に並べたリストです。' 'TOP 100'
}
