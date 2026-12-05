using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using System.Windows.Threading;
using ShotPaste.Windows.Controls;
using ShotPaste.Windows.Models;
using ShotPaste.Windows.Services;
using Button = System.Windows.Controls.Button;
using CheckBox = System.Windows.Controls.CheckBox;
using ComboBox = System.Windows.Controls.ComboBox;
using Control = System.Windows.Controls.Control;
using Orientation = System.Windows.Controls.Orientation;
using Panel = System.Windows.Controls.Panel;

namespace ShotPaste.Windows.Views;

public sealed class AudioRecordingPreparationWindow : Window
{
    private readonly CheckBox _system;
    private readonly CheckBox _microphone;
    private readonly CheckBox _transcribe;
    private readonly CheckBox _ai;
    private readonly ComboBox _language;
    private readonly ComboBox _template;
    public bool SystemAudio => _system.IsChecked == true;
    public bool Microphone => _microphone.IsChecked == true;
    public bool Transcribe => _transcribe.IsEnabled && _transcribe.IsChecked == true;
    public bool UseAI => Transcribe && _ai.IsChecked == true;
    public string SpeechLanguage => (_language.SelectedItem as ComboBoxItem)?.Tag as string ?? "auto";
    public string OrganizationTemplate => (_template.SelectedItem as ComboBoxItem)?.Tag as string ?? "generalNotes";
    internal static string L(string key, string fallback) => LocalizationService.Text(LocalizationService.CurrentLanguage, key, fallback);

    public AudioRecordingPreparationWindow(AppSettings settings)
    {
        SetResourceReference(ForegroundProperty, "TextBrush");
        SetResourceReference(BackgroundProperty, "WindowBackdropBrush");
        AutomationProperties.SetAutomationId(this, "AudioRecordingPreparationWindow");
        Title = AppBuildIdentity.Current.FormatWindowTitle(L("audio-recording.start-button", "Start Audio Recording"));
        Width = 468;
        SizeToContent = SizeToContent.Height;
        ResizeMode = ResizeMode.NoResize;
        WindowStyle = WindowStyle.None;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;

        var root = new Grid();
        root.SetResourceReference(Panel.BackgroundProperty, "WindowBackdropBrush");
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        var titleBar = new WindowTitleBar { ShowMinimize = false, ShowMaximize = false };
        Grid.SetRow(titleBar, 0);
        root.Children.Add(titleBar);

        var body = new StackPanel { Margin = new Thickness(20, 16, 20, 18) };
        Grid.SetRow(body, 1);

        _system = Toggle("audio-recording.system-audio", "System audio", settings.AudioRecordSystemAudio);
        _microphone = Toggle("audio-recording.microphone", "Microphone", settings.AudioRecordMicrophone);
        _transcribe = Toggle("audio-recording.automatic-transcription", "Automatic transcription", settings.AudioTranscriptionEnabled);
        _transcribe.IsEnabled = settings.RecordingTranscriptionCloudVerified && RecordingTranscriptionConfiguration.FromSettings(settings) is not null;
        _ai = Toggle("audio-recording.automatic-ai", "Automatic AI processing", settings.AudioTranscriptionUseAI);

        var sourcesPanel = new StackPanel();
        sourcesPanel.Children.Add(_system);
        sourcesPanel.Children.Add(Divider());
        sourcesPanel.Children.Add(_microphone);
        body.Children.Add(Card(sourcesPanel, new Thickness(0, 0, 0, 12)));

        _language = new ComboBox { Margin = new Thickness(0, 6, 0, 10), MinWidth = 180 };
        AutomationProperties.SetName(_language, LocalizationService.TranslatePhrase("录屏语音语言"));
        var automatic = new ComboBoxItem { Content = L("common.automatic", "Auto"), Tag = "auto" };
        _language.Items.Add(automatic);
        _language.SelectedItem = automatic;
        foreach (var language in LocalizationService.SupportedLanguages)
        {
            var code = language.Code == "zh-TW" ? "zh-CN" : language.Code;
            if (_language.Items.OfType<ComboBoxItem>().Any(item => Equals(item.Tag, code))) continue;
            var item = new ComboBoxItem { Content = language.NativeName, Tag = code };
            _language.Items.Add(item);
            if (code == settings.AudioTranscriptionLanguage) _language.SelectedItem = item;
        }

        _template = new ComboBox { Margin = new Thickness(0, 6, 0, 0) };
        _template.Items.Add(new ComboBoxItem { Content = L("audio-recording.template-general-notes", "General notes"), Tag = "generalNotes" });
        _template.Items.Add(new ComboBoxItem { Content = L("audio-recording.template-interview-qa", "Interview Q&A"), Tag = "interviewQA" });
        _template.SelectedIndex = settings.RecordingTranscriptionTemplate == "interviewQA" ? 1 : 0;
        AutomationProperties.SetName(_template, L("audio-recording.template", "Transcript template"));

        var transcriptionPanel = new StackPanel();
        transcriptionPanel.Children.Add(_transcribe);
        transcriptionPanel.Children.Add(Divider());
        transcriptionPanel.Children.Add(_ai);
        transcriptionPanel.Children.Add(Divider());
        transcriptionPanel.Children.Add(FieldLabel(LocalizationService.TranslatePhrase("录屏语音语言")));
        transcriptionPanel.Children.Add(_language);
        transcriptionPanel.Children.Add(FieldLabel(L("audio-recording.template", "Transcript template")));
        transcriptionPanel.Children.Add(_template);
        body.Children.Add(Card(transcriptionPanel, new Thickness(0, 0, 0, 12)));

        var disclosureText = new TextBlock
        {
            Text = L("audio-recording.windows-privacy-disclosure", "Transcription sends selected audio to your Volcengine account. AI processing sends transcript text to your configured provider."),
            TextWrapping = TextWrapping.Wrap,
            FontSize = 12,
            Opacity = 0.82
        };
        disclosureText.SetResourceReference(TextBlock.ForegroundProperty, "TextBrush");
        var disclosureBanner = new Border { Child = disclosureText };
        disclosureBanner.SetResourceReference(StyleProperty, "CalloutBannerInfo");
        body.Children.Add(disclosureBanner);
        root.Children.Add(body);

        var buttons = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = System.Windows.HorizontalAlignment.Right };
        var cancel = new Button
        {
            Content = LocalizationService.TranslatePhrase("取消"),
            IsCancel = true,
            MinWidth = 84,
            Margin = new Thickness(0, 0, 8, 0),
            Padding = new Thickness(14, 6, 14, 6)
        };
        var start = new Button
        {
            Content = L("audio-recording.start-button", "Start Audio Recording"),
            IsDefault = true,
            MinWidth = 104,
            Padding = new Thickness(16, 6, 16, 6)
        };
        start.SetResourceReference(StyleProperty, "AccentButton");
        AutomationProperties.SetAutomationId(start, "AudioRecordingStart");
        start.Click += (_, _) => DialogResult = true;
        buttons.Children.Add(cancel);
        buttons.Children.Add(start);

        var footer = new Border
        {
            BorderThickness = new Thickness(0, 1, 0, 0),
            Padding = new Thickness(20, 12, 20, 12),
            Child = buttons
        };
        footer.SetResourceReference(Border.BackgroundProperty, "ChromeBrush");
        footer.SetResourceReference(Border.BorderBrushProperty, "DividerBrush");
        Grid.SetRow(footer, 2);
        root.Children.Add(footer);

        void Update()
        {
            start.IsEnabled = SystemAudio || Microphone;
            _ai.IsEnabled = Transcribe && !string.IsNullOrWhiteSpace(settings.AgentModel) &&
                RecordingTranscriptAiProcessor.ValidEndpoint(settings.AgentEndpoint) &&
                (new Uri(settings.AgentEndpoint).IsLoopback || VolcengineTosSigner.ValidCredential(settings.AgentApiKey));
            if (!_ai.IsEnabled) _ai.IsChecked = false;
            _language.IsEnabled = Transcribe;
            _template.IsEnabled = UseAI;
        }
        foreach (var toggle in new[] { _system, _microphone, _transcribe, _ai })
        {
            toggle.Checked += (_, _) => Update();
            toggle.Unchecked += (_, _) => Update();
        }

        Content = root;
        Update();
        Loaded += (_, _) => WindowAppearanceService.ConstrainToWorkingArea(this);
        WindowAppearanceService.Attach(this, WindowBackdropKind.Mica);
    }

    private static CheckBox Toggle(string key, string fallback, bool enabled)
    {
        var box = new CheckBox { Content = L(key, fallback), IsChecked = enabled, Margin = new Thickness(0, 2, 0, 2) };
        box.SetResourceReference(StyleProperty, "ToggleSwitch");
        return box;
    }

    private static TextBlock FieldLabel(string text)
    {
        var label = new TextBlock { Text = text, FontSize = 12, FontWeight = FontWeights.SemiBold, Opacity = 0.85 };
        label.SetResourceReference(TextBlock.ForegroundProperty, "TextBrush");
        return label;
    }

    private static Border Card(UIElement child, Thickness margin)
    {
        var card = new Border { BorderThickness = new Thickness(1), Padding = new Thickness(14, 12, 14, 12), Margin = margin, Child = child };
        card.SetResourceReference(Border.BackgroundProperty, "SurfaceBrush");
        card.SetResourceReference(Border.BorderBrushProperty, "BorderBrush");
        card.SetResourceReference(Border.CornerRadiusProperty, "Radius.Card");
        return card;
    }

    private static Border Divider()
    {
        var line = new Border { Height = 1, Margin = new Thickness(0, 9, 0, 9) };
        line.SetResourceReference(Border.BackgroundProperty, "DividerBrush");
        return line;
    }
}

public sealed class AudioRecordingControlWindow : Window
{
    private readonly DispatcherTimer _timer = new() { Interval = TimeSpan.FromMilliseconds(250) };
    private readonly Ellipse _statusDot = new() { Width = 8, Height = 8, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 8, 0) };
    private readonly TextBlock _status = new() { VerticalAlignment = VerticalAlignment.Center, MinWidth = 160, FontWeight = FontWeights.SemiBold };
    private readonly StackPanel _buttons = new() { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
    private readonly Button _pause;
    private Storyboard? _pulse;
    private bool _allowClose;
    private bool? _lastPaused;
    public event EventHandler? StopRequested;
    public event EventHandler? DiscardRequested;
    public event EventHandler? RestartRequested;

    public AudioRecordingControlWindow(AudioRecordingService service)
    {
        SetResourceReference(ForegroundProperty, "TextBrush");
        SetResourceReference(BackgroundProperty, "WindowBackdropBrush");
        AutomationProperties.SetAutomationId(this, "AudioRecordingControlWindow");
        Title = AppBuildIdentity.Current.FormatWindowTitle(AudioRecordingPreparationWindow.L("audio-recording.recording", "Audio recording"));
        SizeToContent = SizeToContent.WidthAndHeight;
        ResizeMode = ResizeMode.NoResize;
        WindowStyle = WindowStyle.None;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.Manual;

        _statusDot.SetResourceReference(Shape.FillProperty, "Annotation.RedBrush");
        _status.SetResourceReference(TextBlock.ForegroundProperty, "TextBrush");
        _status.SetResourceReference(TextBlock.FontFamilyProperty, "Font.Mono");
        _status.Text = $"{Title}  00:00:00";

        var grip = new ContentControl
        {
            Width = 18,
            Height = 24,
            Margin = new Thickness(0, 0, 6, 0),
            Cursor = System.Windows.Input.Cursors.SizeAll,
            Opacity = 0.65,
            VerticalAlignment = VerticalAlignment.Center
        };
        grip.SetResourceReference(ContentControl.ContentProperty, "Icon.DragGrip");
        grip.SetResourceReference(ContentControl.ContentTemplateProperty, "Icon.CompactTemplate");
        grip.SetResourceReference(Control.ForegroundProperty, "TextBrush");

        var statusPillContent = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        statusPillContent.Children.Add(_statusDot);
        statusPillContent.Children.Add(_status);

        var statusPill = new Border
        {
            BorderThickness = new Thickness(1),
            Padding = new Thickness(10, 5, 10, 5),
            Margin = new Thickness(0, 0, 8, 0),
            Child = statusPillContent
        };
        statusPill.SetResourceReference(Border.BackgroundProperty, "HudInputBrush");
        statusPill.SetResourceReference(Border.BorderBrushProperty, "HudDividerBrush");
        statusPill.SetResourceReference(Border.CornerRadiusProperty, "Radius.Pill");

        _pause = Add("暂停录制", () => service.TogglePause(), styleKey: null);
        var stop = Add("停止录制", () => StopRequested?.Invoke(this, EventArgs.Empty), styleKey: "DangerFillButton");
        AutomationProperties.SetAutomationId(stop, "AudioRecordingStop");
        Add("重新开始", () => RestartRequested?.Invoke(this, EventArgs.Empty), styleKey: null);
        Add("丢弃", () => DiscardRequested?.Invoke(this, EventArgs.Empty), styleKey: "DestructiveButton");

        var row = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        row.Children.Add(grip);
        row.Children.Add(statusPill);
        row.Children.Add(_buttons);

        var chrome = new Border
        {
            BorderThickness = new Thickness(1),
            Padding = new Thickness(10, 7, 10, 7),
            Child = row
        };
        chrome.SetResourceReference(Border.BackgroundProperty, "HudBrush");
        chrome.SetResourceReference(Border.BorderBrushProperty, "HudBorderBrush");
        chrome.SetResourceReference(Border.CornerRadiusProperty, "Radius.Toolbar");
        chrome.MouseLeftButtonDown += (_, e) =>
        {
            if (e.ChangedButton != MouseButton.Left) return;
            var source = e.OriginalSource as DependencyObject;
            while (source is not null)
            {
                if (source is System.Windows.Controls.Primitives.ButtonBase) return;
                source = VisualTreeHelper.GetParent(source);
            }
            try { DragMove(); } catch (InvalidOperationException) { }
        };

        _timer.Tick += (_, _) =>
        {
            if (_buttons.IsEnabled) _status.Text = $"{Title}  {service.Elapsed:hh\\:mm\\:ss}";
            UpdatePauseVisual(service.IsPaused);
        };

        Content = chrome;
        Loaded += (_, _) =>
        {
            PositionBottomCenter();
            UpdatePauseVisual(service.IsPaused);
            _timer.Start();
        };
        Closed += (_, _) =>
        {
            _pulse?.Stop(this);
            _timer.Stop();
        };
        Closing += (_, args) => { if (!_allowClose) { args.Cancel = true; StopRequested?.Invoke(this, EventArgs.Empty); } };
        WindowAppearanceService.Attach(this, WindowBackdropKind.Acrylic);
    }

    private void PositionBottomCenter()
    {
        var area = WindowAppearanceService.WorkingAreaInDips(this);
        Left = Math.Clamp(area.Left + (area.Width - ActualWidth) / 2, area.Left + 12, Math.Max(area.Left + 12, area.Right - ActualWidth - 12));
        Top = Math.Max(area.Top + 12, area.Bottom - ActualHeight - 24);
    }

    private void UpdatePauseVisual(bool paused)
    {
        if (_lastPaused == paused) return;
        _lastPaused = paused;
        var label = LocalizationService.TranslatePhrase(paused ? "继续录制" : "暂停录制");
        _pause.Content = label;
        _pause.ToolTip = label;
        _statusDot.SetResourceReference(Shape.FillProperty, paused ? "WarningBrush" : "Annotation.RedBrush");
        if (paused)
        {
            _pulse?.Stop(this);
            _statusDot.Opacity = 0.65;
            _pause.SetResourceReference(Control.BackgroundProperty, "WarningSoftBrush");
            _pause.SetResourceReference(Control.ForegroundProperty, "WarningBrush");
        }
        else
        {
            _pause.ClearValue(Control.BackgroundProperty);
            _pause.ClearValue(Control.ForegroundProperty);
            _statusDot.Opacity = 1;
            if (!AccessibilityPreferences.ReduceMotion)
            {
                if (_pulse is null)
                {
                    var animation = new DoubleAnimation(1, 0.25, TimeSpan.FromMilliseconds(650))
                    {
                        AutoReverse = true,
                        RepeatBehavior = RepeatBehavior.Forever
                    };
                    Storyboard.SetTarget(animation, _statusDot);
                    Storyboard.SetTargetProperty(animation, new PropertyPath(OpacityProperty));
                    _pulse = new Storyboard();
                    _pulse.Children.Add(animation);
                }
                _pulse.Begin(this, true);
            }
        }
    }

    private Button Add(string title, Action action, string? styleKey)
    {
        var label = LocalizationService.TranslatePhrase(title);
        var button = new Button
        {
            Content = label,
            ToolTip = label,
            Margin = new Thickness(5, 0, 0, 0),
            Padding = new Thickness(11, 5, 11, 5)
        };
        if (styleKey is not null) button.SetResourceReference(StyleProperty, styleKey);
        button.Click += (_, _) => action();
        _buttons.Children.Add(button);
        return button;
    }

    public void SetSaving(bool saving)
    {
        _buttons.IsEnabled = !saving;
        if (saving) _status.Text = AudioRecordingPreparationWindow.L("audio-recording.saving", "Saving audio…");
    }

    public void CloseAfterCompletion() { _allowClose = true; Close(); }
}
