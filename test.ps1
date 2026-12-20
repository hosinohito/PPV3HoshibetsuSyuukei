function Assert($ok,$message){if(!$ok){throw $message}}
Assert ((ConvertTo-PlayerId 'https://scoresaber.com/u/4242424242424242?realm=2') -eq '4242424242424242') 'Profile URL'
try{[void](ConvertTo-PlayerId 'https://example.com/u/1');throw 'bad accepted'}catch{Assert ($_.Exception.Message -ne 'bad accepted') 'Invalid URL'}
function New-TestMap($id,$stars,$realm=2,$kind='RANKED'){
    [pscustomobject]@{id=$id;realm=[pscustomobject]@{realmId=$realm;leaderboardStatus=$kind;stars=$stars};map=$null;difficulty=$null}
}
function New-TestScore($map,$isBest,$acc,$pp,$outcome='CLEAR'){
    [pscustomobject]@{leaderboard=$map;score=[pscustomobject]@{personalBest=$isBest;modifiedScore=500;accuracy=$acc;pp=$pp;playOutcome=$outcome}}
}
$m1=New-TestMap '1' 9.99;$m2=New-TestMap '2' 10.00;$m3=New-TestMap '3' 10.99;$m4=New-TestMap '4' 11
$index=Get-RankedMapIndex @($m1,$m2,$m3,$m4) 2
$records=@((New-TestScore $m1 $false .99 300),(New-TestScore $m1 $true .91 200),(New-TestScore $m2 $true .95 400),(New-TestScore $m3 $true .5 10 'FAIL'),(New-TestScore (New-TestMap '4' 11 1) $true .8 125))
$best=Find-PersonalClears $records $index 2
$rows=@(Get-StarRows $index $best 1)
Assert ($rows.Count -eq 3 -and $rows[1].Total -eq 2 -and $rows[1].Cleared -eq 1) 'Band boundaries'
Assert ($rows[0].Acc -eq .91 -and $rows[0].Pp -eq 200 -and $rows[1].Rate -eq .5) 'Personal best and means'
Assert ($rows[2].Cleared -eq 0 -and $null -eq $rows[2].Acc -and $null -eq $rows[2].Pp) 'No cleared map'
try{[void](Get-RankedMapIndex @((New-TestMap '5' 10 1)) 2);throw 'wrong realm accepted'}catch{Assert ($_.Exception.Message -ne 'wrong realm accepted') 'Realm isolation'}
'Aggregation smoke: PASS'

$realmCheck=@(Resolve-Ppv3Realm (,@([pscustomobject]@{id=1;name='Default';hasPP=$true},[pscustomobject]@{id=2;name='PPv3';hasPP=$true})))
Assert ($realmCheck.Count -eq 1 -and $realmCheck[0].id -eq 2) 'Nested Windows PowerShell realm list'
function New-Recent([int]$Id,[int]$Day){
    [pscustomobject]@{score=[pscustomobject]@{id=$Id;createdAt=('2026-12-{0:D2}T12:00:00Z' -f $Day)}}
}
$o1=New-Recent 1 11;$o2=New-Recent 2 10;$o3=New-Recent 3 9
$n1=New-Recent 4 12;$n2=New-Recent 5 11
$script:fixture=@($n1,$n2,$o1,$o2,$o3)
$script:reported=5
$script:recentCalls=0
function Invoke-ScoreSaber([string]$Path){
    if($Path -notmatch 'page=(\d+)$'){throw 'Unexpected remote call'}
    $page=[int]$Matches[1];$start=3*($page-1);$script:recentCalls++
    $rows=@($script:fixture | Select-Object -Skip $start -First 3)
    [pscustomobject]@{data=$rows;metadata=[pscustomobject]@{page=$page;itemsPerPage=3;totalItems=$script:reported;totalPages=[Math]::Ceiling($script:reported/3)}}
}
$s=@{Cancel=$false;Text=''}
$d=Get-RecentDelta '/mock?sort=recent' @($o1,$o2,$o3) $s 3
Assert ($d.Added -eq 2 -and $d.Rows.Count -eq 5 -and $script:recentCalls -eq 2) 'Diff, overlap and same timestamp'
$script:fixture=@($n1,$n2,$o1,$o2);$script:reported=4
Assert ($null -eq (Get-RecentDelta '/mock?sort=recent' @($o1,$o2,$o3) $s 3)) 'Removal forces full refresh'
$script:fixture=@($o1,$n1,$o2,$o3);$script:reported=4
Assert ($null -eq (Get-RecentDelta '/mock?sort=recent' @($o1,$o2,$o3) $s 3)) 'Non-descending page forces full refresh'
'Incremental fetch smoke: PASS'

$z1=New-TestMap '101' 14.04
$z2=New-TestMap '102' 13.60
$z3=New-TestMap '103' 13.35
$zi=Get-RankedMapIndex @($z1,$z2,$z3) 2
$zc=Find-PersonalClears @((New-TestScore $z1 $true .1867 0),(New-TestScore $z2 $true .7134 0),(New-TestScore $z3 $true .97 300)) $zi 2
$zr=@(Get-StarRows $zi $zc 1)
Assert ($zr[1].Cleared -eq 1 -and $zr[1].Pp -eq 0 -and $zr[1].PpDisplay -eq '付与なし' -and $zr[1].Acc -eq .1867) 'Clear with no PP is shown separately'
Assert ($zr[0].Cleared -eq 2 -and $zr[0].Pp -eq 150 -and $zr[0].PpDetail.Contains('1 / 2')) 'Mixed zero and awarded scores keep the clear denominator'
Assert ($rows[2].PpDisplay -eq '—') 'No clear stays distinct from no PP awarded'
'Zero-PP smoke: PASS'
$t1=New-TestMap '201' 8.11;$t2=New-TestMap '202' 8.21;$t3=New-TestMap '203' 8.31;$t4=New-TestMap '204' 9.41;$t5=New-TestMap '205' 10.51
$ti=Get-RankedMapIndex @($t1,$t2,$t3,$t4,$t5) 2
$nfTop=New-TestScore $t1 $true 1.0 900
$nfTop.score | Add-Member -NotePropertyName mods -NotePropertyValue @('FS','NF')
$nfOnly=New-TestScore $t4 $true .2 0
$nfOnly.score | Add-Member -NotePropertyName mods -NotePropertyValue @('NF')
$plays=@((New-TestScore $t1 $false .85 40),(New-TestScore $t2 $true .9 80),(New-TestScore $t2 $true .2 1 'FAIL'),$nfTop,$nfOnly)
$clear=Find-PersonalClears $plays $ti 2
$dist=@(Get-StarRows $ti $clear 1)
Assert ($dist[0].Total -eq 3 -and $dist[0].Cleared -eq 2 -and $dist[0].PpMedian -eq 490 -and $dist[0].PpMin -eq 80 -and $dist[0].PpMax -eq 900) 'Even PP distribution includes NF CLEAR and excludes FAIL'
Assert ([Math]::Abs($dist[0].Acc-.95) -lt 1e-10 -and $dist[1].Cleared -eq 1 -and $dist[1].PpMedian -eq 0 -and $dist[1].PpMinDisplay -eq '付与なし') 'NF CLEAR with 0 PP counts toward clears and accuracy'
$plays+=New-TestScore $t3 $true .95 140
$dist=@(Get-StarRows $ti (Find-PersonalClears $plays $ti 2) 1)
Assert ($dist[0].PpMedian -eq 140 -and $dist[0].PpMin -eq 80 -and $dist[0].PpMax -eq 900) 'Odd PP distribution'
Assert ($zr[1].PpMedianDisplay -eq '付与なし' -and $zr[1].PpMinDisplay -eq '付与なし' -and $zr[0].PpMin -eq 0) 'Zero PP remains distinguishable from no clears'
'PP distribution and ScoreSaber CLEAR smoke: PASS'
$fail1=New-TestScore $t1 $false .4 30 'FAIL'
$fail1.score | Add-Member -NotePropertyName id -NotePropertyValue 1771
$fail2=New-TestScore $t1 $false .2 10 'FAILED'
$fail2.score | Add-Member -NotePropertyName id -NotePropertyValue 1772
$quit=New-TestScore $t2 $false .1 0 'QUIT'
$otherRealm=New-TestScore (New-TestMap '201' 8.11 1) $false .3 10 'FAIL'
$outside=New-TestScore (New-TestMap '211' 8.22) $false .3 10 'FAIL'
$failCounts=Find-PersonalFails @($fail1,$fail1,$fail2,$quit,$otherRealm,$outside,$nfTop) $ti 2
$dist=@(Get-StarRows $ti (Find-PersonalClears $plays $ti 2) 1 $failCounts)
Assert ($dist[0].Failed -eq 2 -and $dist[1].Failed -eq 0 -and $dist[0].Cleared -eq 3 -and $dist[0].PpMedian -eq 140) 'Fails counted per unique attempt, separate from clears and PP'
'Fail count smoke: PASS'
$zeroAsFail=Find-PersonalFails @((New-TestScore $z1 $true .1867 0),(New-TestScore $z2 $true .7134 0),(New-TestScore $z3 $true .97 300)) $zi 2 -ZeroPpIsFail
$positive=Find-PersonalClears @((New-TestScore $z1 $true .1867 0),(New-TestScore $z2 $true .7134 0),(New-TestScore $z3 $true .97 300)) $zi 2 -ZeroPpIsFail
$zz=@(Get-StarRows $zi $positive 1 $zeroAsFail)
Assert ($zz[1].Total -eq 1 -and $zz[1].Cleared -eq 0 -and $zz[1].Failed -eq 1 -and $null -eq $zz[1].Pp) 'Only-zero chart is no longer cleared'
Assert ($zz[0].Failed -eq 1 -and $zz[0].Cleared -eq 1 -and $zz[0].Pp -eq 300 -and $zz[0].Acc -eq .97) 'Zero PP excluded from precision and PP statistics'
'Optional zero-as-fail smoke: PASS'
$testMap=New-TestMap '9001' 8.55
$testMap.map=[pscustomobject]@{id=6001;songName='Replay song';coverUrl='https://cdn.scoresaber.com/covers/0123456789abcdef0123456789abcdef01234567.png'}
$otherMap=New-TestMap '9002' 9
$detailScores=@((New-TestScore $testMap $true .95 180),(New-TestScore $otherMap $true .8 10))
$detailScores[0].score | Add-Member -NotePropertyName id -NotePropertyValue 125
$detailScores[0].score | Add-Member -NotePropertyName rank -NotePropertyValue 25
$detailScores[0].score | Add-Member -NotePropertyName hasReplay -NotePropertyValue $true
$rmap=@{RealmId=2;Rows=@($testMap,$otherMap);At=[datetimeoffset]::UtcNow.ToString('o')}
$rscore=@{PlayerId='42';RealmId=2;Rows=$detailScores;At=$rmap.At}
$det=@(Get-BandDetails (Get-Ppv3Result $rmap $rscore '42') 8 9 $false)
Assert ($det.Count -eq 1 -and $det[0].Song -eq 'Replay song' -and $det[0].Acc -eq .95 -and $det[0].Pp -eq 180 -and $det[0].CanReplay) 'Band list uses correct chart, accuracy, PP and replay flag'
Assert ($det[0].ReplayUrl -eq 'https://watch.scoresaber.com/?scoreId=125' -and $det[0].DetailUrl -eq 'https://scoresaber.com/u/42?search=Replay+song' -and $det[0].Cover.Host -eq 'cdn.scoresaber.com') 'Official detail, replay and cover targets'
'Band detail smoke: PASS'
Assert ((Get-PlayerScoreSearchUrl '4242424242424242' ' AIM  HIGHER ') -ceq 'https://scoresaber.com/u/4242424242424242?search=AIM+HIGHER') 'Profile query matches requested format'
Assert ((Get-PlayerScoreSearchUrl '42' '星 + Sky & Sea #?') -ceq 'https://scoresaber.com/u/42?search=%E6%98%9F+%2B+Sky+%26+Sea+%23%3F') 'Profile query encodes Japanese and reserved characters'
Assert ($null -eq (Get-PlayerScoreSearchUrl '42/?x' 'Song') -and $null -eq (Get-PlayerScoreSearchUrl '42' '   ')) 'No link for invalid ID or missing title'
'Profile detail search smoke: PASS'