# Claude usage overlay: small always-on-top window with the 5h session limit
# and the weekly limit. Reads the last reading saved by the usage-status mod
# (Claude Code, Code tab) or by the CLI status line script, whichever is newer.
# Drag with the left mouse button, right-click for the menu.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

# One window at a time
$createdNew = $false
$script:mutex = New-Object System.Threading.Mutex($true, 'Local\ClaudeUsageOverlay', [ref]$createdNew)
if (-not $createdNew) { exit }

$claudeDir = Join-Path $HOME '.claude'
$posFile   = Join-Path $claudeDir 'usage-overlay-pos.json'
$n_ = [char]0x0144   # n with acute
$dot = [char]0x00B7

function Get-Reading {
    $cands = @()
    $storeDir = Join-Path $claudeDir 'plugins\store'
    if (Test-Path $storeDir) {
        $cands += Get-ChildItem $storeDir -Filter 'usage-status*.json' -File -ErrorAction SilentlyContinue
    }
    $cli = Join-Path $claudeDir 'statusline-usage-cache.json'
    if (Test-Path $cli) { $cands += Get-Item $cli }
    foreach ($f in ($cands | Sort-Object LastWriteTime -Descending)) {
        try {
            $j = Get-Content $f.FullName -Raw | ConvertFrom-Json
            if ($f.Name -like 'usage-status*') {
                $d = $j.last
                if ($d) { return @{ data = $d; resetMs = $true; at = $f.LastWriteTime } }
            } else {
                return @{ data = $j; resetMs = $false; at = $f.LastWriteTime }
            }
        } catch {}
    }
    return $null
}

function Format-Left([double]$ms) {
    $mins = [math]::Max(0, [math]::Round($ms / 60000))
    $d = [math]::Floor($mins / 1440); $h = [math]::Floor(($mins % 1440) / 60); $m = $mins % 60
    if ($d -gt 0) { return "${d}d${h}h" }
    if ($h -gt 0) { return "${h}h$($m.ToString('00'))m" }
    return "${m}m"
}

function Get-Brush([double]$pct) {
    if ($pct -ge 90) { return '#E5484D' }
    if ($pct -ge 70) { return '#E2A336' }
    return '#46A758'
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ResizeMode="NoResize"
        SizeToContent="WidthAndHeight" Title="Claude usage">
  <Border x:Name="Root" Background="#E61F1E1D" CornerRadius="10" Padding="12,7" BorderBrush="#33FFFFFF" BorderThickness="1">
    <StackPanel Orientation="Horizontal">
      <TextBlock Text="5h" Foreground="#CCFFFFFF" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/>
      <Grid Width="80" Height="8" VerticalAlignment="Center">
        <Border Background="#33FFFFFF" CornerRadius="4"/>
        <Border x:Name="Bar5" CornerRadius="4" HorizontalAlignment="Left" Width="0" Background="#46A758"/>
      </Grid>
      <TextBlock x:Name="Pct5" Text="--" Foreground="White" FontWeight="SemiBold" FontSize="12" MinWidth="36" TextAlignment="Right" VerticalAlignment="Center"/>
      <TextBlock x:Name="Rst5" Text="" Foreground="#99FFFFFF" FontSize="11" Margin="6,0,0,0" VerticalAlignment="Center"/>
      <Border Width="1" Background="#33FFFFFF" Margin="10,2"/>
      <TextBlock x:Name="LblW" Text="7d" Foreground="#CCFFFFFF" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/>
      <Grid Width="80" Height="8" VerticalAlignment="Center">
        <Border Background="#33FFFFFF" CornerRadius="4"/>
        <Border x:Name="BarW" CornerRadius="4" HorizontalAlignment="Left" Width="0" Background="#46A758"/>
      </Grid>
      <TextBlock x:Name="PctW" Text="--" Foreground="White" FontWeight="SemiBold" FontSize="12" MinWidth="36" TextAlignment="Right" VerticalAlignment="Center"/>
      <TextBlock x:Name="RstW" Text="" Foreground="#99FFFFFF" FontSize="11" Margin="6,0,0,0" VerticalAlignment="Center"/>
    </StackPanel>
  </Border>
</Window>
"@

$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($n in 'Bar5','Pct5','Rst5','BarW','PctW','RstW','Root') { $ui[$n] = $win.FindName($n) }
$cycle = [string][char]0x21BB   # reset arrow

function Set-Row($bar, $pctBox, $rstBox, $w, [bool]$resetMs) {
    if ($null -eq $w) { $bar.Width = 0; $pctBox.Text = '--'; $rstBox.Text = ''; return }
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $pct = [double]$w.pct
    $reset = if ($w.reset) { [double]$w.reset * ($(if ($resetMs) { 1 } else { 1000 })) } else { 0 }
    if ($reset -gt 0 -and $reset -le $now) {
        $pct = 0; $rstBox.Text = 'reset'
    } elseif ($reset -gt 0) {
        $local = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$reset).LocalDateTime
        $rstBox.Text = "$cycle$(Format-Left ($reset - $now))"
        $rstBox.ToolTip = "reset: $($local.ToString('dddd HH:mm'))"
    } else { $rstBox.Text = '' }
    $bar.Width = [math]::Min(80, [math]::Max(0, 80 * $pct / 100))
    $bar.Background = (New-Object System.Windows.Media.BrushConverter).ConvertFromString((Get-Brush $pct))
    $pctBox.Text = "$([math]::Round($pct))%"
}

function Update-View {
    $r = Get-Reading
    if ($null -eq $r) {
        Set-Row $ui.Bar5 $ui.Pct5 $ui.Rst5 $null $true
        Set-Row $ui.BarW $ui.PctW $ui.RstW $null $true
        $ui.Root.ToolTip = 'brak danych - wy' + [char]0x015B + 'lij co' + [char]0x015B + ' w zak' + [char]0x0142 + 'adce Code'
        return
    }
    Set-Row $ui.Bar5 $ui.Pct5 $ui.Rst5 $r.data.five_hour $r.resetMs
    Set-Row $ui.BarW $ui.PctW $ui.RstW $r.data.seven_day $r.resetMs
    $ui.Root.ToolTip = "5h = limit sesji, 7d = limit tygodniowy`nostatni odczyt z Code: $($r.at.ToString('dd.MM HH:mm'))"
}

# Position: restore last, else top-right corner
$script:placed = $false
$win.Add_ContentRendered({
    $wa = [System.Windows.SystemParameters]::WorkArea
    $left = $wa.Right - $win.ActualWidth - 16
    $top = $wa.Top + 16
    if (Test-Path $posFile) {
        try { $p = Get-Content $posFile -Raw | ConvertFrom-Json; $left = [double]$p.left; $top = [double]$p.top } catch {}
    }
    # Keep the whole window on screen
    $win.Left = [math]::Max($wa.Left, [math]::Min($left, $wa.Right - $win.ActualWidth))
    $win.Top = [math]::Max($wa.Top, [math]::Min($top, $wa.Bottom - $win.ActualHeight))
    Set-OnScreen
    $script:placed = $true
})

# Keep the window inside the work area of the screen it is on (never under
# the taskbar or off a screen that was unplugged) and above other windows.
function Set-OnScreen {
    try {
        $src = [System.Windows.PresentationSource]::FromVisual($win)
        if (-not $src) { return }
        $m = $src.CompositionTarget.TransformToDevice; $sx = $m.M11; $sy = $m.M22
        $cx = [int](($win.Left + $win.ActualWidth / 2) * $sx); $cy = [int](($win.Top + $win.ActualHeight / 2) * $sy)
        $wa = [System.Windows.Forms.Screen]::FromPoint((New-Object System.Drawing.Point($cx, $cy))).WorkingArea
        $l = $wa.Left / $sx; $t = $wa.Top / $sy; $r = $wa.Right / $sx; $b = $wa.Bottom / $sy
        $nl = [math]::Max($l, [math]::Min($win.Left, $r - $win.ActualWidth))
        $nt = [math]::Max($t, [math]::Min($win.Top, $b - $win.ActualHeight))
        if ($nl -ne $win.Left) { $win.Left = $nl }
        if ($nt -ne $win.Top) { $win.Top = $nt }
        $win.Topmost = $false; $win.Topmost = $true
    } catch {}
}

$win.Add_MouseLeftButtonDown({ try { $win.DragMove() } catch {}; Set-OnScreen })
$win.Add_LocationChanged({
    if (-not $script:placed) { return }
    try { @{ left = $win.Left; top = $win.Top } | ConvertTo-Json -Compress | Set-Content $posFile } catch {}
})

$menu = New-Object System.Windows.Controls.ContextMenu
$miRefresh = New-Object System.Windows.Controls.MenuItem; $miRefresh.Header = 'Od' + [char]0x015B + 'wie' + [char]0x017C
$miRefresh.Add_Click({ Update-View })
$miClose = New-Object System.Windows.Controls.MenuItem; $miClose.Header = 'Zamknij'
$miClose.Add_Click({ $win.Close() })
[void]$menu.Items.Add($miRefresh); [void]$menu.Items.Add($miClose)
$win.ContextMenu = $menu

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(30)
$timer.Add_Tick({ Update-View; Set-OnScreen })
$timer.Start()

Update-View
[void]$win.ShowDialog()
