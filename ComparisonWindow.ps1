$script:comparisonWindow=$null
$script:comparisonJob=$null
$script:comparisonProgress=$null
$script:comparisonTimer=$null
$script:comparisonResult=$null
$script:comparisonClosing=$false

function New-ComparisonWindow($Owner) {
    [xml]$x=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ScoreSaber · PPv2.9 / PPv3 比較" Width="1040" Height="670" MinWidth="790" MinHeight="430"
        FontSize="14" FontFamily="Yu Gothic UI, Segoe UI" WindowStartupLocation="CenterOwner" Background="#F3F6FA"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
 <Window.Resources>
  <Style TargetType="DataGridColumnHeader"><Setter Property="Padding" Value="9,8"/><Setter Property="Background" Value="#E7EEF6"/><Setter Property="Foreground" Value="#183351"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  <Style TargetType="DataGridCell"><Setter Property="Padding" Value="8,4"/><Setter Property="BorderThickness" Value="0"/></Style>
 </Window.Resources>
 <Grid Margin="21">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <StackPanel>
   <TextBlock Text="SCORESABER / PPv2.9 → PPv3" FontSize="12" FontWeight="SemiBold" Foreground="#2C5F8E"/>
   <TextBlock Text="星の上昇幅ランキング" FontSize="26" FontWeight="Bold" Foreground="#16263A"/>
  </StackPanel>
  <StackPanel Grid.Row="1" Orientation="Horizontal" Margin="0,13,0,0">
   <Button x:Name="Fetch29" Content="2.9取得" Width="120" Height="35" ToolTip="従来のDefault Realmのランク譜面を保存"/>
   <Button x:Name="Compare3" Content="v3比較" Width="120" Height="35" Margin="8,0,0,0" ToolTip="保存済みの2.9とv3の譜面を通信せず比較"/>
   <Button x:Name="ExportComparison" Content="プレイリスト作成" Width="158" Height="35" Margin="16,0,0,0" IsEnabled="False"/>
  </StackPanel>
  <TextBlock Grid.Row="2" x:Name="StatusComparison" Text="先に「2.9取得」で保存し、「v3比較」でランキングを表示します。" TextWrapping="Wrap" Foreground="#36536C" Margin="0,11,0,9"/>
  <DataGrid Grid.Row="3" x:Name="ComparisonCharts" IsReadOnly="True" AutoGenerateColumns="False" HeadersVisibility="Column" RowHeaderWidth="0"
            CanUserAddRows="False" CanUserDeleteRows="False" CanUserSortColumns="False" RowHeight="33" ColumnHeaderHeight="37"
            EnableRowVirtualization="True" VirtualizingPanel.VirtualizationMode="Recycling" AlternatingRowBackground="#F3F7FB" Background="White" GridLinesVisibility="Horizontal" BorderBrush="#D7E0EA">
   <DataGrid.Columns>
    <DataGridTextColumn Header="順位" Binding="{Binding Rank}" Width="62"/>
    <DataGridTemplateColumn Header="曲名" Width="*">
     <DataGridTemplateColumn.CellTemplate><DataTemplate>
      <TextBlock Text="{Binding Song}" ToolTip="{Binding Song}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center" Margin="7,0"/>
     </DataTemplate></DataGridTemplateColumn.CellTemplate>
    </DataGridTemplateColumn>
    <DataGridTextColumn Header="難易度 / モード" Binding="{Binding Diff}" Width="190"/>
    <DataGridTextColumn Header="PPv2.9 ★" Binding="{Binding Stars29, StringFormat={}{0:0.00}}" Width="110"/>
    <DataGridTextColumn Header="PPv3 ★" Binding="{Binding Stars3, StringFormat={}{0:0.00}}" Width="110"/>
    <DataGridTextColumn Header="上昇幅 ★" Binding="{Binding Increase, StringFormat={}{0:+0.00}}" Width="110">
     <DataGridTextColumn.ElementStyle><Style TargetType="TextBlock"><Setter Property="Foreground" Value="#17744B"/><Setter Property="FontWeight" Value="SemiBold"/></Style></DataGridTextColumn.ElementStyle>
    </DataGridTextColumn>
   </DataGrid.Columns>
  </DataGrid>
  <TextBlock Grid.Row="4" Text="曲のハッシュ・難易度・モードが同じで、両方でランク済みの譜面のみ比較。PPv3 − PPv2.9 が正の譜面の上位100件を表示・保存します。同じ曲の複数難易度はプレイリスト内でまとめます。" Foreground="#4D6479" FontSize="12" TextWrapping="Wrap" Margin="0,10,0,0"/>
 </Grid>
</Window>
'@
    $d=[Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($x))
    if($Owner){$d.Owner=$Owner}
    $d.FindName('Fetch29').Add_Click({
        if($script:comparisonJob){
            if($script:comparisonJob.Mode -eq 'fetch'){
                $script:comparisonProgress.Cancel=$true
                $script:comparisonWindow.FindName('StatusComparison').Text='キャンセルしています…'
            }
        }else{Start-ComparisonJob 'fetch'}
    })
    $d.FindName('Compare3').Add_Click({Start-ComparisonJob 'compare'})
    $d.FindName('ExportComparison').Add_Click({Export-ComparisonPlaylist $script:comparisonWindow})
    $d.Add_Closing({
        param($sender,$e)
        if($script:comparisonJob){
            $script:comparisonProgress.Cancel=$true
            $script:comparisonClosing=$true
            $e.Cancel=$true
            $sender.FindName('StatusComparison').Text='処理を終了しています…'
        }
    })
    $d.Add_Closed({
        if($script:comparisonTimer){$script:comparisonTimer.Stop()}
        if($script:comparisonProgress){$script:comparisonProgress.Cancel=$true}
        $script:comparisonWindow=$null;$script:comparisonTimer=$null
        $script:comparisonResult=$null;$script:comparisonClosing=$false
    })
    return $d
}
function Update-ComparisonControls {
    $d=$script:comparisonWindow
    if(!$d){return}
    $busy=($null -ne $script:comparisonJob)
    $d.FindName('Fetch29').Content=if($busy -and $script:comparisonJob.Mode -eq 'fetch'){'キャンセル'}else{'2.9取得'}
    $d.FindName('Fetch29').IsEnabled=(!$busy -or $script:comparisonJob.Mode -eq 'fetch')
    $d.FindName('Compare3').IsEnabled=!$busy
    $d.FindName('ExportComparison').IsEnabled=(!$busy -and $script:comparisonResult -and $script:comparisonResult.Rows.Count -gt 0)
}
function Complete-ComparisonJob {
    if(!$script:comparisonJob){return}
    $d=$script:comparisonWindow
    $job=$script:comparisonJob
    if(!$job.Handle.IsCompleted){
        if($d -and !$script:comparisonProgress.Cancel){$d.FindName('StatusComparison').Text=$script:comparisonProgress.Text}
        return
    }
    try{
        $out=$job.Ps.EndInvoke($job.Handle)
        if($out.Count -ne 1){throw '結果の形式が不正です。'}
        if(!$d){return}
        $status=$d.FindName('StatusComparison')
        if($job.Mode -eq 'fetch'){
            $script:comparisonResult=$null
            $d.FindName('ComparisonCharts').ItemsSource=$null
            $status.Text=('PPv2.9：{0:N0} 譜面を保存しました（{1:yyyy/MM/dd HH:mm}）。「v3比較」で表示できます。' -f $out[0].Count,$out[0].At)
        }else{
            $script:comparisonResult=$out[0]
            $d.FindName('ComparisonCharts').ItemsSource=@($script:comparisonResult.Rows)
            $r=$script:comparisonResult
            $status.Text=('共通 {0:N0} 譜面 ／ 上昇 {1:N0} 譜面 ／ 表示 {2:N0} 譜面{3}保存日時：PPv2.9 {4:yyyy/MM/dd HH:mm}（{5:N0}件） ／ PPv3 {6:yyyy/MM/dd HH:mm}（{7:N0}件）' -f $r.Matched,$r.Increased,$r.Rows.Count,[Environment]::NewLine,$r.OldAt,$r.OldCount,$r.NewAt,$r.NewCount)
        }
    }catch{
        if($d){
            $status=$d.FindName('StatusComparison')
            if($script:comparisonProgress.Cancel){$status.Text='キャンセルしました。'}
            else{$status.Foreground=$red;$status.Text=if($_.Exception.InnerException){$_.Exception.InnerException.Message}else{$_.Exception.Message}}
        }
    }finally{
        $job.Ps.Dispose()
        $script:comparisonJob=$null
        if($script:comparisonWindow){
            Update-ComparisonControls
            if($script:comparisonClosing){$script:comparisonClosing=$false;$script:comparisonWindow.Close()}
        }
    }
}
function Start-ComparisonJob([string]$Mode) {
    if($script:comparisonJob -or !$script:comparisonWindow){return}
    $d=$script:comparisonWindow
    $status=$d.FindName('StatusComparison')
    $script:comparisonProgress=[hashtable]::Synchronized(@{Cancel=$false;Text=if($Mode -eq 'fetch'){'PPv2.9を取得中…'}else{'保存データを比較中…'}})
    $status.Foreground=$normal;$status.Text=$script:comparisonProgress.Text
    $ps=[powershell]::Create()
    [void]$ps.AddScript('param($f,$compare,$p,$dir,$mode,$limit) $ErrorActionPreference="Stop"; . $f; . $compare; if($mode -eq "fetch"){Update-Ppv29Data $p $dir $limit}else{Read-StarComparison $dir}').AddArgument((Join-Path $base 'ScoreSaber.ps1')).AddArgument((Join-Path $base 'StarComparison.ps1')).AddArgument($script:comparisonProgress).AddArgument($dataDir).AddArgument($Mode).AddArgument($PageSize)
    try{
        $script:comparisonJob=@{Ps=$ps;Handle=$ps.BeginInvoke();Mode=$Mode}
        Update-ComparisonControls
    }catch{
        $ps.Dispose();$script:comparisonJob=$null;Update-ComparisonControls
        $status.Foreground=$red;$status.Text=$_.Exception.Message
    }
}
function Export-ComparisonPlaylist($Window,[string]$Path='') {
    if(!$Window -or !$script:comparisonResult -or $script:comparisonJob){return}
    $status=$Window.FindName('StatusComparison')
    try{
        $playlist=New-ComparisonPlaylist $script:comparisonResult.Rows
        if(!$playlist.Value){throw '書き出せる譜面がありません。'}
        if(!$Path){
            $file=[Microsoft.Win32.SaveFileDialog]::new()
            $file.Title='星上昇幅ランキングのプレイリスト保存'
            $file.Filter='Beat Saber プレイリスト (*.bplist)|*.bplist'
            $file.DefaultExt='.bplist';$file.AddExtension=$true;$file.OverwritePrompt=$true
            $file.FileName='PPv29-to-PPv3-StarIncrease-Top100.bplist'
            if($file.ShowDialog($Window) -ne $true){return}
            $Path=$file.FileName
        }
        Write-StarPlaylist $Path $playlist
        $status.Foreground=$normal
        $status.Text=('{0:N0} 曲／{1:N0} 譜面のプレイリストを保存しました。' -f $playlist.SongCount,$playlist.ChartCount)
    }catch{
        $status.Foreground=$red;$status.Text='書き出せませんでした：'+$_.Exception.Message
    }
}
function Open-ComparisonWindow([switch]$SmokeOnly) {
    if(!$script:comparisonWindow){
        $script:comparisonResult=$null;$script:comparisonClosing=$false
        $script:comparisonWindow=New-ComparisonWindow $(if($SmokeOnly){$null}else{$window})
        $script:comparisonTimer=[Windows.Threading.DispatcherTimer]::new()
        $script:comparisonTimer.Interval=[TimeSpan]::FromMilliseconds(140)
        $script:comparisonTimer.Add_Tick({Complete-ComparisonJob})
        $script:comparisonTimer.Start()
    }
    $d=$script:comparisonWindow
    if($SmokeOnly){return $d}
    if($d.WindowState -eq [Windows.WindowState]::Minimized){$d.WindowState=[Windows.WindowState]::Normal}
    if(!$d.IsVisible){$d.Show()}
    [void]$d.Activate()
}
