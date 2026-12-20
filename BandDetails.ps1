
function New-BandDetailWindow($Owner) {
    [xml]$x=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PPv3 譜面リスト" Width="1050" Height="650" MinWidth="835" MinHeight="400"
        FontSize="14" FontFamily="Yu Gothic UI, Segoe UI" WindowStartupLocation="CenterOwner" Background="#F3F6FA">
 <Grid Margin="18">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <DockPanel Margin="0,0,0,10">
   <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" Margin="10,0,0,0" VerticalAlignment="Top">
    <Button x:Name="PreviousBand" Content="‹ 前へ" MinWidth="84" Padding="9,4" Margin="0,0,6,0" ToolTip="ひとつ低い星帯"/>
    <Button x:Name="NextBand" Content="次へ ›" MinWidth="84" Padding="9,4" ToolTip="ひとつ高い星帯"/>
   </StackPanel>
   <TextBlock x:Name="Caption" FontSize="21" FontWeight="SemiBold" Foreground="#183351" TextWrapping="Wrap" VerticalAlignment="Center"/>
  </DockPanel>
  <DataGrid x:Name="Charts" Grid.Row="1" AutoGenerateColumns="False" IsReadOnly="True" RowHeaderWidth="0" HeadersVisibility="Column"
            CanUserAddRows="False" CanUserDeleteRows="False" RowHeight="65" ColumnHeaderHeight="36" EnableRowVirtualization="True"
            VirtualizingPanel.VirtualizationMode="Recycling" AlternatingRowBackground="#F3F7FB" Background="White" GridLinesVisibility="Horizontal" BorderBrush="#D7E0EA">
   <DataGrid.Columns>
    <DataGridTemplateColumn Header="サムネ" Width="76" CanUserSort="False">
     <DataGridTemplateColumn.CellTemplate><DataTemplate>
      <Border Width="54" Height="54" Margin="8,3" Background="#E7EEF6"><Image Source="{Binding Cover}" Stretch="UniformToFill" /></Border>
     </DataTemplate></DataGridTemplateColumn.CellTemplate>
    </DataGridTemplateColumn>
    <DataGridTemplateColumn Header="譜面" SortMemberPath="Song" Width="*">
     <DataGridTemplateColumn.CellTemplate><DataTemplate>
      <StackPanel Margin="8,4" VerticalAlignment="Center"><TextBlock Text="{Binding Song}" FontWeight="SemiBold" TextTrimming="CharacterEllipsis" ToolTip="{Binding Song}"/>
       <TextBlock Text="{Binding Diff}" Foreground="#5A6F80" FontSize="12"/></StackPanel>
     </DataTemplate></DataGridTemplateColumn.CellTemplate>
    </DataGridTemplateColumn>
    <DataGridTextColumn Header="精度" Binding="{Binding Acc, StringFormat={}{0:P2}, TargetNullValue=—}" Width="80"/>
    <DataGridTextColumn Header="PP" Binding="{Binding Pp, StringFormat={}{0:N2}, TargetNullValue=—}" Width="78"/>
    <DataGridTextColumn Header="記録" Binding="{Binding State}" Width="86"/>
    <DataGridTemplateColumn Header="スコア詳細" Width="115" CanUserSort="False">
     <DataGridTemplateColumn.CellTemplate><DataTemplate>
      <Button Tag="{Binding DetailUrl}" IsEnabled="{Binding CanDetail}" Content="詳細を開く" Margin="6" Padding="6,3" VerticalAlignment="Center"
              ToolTip="プレイヤーのScoreSaberページをこの曲名で検索"/>
     </DataTemplate></DataGridTemplateColumn.CellTemplate>
    </DataGridTemplateColumn>
    <DataGridTemplateColumn Header="リプレイ" Width="115" CanUserSort="False">
     <DataGridTemplateColumn.CellTemplate><DataTemplate>
      <Button Tag="{Binding ReplayUrl}" IsEnabled="{Binding CanReplay}" Content="▶ 再生" Margin="6" Padding="6,3" VerticalAlignment="Center"
              ToolTip="ScoreSaber公式のWebリプレイを開く"/>
     </DataTemplate></DataGridTemplateColumn.CellTemplate>
    </DataGridTemplateColumn>
    <DataGridTemplateColumn Header="!bsr" Width="94" CanUserSort="False">
     <DataGridTemplateColumn.CellTemplate><DataTemplate>
      <Button Tag="{Binding BsrKey}" IsEnabled="{Binding CanBsr}" Content="コピー" Margin="6" Padding="6,3" VerticalAlignment="Center"
              ToolTip="BeatSaverキーを使った !bsr コマンドをコピー"/>
     </DataTemplate></DataGridTemplateColumn.CellTemplate>
    </DataGridTemplateColumn>
   </DataGrid.Columns>
  </DataGrid>
  <StackPanel Grid.Row="2" Margin="0,10,0,0">
   <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
    <CheckBox x:Name="ExportUncleared" Content="未クリア（星順）" Margin="0,0,15,0" VerticalAlignment="Center"/>
    <CheckBox x:Name="ExportCleared" Content="クリア済み（精度の低い順）" Margin="0,0,15,0" VerticalAlignment="Center"/>
    <Button x:Name="ExportPlaylist" Content="この星帯をエクスポート" Padding="9,4"/>
   </StackPanel>
   <TextBlock x:Name="Info" Margin="0,6,0,0" Foreground="#4D6479" FontSize="12" TextWrapping="Wrap"
              Text="クリア済みは自己ベスト、未クリアは最新のフェイルを表示します。"/>
  </StackPanel>
 </Grid>
</Window>
'@
    $d=[Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($x))
    if($Owner){$d.Owner=$Owner}
    $d.FindName('PreviousBand').Add_Click({Move-BandDetail -1})
    $d.FindName('NextBand').Add_Click({Move-BandDetail 1})
    $d.Add_Closed({$script:bandDetailWindow=$null;$script:bandDetailLow=$null})
    $dg=$d.FindName('Charts')
    $u=$d.FindName('ExportUncleared');$c=$d.FindName('ExportCleared')
    $options=Read-PlaylistOptions $dataDir
    $u.IsChecked=$options.Uncleared;$c.IsChecked=$options.Cleared
    foreach($toggle in $u,$c){
        $toggle.Add_Checked({Save-PlaylistOptionsUi ([Windows.Window]::GetWindow($this))})
        $toggle.Add_Unchecked({Save-PlaylistOptionsUi ([Windows.Window]::GetWindow($this))})
    }
    $d.FindName('ExportPlaylist').Add_Click({Export-BandPlaylist ([Windows.Window]::GetWindow($this))})
    $dg.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent,[Windows.RoutedEventHandler]{
        param($sender,$e)
        $url=[string]$e.OriginalSource.Tag
        $cmd=Get-BsrCommand $url
        if($cmd){
            $target=[Windows.Window]::GetWindow($sender).FindName('Info')
            try{[Windows.Clipboard]::SetText($cmd);$target.Text="$cmd をコピーしました。"}
            catch{$target.Text='クリップボードを使用できませんでした。もう一度押してください。'}
            $e.Handled=$true
            return
        }
        if($url -notmatch '^(?:https://scoresaber\.com/u/[0-9]{1,24}\?search=(?:[A-Za-z0-9_.~+\-]|%[0-9A-Fa-f]{2})+|https://watch\.scoresaber\.com/\?scoreId=[0-9]+)$'){return}
        try{
            $open=[Diagnostics.ProcessStartInfo]::new()
            $open.FileName=$url;$open.UseShellExecute=$true
            [void][Diagnostics.Process]::Start($open)
        }catch{
            [void][Windows.MessageBox]::Show('ブラウザーで開けませんでした。','PPv3 譜面リスト')
        }
        $e.Handled=$true
    })
    return $d
}
function Get-PlaylistOptionsUi($Window) {
    return @{Uncleared=($Window.FindName('ExportUncleared').IsChecked -eq $true);Cleared=($Window.FindName('ExportCleared').IsChecked -eq $true)}
}
function Update-PlaylistExportButton($Window) {
    $opts=Get-PlaylistOptionsUi $Window
    $items=$Window.FindName('Charts').ItemsSource
    $count=0
    foreach($item in $items){if(($item.IsClear -and $opts.Cleared) -or (!$item.IsClear -and $opts.Uncleared)){$count++}}
    $Window.FindName('ExportPlaylist').IsEnabled=($count -gt 0)
}
function Save-PlaylistOptionsUi($Window) {
    if(!$Window){return}
    $opts=Get-PlaylistOptionsUi $Window
    try{Write-Ppv3Data $dataDir 'playlist-options.json' $opts}
    catch{$Window.FindName('Info').Text='チェック状態を保存できませんでした。'}
    Update-PlaylistExportButton $Window
}
function Export-BandPlaylist($Window) {
    if(!$Window -or !$Window.Tag){return}
    $info=$Window.FindName('Info')
    $messages=[Collections.Generic.List[string]]::new()
    try{
        $exports=@(Get-StarPlaylistExports $Window.FindName('Charts').ItemsSource (Get-PlaylistOptionsUi $Window) ([string]$Window.Tag))
        $pending=[Collections.Generic.List[object]]::new()
        foreach($export in $exports){
            if(!$export.Playlist.Value){$messages.Add("$($export.Label)：書き出せる譜面がありません。");continue}
            $file=[Microsoft.Win32.SaveFileDialog]::new()
            $file.Title="$($export.Label) プレイリストの保存"
            $file.Filter='Beat Saber プレイリスト (*.bplist)|*.bplist';$file.DefaultExt='.bplist';$file.AddExtension=$true
            $file.OverwritePrompt=$true
            $file.FileName=$export.FileName
            if($file.ShowDialog($Window) -ne $true){return}
            $path=[IO.Path]::GetFullPath($file.FileName)
            if($pending.Path -contains $path){throw '同じファイル名には保存できません。区分ごとに別のファイル名を選んでください。'}
            if([IO.Path]::GetExtension($path) -ine '.bplist'){throw 'ファイル名の拡張子は .bplist にしてください。'}
            $pending.Add([pscustomobject]@{Path=$path;Export=$export})
        }
        foreach($save in $pending){
            $export=$save.Export
            $playlist=$export.Playlist
            Write-StarPlaylist $save.Path $playlist
            $line=('{0}：{1}曲／{2}譜面を書き出しました。' -f $export.Label,$playlist.SongCount,$playlist.ChartCount)
            if($playlist.Skipped){$line+=('{0}譜面は識別情報が不足しているため除外しました。' -f $playlist.Skipped)}
            $messages.Add($line)
        }
    }catch{$messages.Add('書き出せませんでした：'+$_.Exception.Message)}
    $info.Text=$messages -join [Environment]::NewLine
}
function Update-BandDetailWindow {
    $d=$script:bandDetailWindow
    if(!$d){return}
    $gridDetail=$d.FindName('Charts')
    $prev=$d.FindName('PreviousBand')
    $next=$d.FindName('NextBand')
    $rows=@($script:detailBandRows)
    if(!$script:result -or !$rows.Count){
        $gridDetail.ItemsSource=$null
        $d.Tag=$null
        $d.FindName('Caption').Text='集計後に星帯を選べます'
        Update-PlaylistExportButton $d
        $prev.IsEnabled=$false;$next.IsEnabled=$false
        return
    }
    $w=[decimal]::Parse([string]$combo.SelectedItem.Tag,[Globalization.CultureInfo]::InvariantCulture)
    # Keep the containing band on a width change; allow gaps without inventing empty bands.
    $index=0
    while($index -lt ($rows.Count-1) -and ($rows[$index].Low+$w) -le $script:bandDetailLow){$index++}
    $row=$rows[$index]
    $script:bandDetailLow=$row.Low
    $details=@(Get-BandDetails $script:result $row.Low ($row.Low+$w) ($zeroFail.IsChecked -eq $true))
    foreach($column in $gridDetail.Columns){$column.SortDirection=$null}
    $gridDetail.ItemsSource=$details
    $d.Tag=$row.Band
    $d.FindName('Info').Text='クリア済みは自己ベスト、未クリアは最新のフェイルを表示します。'
    Update-PlaylistExportButton $d
    $gridDetail.SelectedIndex=-1
    if($details.Count){$gridDetail.ScrollIntoView($details[0])}
    $d.FindName('Caption').Text=('{0}  ·  {1}  ·  {2:N0} 譜面' -f $row.Band,$script:result.Name,$details.Count)
    $prev.IsEnabled=($index -gt 0)
    $next.IsEnabled=($index -lt ($rows.Count-1))
}
function Move-BandDetail([int]$Step) {
    if(!$script:result -or !$script:bandDetailWindow){return}
    $rows=@($script:detailBandRows)
    for($i=0;$i -lt $rows.Count;$i++){
        if($rows[$i].Low -ne $script:bandDetailLow){continue}
        $target=$i+$Step
        if($target -ge 0 -and $target -lt $rows.Count){
            $script:bandDetailLow=$rows[$target].Low
            Update-BandDetailWindow
        }
        return
    }
}
function Open-SelectedBand([object]$Row,[switch]$SmokeOnly) {
    if(!$Row -or !$script:result){return}
    if(!$script:bandDetailWindow){
        $script:bandDetailWindow=New-BandDetailWindow $(if($SmokeOnly){$null}else{$window})
    }
    $script:bandDetailLow=$Row.Low
    Update-BandDetailWindow
    $d=$script:bandDetailWindow
    if($SmokeOnly){return $d}
    if($d.WindowState -eq [Windows.WindowState]::Minimized){$d.WindowState=[Windows.WindowState]::Normal}
    if(!$d.IsVisible){$d.Show()}
    [void]$d.Activate()
}
