param([switch]$Smoke,[string]$LiveId='', [int]$PageSize=100)
$ErrorActionPreference='Stop'
$base=$PSScriptRoot
$dataDir=Join-Path $base 'data'
. (Join-Path $base 'ScoreSaber.ps1')
if($LiveId){
    $state=[hashtable]::Synchronized(@{Text='';Cancel=$false})
    $r=Update-Ppv3Data (ConvertTo-PlayerId $LiveId) $state '' $true $PageSize
    $rows=@(Get-StarRows $r.Maps $r.Clears 1 $r.Failures)
    [pscustomobject]@{Player=$r.Name;All=$r.Maps.Count;Clears=$r.Clears.Count;Rows=$rows}|ConvertTo-Json -Depth 4
    return
}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
. (Join-Path $base 'Playlist.ps1')
. (Join-Path $base 'BandDetails.ps1')
. (Join-Path $base 'StarComparison.ps1')
. (Join-Path $base 'ComparisonWindow.ps1')
[xml]$layout=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ScoreSaber PPv3 · 星別集計" Width="1130" Height="690" MinWidth="930" MinHeight="450"
        WindowStartupLocation="CenterScreen" Background="#F3F6FA" FontSize="14" FontFamily="Yu Gothic UI, Segoe UI"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
 <Window.Resources>
  <Style TargetType="DataGridColumnHeader"><Setter Property="Padding" Value="10,9"/><Setter Property="Background" Value="#E7EEF6"/><Setter Property="Foreground" Value="#183351"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  <Style TargetType="DataGridCell"><Setter Property="Padding" Value="9,4"/><Setter Property="BorderThickness" Value="0"/></Style>
 </Window.Resources>
 <Grid Margin="26,22,26,18">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <StackPanel>
   <TextBlock Text="SCORESABER / PPv3" Foreground="#2C5F8E" FontWeight="SemiBold" FontSize="12"/>
   <TextBlock Text="星別集計" FontSize="29" FontWeight="Bold" Foreground="#16263A"/>
  </StackPanel>
  <Grid Grid.Row="1" Margin="0,16,0,0">
   <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
   <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
   <StackPanel><Label Target="{Binding ElementName=Player}" Padding="0,0,0,4" Content="ScoreSaber ID またはプロフィールURL"/><TextBox x:Name="Player" Height="33" Padding="7,4" MaxLength="256"/></StackPanel>
   <StackPanel Grid.Column="1" Margin="12,0,0,0"><Label Target="{Binding ElementName=Band}" Padding="0,0,0,4" Content="星の刻み"/><ComboBox x:Name="Band" Width="98" Height="33" SelectedIndex="0"><ComboBoxItem Content="1.0 ★" Tag="1"/><ComboBoxItem Content="0.5 ★" Tag="0.5"/><ComboBoxItem Content="0.1 ★" Tag="0.1"/></ComboBox></StackPanel>
   <StackPanel Grid.Row="1" Grid.ColumnSpan="2" Orientation="Horizontal" Margin="0,10,0,0">
    <Button x:Name="Go" Content="集計" Width="96" Height="33" IsDefault="True" ToolTip="保存済みの元データを集計（通信なし）"/>
    <Button x:Name="Fetch" Content="取得" Width="96" Height="33" Margin="8,0,0,0" ToolTip="初回は全件、次回から可能なら差分のみ"/>
    <Button x:Name="Full" Content="全件再取得" Width="115" Height="33" Margin="8,0,0,0" ToolTip="譜面一覧とこのIDのスコアをすべて取り直す"/>
    <Button x:Name="OpenComparison" Content="2.9 / v3 比較" Width="140" Height="33" Margin="8,0,0,0" ToolTip="従来のPPv2.9とPPv3の星上昇幅ランキングを表示"/>
    <ToggleButton x:Name="ZeroFail" Content="0 PPをフェイル扱い" Width="158" Height="33" Margin="16,0,0,0" IsChecked="False" ToolTip="オンにすると、0 PPのCLEARを失敗記録に振り替えます。"/>
   </StackPanel>
  </Grid>
  <TextBlock x:Name="Status" Grid.Row="2" Text="初回は「取得」、保存済みのデータを見るときは「集計」。" Foreground="#36536C" Margin="0,12,0,10" TextWrapping="Wrap"/>
  <DataGrid x:Name="Table" Grid.Row="3" IsReadOnly="True" AutoGenerateColumns="False" RowHeaderWidth="0" ColumnHeaderHeight="38" RowHeight="31"
            CanUserAddRows="False" CanUserDeleteRows="False" HeadersVisibility="Column" GridLinesVisibility="Horizontal" HorizontalGridLinesBrush="#EDF1F5"
            AlternatingRowBackground="#F3F7FB" Background="White" BorderBrush="#D7E0EA" SelectionMode="Single">
    <DataGrid.Columns>
      <DataGridTextColumn Header="星" SortMemberPath="Low" Binding="{Binding Band}" Width="1.35*"/>
      <DataGridTextColumn Header="全譜面数" Binding="{Binding Total, StringFormat={}{0:N0}}" Width="*"/>
      <DataGridTextColumn Header="クリア譜面数" Binding="{Binding Cleared, StringFormat={}{0:N0}}" Width="*"/>
      <DataGridTextColumn Binding="{Binding Failed, StringFormat={}{0:N0}}" Width="*">
        <DataGridTextColumn.Header><TextBlock Text="フェイル数" ToolTip="ScoreSaber上で失敗として記録された回数。同じ譜面での複数回の失敗も含みます。"/></DataGridTextColumn.Header>
      </DataGridTextColumn>
      <DataGridTextColumn Header="クリア率" Binding="{Binding Rate, StringFormat={}{0:P2}}" Width="*"/>
      <DataGridTextColumn Header="平均精度" Binding="{Binding Acc, StringFormat={}{0:P2}, TargetNullValue=—}" Width="*"/>
      <DataGridTextColumn Header="平均PP" Binding="{Binding PpDisplay}" SortMemberPath="Pp" Width="*">
        <DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource {x:Type DataGridCell}}"><Setter Property="ToolTip" Value="{Binding PpDetail}"/></Style></DataGridTextColumn.CellStyle>
      </DataGridTextColumn>
      <DataGridTextColumn Header="PP中央値" Binding="{Binding PpMedianDisplay}" SortMemberPath="PpMedian" Width="*"/>
      <DataGridTextColumn Header="最低PP" Binding="{Binding PpMinDisplay}" SortMemberPath="PpMin" Width="*"/>
      <DataGridTextColumn Header="最高PP" Binding="{Binding PpMaxDisplay}" SortMemberPath="PpMax" Width="*"/>
    </DataGrid.Columns>
  </DataGrid>
  <TextBlock Grid.Row="4" Margin="0,10,0,0" TextWrapping="Wrap" Foreground="#4D6479" FontSize="12"
             Text="曲・難易度・モードを区別して1譜面。精度・PPはクリア譜面の自己ベストのみ（ScoreSaberでCLEARの記録のみ）。フェイル数は失敗記録の回数。すべて0 PPなら「付与なし」。星帯をダブルクリックすると譜面一覧が開きます。"/>
 </Grid>
</Window>
'@
$reader=[System.Xml.XmlNodeReader]::new($layout)
$window=[Windows.Markup.XamlReader]::Load($reader)

$inputBox=$window.FindName('Player');$combo=$window.FindName('Band');$go=$window.FindName('Go')
$fetch=$window.FindName('Fetch');$full=$window.FindName('Full');$zeroFail=$window.FindName('ZeroFail');$grid=$window.FindName('Table');$status=$window.FindName('Status')
$progress=[hashtable]::Synchronized(@{Text='';Cancel=$false})
$script:job=$null;$script:result=$null;$script:bandDetailWindow=$null;$script:bandDetailLow=$null;$script:detailBandRows=@()
$normal=[Windows.Media.BrushConverter]::new().ConvertFromString('#36536C')
$red=[Windows.Media.BrushConverter]::new().ConvertFromString('#A63633')
function Show-Rows {
    if(!$script:result){return}
    $w=[decimal]::Parse([string]$combo.SelectedItem.Tag,[Globalization.CultureInfo]::InvariantCulture)
    $r=$script:result
    if($zeroFail.IsChecked){$clears=$r.ClearsNoZero;$failures=$r.FailuresWithZero}else{$clears=$r.Clears;$failures=$r.Failures}
    $rows=@(Get-StarRows $r.Maps $clears $w $failures)
    $grid.ItemsSource=$rows
    $script:detailBandRows=@($rows | Sort-Object Low)
    Update-BandDetailWindow
    $status.Text=('{0} · {1:N0} / {2:N0} 譜面クリア · {3:P2}{4}保存日時：譜面 {5:yyyy/MM/dd HH:mm} ／ スコア {6:yyyy/MM/dd HH:mm}' -f $r.Name,$clears.Count,$r.Maps.Count,([double]$clears.Count/$r.Maps.Count),[Environment]::NewLine,$r.MapsAt,$r.At)
}
function Finish-Job {
    try{$script:job.Ps.Dispose()}finally{$script:job=$null}
    $go.IsEnabled=$true;$full.IsEnabled=$true;$fetch.IsEnabled=$true;$fetch.Content='取得';$inputBox.IsEnabled=$true
}
$timer=[Windows.Threading.DispatcherTimer]::new()
$timer.Interval=[TimeSpan]::FromMilliseconds(140)
$timer.Add_Tick({
    if(!$script:job){return}
    if(!$script:job.Handle.IsCompleted){
        if(!$progress.Cancel){$status.Text=$progress.Text};return
    }
    try{
        $out=$script:job.Ps.EndInvoke($script:job.Handle)
        if($out.Count -ne 1){throw '結果の形式が不正です。'}
        if($script:job.Mode -eq 'aggregate'){
            $script:result=$out[0]
            Show-Rows
        }else{
            $status.Text=('{0}：保存しました。{1}、{2}。「集計」で表示できます。' -f $out[0].Name,$out[0].FetchNote,$out[0].MapNote)
        }
    }catch{
        if($progress.Cancel){$status.Text='キャンセルしました。'}else{
            $status.Foreground=$red
            $status.Text=if($_.Exception.InnerException){$_.Exception.InnerException.Message}else{$_.Exception.Message}
        }
    }finally{Finish-Job}
})
function Start-UiJob([string]$Mode) {
    if($script:job){return}
    try{$id=ConvertTo-PlayerId $inputBox.Text}catch{$status.Foreground=$red;$status.Text=$_.Exception.Message;return}
    try {
        Save-LastPlayerId $dataDir $id
        $inputBox.ToolTip=$null
    }catch{
        $inputBox.ToolTip='前回のIDを保存できませんでした。'
    }
    $progress.Cancel=$false
    $progress.Text=if($Mode -eq 'aggregate'){'保存データを読み込み中…'}else{'接続中…'}
    $status.Foreground=$normal;$status.Text=$progress.Text
    $go.IsEnabled=$false;$full.IsEnabled=$false;$inputBox.IsEnabled=$false
    if($Mode -eq 'aggregate'){$fetch.IsEnabled=$false}else{$fetch.Content='キャンセル'}
    $script:result=$null;$grid.ItemsSource=$null;$script:detailBandRows=@()
    Update-BandDetailWindow
    $ps=[powershell]::Create()
    [void]$ps.AddScript('param($f,$id,$p,$dir,$mode,$limit) $ErrorActionPreference="Stop"; . $f; if($mode -eq "aggregate"){Read-SavedPpv3Result $id $dir}else{Update-Ppv3Data $id $p $dir ($mode -eq "full") $limit}').AddArgument((Join-Path $base 'ScoreSaber.ps1')).AddArgument($id).AddArgument($progress).AddArgument($dataDir).AddArgument($Mode).AddArgument($PageSize)
    try{$script:job=@{Ps=$ps;Handle=$ps.BeginInvoke();Mode=$Mode}}catch{
        $ps.Dispose();$go.IsEnabled=$true;$full.IsEnabled=$true;$fetch.IsEnabled=$true;$fetch.Content='取得';$inputBox.IsEnabled=$true
        $status.Foreground=$red;$status.Text=$_.Exception.Message
    }
}
$grid.Add_PreviewMouseLeftButtonDown({
    param($sender,$e)
    if($e.ClickCount -ne 2){return}
    $v=$e.OriginalSource
    while($v -and !($v -is [Windows.Controls.DataGridRow])){
        if($v -is [Windows.Media.Visual] -or $v -is [Windows.Media.Media3D.Visual3D]){$v=[Windows.Media.VisualTreeHelper]::GetParent($v)}
        elseif($v -is [Windows.FrameworkContentElement]){$v=$v.Parent}
        else{$v=$null}
    }
    if($v -and $v.Item){Open-SelectedBand $v.Item;$e.Handled=$true}
})
$combo.Add_SelectionChanged({Show-Rows})
$zeroFail.Add_Checked({Show-Rows})
$zeroFail.Add_Unchecked({Show-Rows})
$go.Add_Click({Start-UiJob 'aggregate'})
$fetch.Add_Click({
    if($script:job -and $script:job.Mode -ne 'aggregate'){
        $progress.Cancel=$true;$status.Text='キャンセルしています…';return
    }
    Start-UiJob 'fetch'
})
$full.Add_Click({Start-UiJob 'full'})
$window.FindName('OpenComparison').Add_Click({if($Smoke){[void](Open-ComparisonWindow -SmokeOnly)}else{Open-ComparisonWindow}})
$window.Add_Closed({$timer.Stop();$progress.Cancel=$true})
function Restore-PlayerInput {
    $inputBox.Text=Read-LastPlayerId $dataDir
}
if($Smoke){
    & (Join-Path $base 'test.ps1')
    . (Join-Path $base 'test-playlist.ps1')
    . (Join-Path $base 'test-comparison.ps1')

    $dataDir=Join-Path $base ('.test-'+[guid]::NewGuid().ToString('N'))
    try{
        [void][IO.Directory]::CreateDirectory($dataDir)
        Test-PlaylistIntegration $dataDir
        $marks=@(
            [pscustomobject]@{id='123';map=@{hash=('a'*40);bsid='4ae1';songName='Demo'};difficulty=@{rawDifficulty='_ExpertPlus_SoloStandard';gameMode='SoloStandard'};realm=[pscustomobject]@{realmId=2;leaderboardStatus='RANKED';stars=9.1}},
            [pscustomobject]@{id='456';realm=[pscustomobject]@{realmId=2;leaderboardStatus='RANKED';stars=9.5}}
        )
        $stamp=[datetimeoffset]::UtcNow.ToString('o')
        Write-Ppv3Data $dataDir 'ranked.json' @{Schema=1;Realm='PPv3';RealmId=2;At=$stamp;Rows=$marks}
        $scores=@(
            @{leaderboard=$marks[0];score=@{pp=40;accuracy=.8;personalBest=$true;playOutcome='CLEAR';mods=@()}}
            @{leaderboard=$marks[1];score=@{pp=80;accuracy=.9;personalBest=$true;playOutcome='CLEAR';mods=@('FS')}}
            @{leaderboard=$marks[1];score=@{pp=500;accuracy=1;personalBest=$true;id=2;playOutcome='FAIL';mods=@()}}
            @{leaderboard=$marks[1];score=@{id=3;pp=0;accuracy=.2;personalBest=$false;playOutcome='FAIL';mods=@()}}
            @{leaderboard=$marks[1];score=@{id=4;pp=0;accuracy=.1;personalBest=$false;playOutcome='CLEAR';mods=@('NF')}}
            @{leaderboard=$marks[0];score=@{pp=900;accuracy=1;personalBest=$true;playOutcome='CLEAR';mods=@('FS','NF')}}
        )
        Write-Ppv3Data $dataDir 'scores-42.json' @{Schema=1;Realm='PPv3';RealmId=2;At=$stamp;PlayerId='42';Name='Test';Rows=$scores}
        Restore-PlayerInput
        if($inputBox.Text -ne ''){throw 'Missing last player should leave the input blank.'}
        Save-LastPlayerId $dataDir '00077'
        Restore-PlayerInput
        if($inputBox.Text -cne '00077'){throw 'Last ID restoration lost leading zeroes.'}
        Save-LastPlayerId $dataDir 'invalid'
        if((Read-LastPlayerId $dataDir) -cne '00077'){throw 'Invalid ID changed the remembered ID.'}
        Write-Ppv3Data $dataDir 'last-player.json' @{PlayerId='malformed'}
        Restore-PlayerInput
        if($inputBox.Text -ne ''){throw 'Malformed last player should leave the input blank.'}
        Save-LastPlayerId $dataDir '00077'
        $inputBox.Text='https://scoresaber.com/u/42?search=test'
        if($fetch.Content -ne '取得' -or $full.Content -ne '全件再取得'){throw 'Fetch buttons smoke test failed.'}
        $go.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        $timer.Start()
        $inputBox.Clear()
        Restore-PlayerInput
        if($inputBox.Text -cne '42'){throw 'Using a profile URL should remember and restore its numeric ID.'}
        'Last player restoration: PASS'
        $clock=[Diagnostics.Stopwatch]::StartNew()
        while($script:job -and $clock.Elapsed.TotalSeconds -lt 12){
            $frame=[Windows.Threading.DispatcherFrame]::new()
            [void]$window.Dispatcher.BeginInvoke([Action]{$frame.Continue=$false},[Windows.Threading.DispatcherPriority]::Background)
            [Windows.Threading.Dispatcher]::PushFrame($frame)
            Start-Sleep -Milliseconds 20
        }
                $row=$grid.ItemsSource[0]
        $detailWindow=Open-SelectedBand $row -SmokeOnly
        $list=$detailWindow.FindName('Charts')
        $actual=@($list.ItemsSource | Where-Object Key -eq '123')[0]
        if($actual.BsrKey -cne '4ae1' -or $actual.Hash -cne ('a'*40) -or $actual.Characteristic -cne 'Standard' -or $actual.Difficulty -cne 'ExpertPlus'){throw 'ScoreSaber playlist metadata was not forwarded.'}
        if($list.Columns.Count -ne 8 -or $list.ItemsSource.Count -ne 2 -or $list.ItemsSource[0].State -ne 'クリア' -or $list.ItemsSource[0].Pp -ne 900){throw 'Band detail window failed.'}
        if($detailWindow.FindName('PreviousBand').IsEnabled -or $detailWindow.FindName('NextBand').IsEnabled){throw 'Single-band navigation should be disabled.'}
        if($grid.Columns.Count -ne 10 -or $grid.ItemsSource.Count -ne 1 -or $row.Total -ne 2 -or $row.Failed -ne 2 -or $row.Cleared -ne 2 -or $row.PpMedian -ne 490 -or $row.PpMin -ne 80 -or $row.PpMax -ne 900){throw "Offline WPF aggregation failed: $($status.Text)"}
        if(($grid.Columns[7..9].SortMemberPath -join ',') -ne 'PpMedian,PpMin,PpMax'){throw 'PP columns must sort by numeric values.'}
        $zeroFail.IsChecked=$true
        if($grid.ItemsSource[0].Failed -ne 3 -or $grid.ItemsSource[0].Cleared -ne 2 -or $grid.ItemsSource[0].PpMedian -ne 490){throw 'Zero PP fail toggle failed.'}
        $zeroFail.IsChecked=$false
        if($grid.ItemsSource[0].Failed -ne 2){throw 'Zero PP fail toggle did not restore official classification.'}
        $combo.SelectedIndex=1
        if($grid.ItemsSource.Count -ne 2 -or $grid.ItemsSource[0].Failed -ne 0 -or $grid.ItemsSource[1].Failed -ne 2){throw 'Band switch smoke test failed.'}
        $first=$grid.ItemsSource[0];$second=$grid.ItemsSource[1]
        if($list.ItemsSource.Count -ne 1 -or $list.ItemsSource[0].Pp -ne 900){throw 'Open list was not updated when the width changed.'}
        $view=[Windows.Data.CollectionViewSource]::GetDefaultView($grid.ItemsSource)
        $view.SortDescriptions.Add([ComponentModel.SortDescription]::new('Low',[ComponentModel.ListSortDirection]::Descending))
        $again=Open-SelectedBand $second -SmokeOnly
        if(![object]::ReferenceEquals($detailWindow,$again) -or $list.ItemsSource[0].Pp -ne 80){throw 'Opening another row did not reuse the list.'}
        $prev=$again.FindName('PreviousBand');$next=$again.FindName('NextBand')
        if(!$prev.IsEnabled -or $next.IsEnabled){throw 'Upper boundary is wrong.'}
        $prev.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        if($script:bandDetailLow -ne $first.Low -or $list.ItemsSource[0].Pp -ne 900 -or $prev.IsEnabled -or !$next.IsEnabled){throw 'Previous star navigation is wrong.'}
        $next.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        if($script:bandDetailLow -ne $second.Low -or $list.ItemsSource[0].Pp -ne 80){throw 'Next star navigation is wrong.'}
        $again.FindName('ExportUncleared').IsChecked=$false
        $again.FindName('ExportCleared').IsChecked=$true
        if(!(Read-PlaylistOptions $dataDir).Cleared -or (Read-PlaylistOptions $dataDir).Uncleared){throw 'Export filters were not saved.'}
        $again.Close()
        if($script:bandDetailWindow){throw 'Closing did not release the detail window.'}
        $reopened=Open-SelectedBand $first -SmokeOnly
        if([object]::ReferenceEquals($again,$reopened) -or $reopened.FindName('Charts').ItemsSource[0].Pp -ne 900){throw 'Reopen failed.'}
        if($reopened.FindName('ExportUncleared').IsChecked -or !$reopened.FindName('ExportCleared').IsChecked){throw 'Export filters did not restore on reopen.'}
        $reopened.Close()
        Test-ComparisonIntegration $dataDir
        Test-ComparisonWindow $dataDir
        $window.Close()
        'Offline WPF smoke: PASS'
    }finally{
        foreach($n in 'ranked.json','ranked-v29.json','comparison-test.bplist','scores-42.json','last-player.json','playlist-options.json','test-export.bplist','PPv3-9.0-10.0-uncleared.bplist','PPv3-9.0-10.0-cleared.bplist'){$p=Join-Path $dataDir $n;if([IO.File]::Exists($p)){Remove-Item -LiteralPath $p}}
        if([IO.Directory]::Exists($dataDir)){[IO.Directory]::Delete($dataDir,$false)}
    }
    return
}
Restore-PlayerInput
$timer.Start();[void]$inputBox.Focus();[void]$window.ShowDialog()
