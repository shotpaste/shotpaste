using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using ShotPaste.Windows.Controls;
using ShotPaste.Windows.Services;
using Button = System.Windows.Controls.Button;
using ListBox = System.Windows.Controls.ListBox;
using TextBox = System.Windows.Controls.TextBox;
using ComboBox = System.Windows.Controls.ComboBox;
using Control = System.Windows.Controls.Control;
using Orientation = System.Windows.Controls.Orientation;
using Panel = System.Windows.Controls.Panel;

namespace ShotPaste.Windows.Views;

public sealed class TranscriptionResultsWindow : Window
{
    private readonly ListBox _list = new() { DisplayMemberPath = "Label", BorderThickness = new Thickness(0), Padding = new Thickness(6) };
    private readonly RecordingTranscriptionJobs _jobs = RecordingTranscriptionJobs.Shared;
    private readonly TextBox _search = new() { MinWidth = 240, Margin = new Thickness(0, 0, 10, 0) };
    private readonly ComboBox _filter = new() { MinWidth = 154 };
    private readonly TextBlock _empty = new() { Margin = new Thickness(24), TextWrapping = TextWrapping.Wrap, HorizontalAlignment = System.Windows.HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, TextAlignment = TextAlignment.Center };
    private readonly TextBlock _previewTitle = new() { FontSize = 15, FontWeight = FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap };
    private readonly TextBlock _previewMeta = new() { FontSize = 12, Margin = new Thickness(0, 4, 0, 10), TextWrapping = TextWrapping.Wrap };
    private readonly TextBlock _previewBody = new() { FontSize = 13, LineHeight = 20, TextWrapping = TextWrapping.Wrap };
    private readonly Button _openButton;
    private readonly Button _retryButton;
    private readonly Dictionary<Guid, RecordingTranscriptWindow> _details = [];
    private sealed record Row(RecordingTranscriptionJob Job, string Label);
    private static string L(string key) => LocalizationService.Text(LocalizationService.CurrentLanguage, key);

    public TranscriptionResultsWindow()
    {
        AutomationProperties.SetAutomationId(this, "TranscriptionResultsWindow");
        SetResourceReference(ForegroundProperty, "TextBrush");
        SetResourceReference(BackgroundProperty, "WindowBackdropBrush");
        _list.SetResourceReference(Control.ForegroundProperty, "TextBrush");
        _list.SetResourceReference(Control.BackgroundProperty, "SurfaceBrush");
        _empty.SetResourceReference(TextBlock.ForegroundProperty, "SecondaryTextBrush");
        _previewTitle.SetResourceReference(TextBlock.ForegroundProperty, "TextBrush");
        _previewMeta.SetResourceReference(TextBlock.ForegroundProperty, "SecondaryTextBrush");
        _previewBody.SetResourceReference(TextBlock.ForegroundProperty, "TextBrush");
        Title = AppBuildIdentity.Current.FormatWindowTitle(LocalizationService.TranslatePhrase("转写结果"));
        Width = 940;
        Height = 580;
        MinWidth = 740;
        MinHeight = 440;
        WindowStyle = WindowStyle.None;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        WindowAppearanceService.Attach(this, WindowBackdropKind.Mica);

        var root = new Grid();
        root.SetResourceReference(Panel.BackgroundProperty, "WindowBackdropBrush");
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        var titleBar = new WindowTitleBar();
        Grid.SetRow(titleBar, 0);
        root.Children.Add(titleBar);

        var filters = new Grid { Margin = new Thickness(20, 14, 20, 12) };
        filters.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        filters.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        _search.ToolTip = L("recording.results.search");
        AutomationProperties.SetName(_search, L("recording.results.search"));
        AutomationProperties.SetName(_filter, L("recording.results.filter"));
        _filter.Items.Add(new ComboBoxItem { Content = L("recording.results.all"), Tag = "all" });
        _filter.Items.Add(new ComboBoxItem { Content = L("recording.results.audio"), Tag = "audio" });
        _filter.Items.Add(new ComboBoxItem { Content = L("recording.results.video"), Tag = "video" });
        _filter.SelectedIndex = 0;
        Grid.SetColumn(_search, 0);
        Grid.SetColumn(_filter, 1);
        filters.Children.Add(_search);
        filters.Children.Add(_filter);
        Grid.SetRow(filters, 1);
        root.Children.Add(filters);

        // Master-detail split: exactly one ListBox, one TextBox, one ComboBox (AudioRecordingUiE2E contract).
        var body = new Grid { Margin = new Thickness(20, 0, 20, 14) };
        body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1.1, GridUnitType.Star) });
        body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(14) });
        body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        var listHost = new Grid();
        listHost.Children.Add(_list);
        listHost.Children.Add(_empty);
        var listCard = new Border { BorderThickness = new Thickness(1), ClipToBounds = true, Child = listHost };
        listCard.SetResourceReference(Border.BackgroundProperty, "SurfaceBrush");
        listCard.SetResourceReference(Border.BorderBrushProperty, "BorderBrush");
        listCard.SetResourceReference(Border.CornerRadiusProperty, "Radius.Card");
        Grid.SetColumn(listCard, 0);
        body.Children.Add(listCard);

        var previewStack = new StackPanel();
        previewStack.Children.Add(_previewTitle);
        previewStack.Children.Add(_previewMeta);
        var previewDivider = new Border { Height = 1, Margin = new Thickness(0, 0, 0, 12) };
        previewDivider.SetResourceReference(Border.BackgroundProperty, "DividerBrush");
        previewStack.Children.Add(previewDivider);
        previewStack.Children.Add(_previewBody);
        var previewScroller = new ScrollViewer
        {
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Padding = new Thickness(16),
            Content = previewStack
        };
        var previewCard = new Border { BorderThickness = new Thickness(1), ClipToBounds = true, Child = previewScroller };
        previewCard.SetResourceReference(Border.BackgroundProperty, "SurfaceBrush");
        previewCard.SetResourceReference(Border.BorderBrushProperty, "BorderBrush");
        previewCard.SetResourceReference(Border.CornerRadiusProperty, "Radius.Card");
        Grid.SetColumn(previewCard, 2);
        body.Children.Add(previewCard);

        Grid.SetRow(body, 2);
        root.Children.Add(body);

        var actions = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = System.Windows.HorizontalAlignment.Right };
        _retryButton = new Button { Content = LocalizationService.TranslatePhrase("重试"), MinWidth = 90, Margin = new Thickness(0, 0, 8, 0), IsEnabled = false };
        _retryButton.Click += (_, _) =>
        {
            if (_list.SelectedItem is not Row row || row.Job.State is not ("failed" or "cancelled" or "interrupted")) return;
            if (row.Job.RequiresResubmission)
            {
                if (LocalizedDialogService.Show(this, L("recording.cloud.uncertain"), L("recording.cloud.resubmit"),
                    MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;
                _jobs.Retry(row.Job, true);
            }
            else _jobs.Retry(row.Job);
        };
        _openButton = new Button { Content = LocalizationService.TranslatePhrase("打开"), MinWidth = 96, IsEnabled = false };
        _openButton.SetResourceReference(StyleProperty, "AccentButton");
        _openButton.Click += (_, _) => Open();
        actions.Children.Add(_retryButton);
        actions.Children.Add(_openButton);

        var footer = new Border { BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(20, 12, 20, 12), Child = actions };
        footer.SetResourceReference(Border.BackgroundProperty, "ChromeBrush");
        footer.SetResourceReference(Border.BorderBrushProperty, "DividerBrush");
        Grid.SetRow(footer, 3);
        root.Children.Add(footer);

        Content = root;
        _list.SelectionChanged += (_, _) => UpdatePreviewPane();
        _list.MouseDoubleClick += (_, _) => Open();
        _list.KeyDown += (_, e) => { if (e.Key == Key.Enter) Open(); };
        _search.TextChanged += (_, _) => Refresh();
        _filter.SelectionChanged += (_, _) => Refresh();
        PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape)
            {
                if (!string.IsNullOrEmpty(_search.Text)) _search.Clear();
                else Close();
                e.Handled = true;
            }
            else if (Keyboard.Modifiers == ModifierKeys.Control && e.Key == Key.F)
            {
                _search.Focus();
                _search.SelectAll();
                e.Handled = true;
            }
        };
        Loaded += (_, _) => WindowAppearanceService.ConstrainToWorkingArea(this);
        _jobs.Changed += OnChanged;
        Closed += (_, _) => _jobs.Changed -= OnChanged;
        Refresh();
    }

    private void OnChanged(object? sender, EventArgs e) { if (!Dispatcher.HasShutdownStarted) _ = Dispatcher.BeginInvoke(Refresh); }

    private void Refresh()
    {
        var selected = (_list.SelectedItem as Row)?.Job.Id;
        var rows = _jobs.Jobs.Where(job => Matches(job, (_filter.SelectedItem as ComboBoxItem)?.Tag as string ?? "all", _search.Text))
            .Select(job => new Row(job, $"{job.CreatedAt.LocalDateTime:g}  {job.DisplayName}  ·  {RecordingTranscriptWindow.StateText(job.State)}")).ToArray();
        _list.ItemsSource = rows;
        _empty.Text = L(_jobs.Jobs.Count == 0 ? "recording.results.empty" : "recording.results.no-matches");
        _empty.Visibility = rows.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
        if (selected is not null) _list.SelectedItem = _list.Items.Cast<Row>().FirstOrDefault(row => row.Job.Id == selected);
        else if (rows.Length > 0 && _list.SelectedItem is null) _list.SelectedIndex = 0;
        UpdatePreviewPane();
    }

    private void UpdatePreviewPane()
    {
        if (_list.SelectedItem is not Row row)
        {
            _openButton.IsEnabled = false;
            _retryButton.IsEnabled = false;
            _previewTitle.Text = LocalizationService.TranslatePhrase("转写结果");
            _previewMeta.Text = string.Empty;
            _previewBody.Text = _empty.Text;
            return;
        }
        var job = row.Job;
        _openButton.IsEnabled = true;
        _retryButton.IsEnabled = job.State is "failed" or "cancelled" or "interrupted";
        _previewTitle.Text = job.DisplayName;
        _previewMeta.Text = $"{job.CreatedAt.LocalDateTime:g}  ·  {RecordingTranscriptWindow.StateText(job.State)}";
        if (job.HasTranscript)
        {
            var text = !string.IsNullOrWhiteSpace(job.AiText) ? job.AiText : job.RawText;
            _previewBody.Text = text.Length > 1400 ? text[..1400] + "…" : text;
        }
        else if (!string.IsNullOrWhiteSpace(job.Error))
        {
            _previewBody.Text = job.Error;
        }
        else
        {
            _previewBody.Text = RecordingTranscriptWindow.StateText(job.State);
        }
    }

    internal static bool Matches(RecordingTranscriptionJob job, string filter, string query)
    {
        var audio = new[] { ".m4a", ".wav", ".mp3", ".flac" }.Contains(Path.GetExtension(job.RecordingPath), StringComparer.OrdinalIgnoreCase);
        if (filter == "audio" && !audio || filter == "video" && audio) return false;
        return string.IsNullOrWhiteSpace(query) || job.DisplayName.Contains(query.Trim(), StringComparison.CurrentCultureIgnoreCase) ||
            job.CreatedAt.LocalDateTime.ToString("g").Contains(query.Trim(), StringComparison.CurrentCultureIgnoreCase) ||
            job.CreatedAt.LocalDateTime.ToString("yyyy-MM-dd").Contains(query.Trim(), StringComparison.Ordinal);
    }

    public void SelectRecording(string path)
    {
        _search.Text = "";
        _filter.SelectedIndex = 0;
        Refresh();
        _list.SelectedItem = _list.Items.Cast<Row>().FirstOrDefault(row => string.Equals(row.Job.RecordingPath, path, StringComparison.OrdinalIgnoreCase));
        if (_list.SelectedItem is not null) _list.ScrollIntoView(_list.SelectedItem);
        UpdatePreviewPane();
    }

    private void Open()
    {
        if (_list.SelectedItem is not Row row) return;
        if (_details.TryGetValue(row.Job.Id, out var existing)) { existing.Activate(); return; }
        var detail = new RecordingTranscriptWindow(row.Job);
        _details[row.Job.Id] = detail;
        detail.Closed += (_, _) => _details.Remove(row.Job.Id);
        detail.Show();
    }
}
