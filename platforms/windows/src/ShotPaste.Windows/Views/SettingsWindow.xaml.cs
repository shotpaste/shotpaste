using System.Net.Http;
using System.Windows;
using System.Windows.Input;
using System.Text.Json;
using System.Windows.Media;
using System.Windows.Media.Animation;
using ShotPaste.Windows.Models;
using ShotPaste.Windows.Services;
using WpfTextBox = System.Windows.Controls.TextBox;

namespace ShotPaste.Windows.Views;

public partial class SettingsWindow : Window
{
    private readonly SettingsStore _store;
    private readonly Action? _settingsApplied;
    private readonly AppUpdateService _updateService = new();
    private AppSettings _draft;
    private Uri? _availableUpdatePageUri;
    private System.Windows.Point _quickActionDragOrigin;
    private int _quickActionDragIndex = -1;
    private readonly System.Windows.Threading.DispatcherTimer _liveApplyTimer = new()
    {
        Interval = TimeSpan.FromMilliseconds(180)
    };
    private bool _readyForLiveApply;
    private bool _refreshingBindings;
    private CancellationTokenSource? _llmConnectionTest;

    public SettingsWindow(SettingsStore store, string? initialTab = null, Action? settingsApplied = null)
    {
        InitializeComponent();
        WindowAppearanceService.Attach(this, WindowBackdropKind.Mica);
        _store = store;
        _settingsApplied = settingsApplied;
        _draft = JsonSerializer.Deserialize<AppSettings>(JsonSerializer.Serialize(store.Current)) ?? new AppSettings();
        DataContext = _draft;
        RecordingLanguageBox.ItemsSource = VolcengineTranscriptionProtocol.Languages;
        RefreshRecordingTranscriptionPassword();
        UpdateStatus.Text = $"{LocalizedDialogService.Text("当前版本")}: {_updateService.CurrentVersionString}";
        SelectInitialTab(initialTab);
        Loaded += async (_, _) =>
        {
            WindowAppearanceService.ConstrainToWorkingArea(this);
            UpdateUrlSchemeLabel();
            UpdateQuickAccessPreview();
            UpdateDiagnosticRecoveryNotice();
            RefreshHotkeyStatuses();
            await RefreshHistoryStorageAsync();
            await RefreshRecordingFormatSupportAsync();
            _readyForLiveApply = true;
        };
        _liveApplyTimer.Tick += (_, _) =>
        {
            _liveApplyTimer.Stop();
            _ = TryApplyDraft(showErrors: false);
        };
        AddHandler(System.Windows.Controls.Primitives.ToggleButton.CheckedEvent, new RoutedEventHandler(OnLiveSettingChanged));
        AddHandler(System.Windows.Controls.Primitives.ToggleButton.UncheckedEvent, new RoutedEventHandler(OnLiveSettingChanged));
        AddHandler(System.Windows.Controls.Primitives.Selector.SelectionChangedEvent,
            new System.Windows.Controls.SelectionChangedEventHandler(OnLiveSelectionChanged));
        AddHandler(System.Windows.Controls.Primitives.RangeBase.ValueChangedEvent,
            new RoutedPropertyChangedEventHandler<double>(OnLiveRangeChanged));
        AddHandler(Keyboard.LostKeyboardFocusEvent, new KeyboardFocusChangedEventHandler(OnLiveKeyboardFocusLost));
        Closed += (_, _) =>
        {
            _liveApplyTimer.Stop();
            CancelLlmConnectionTest();
            if (_readyForLiveApply) _ = TryApplyDraft(showErrors: false);
        };
    }

    private void OnWindowPreviewKeyDown(object sender, System.Windows.Input.KeyEventArgs e)
    {
        if (Keyboard.Modifiers != ModifierKeys.Control) return;
        if (Keyboard.FocusedElement is WpfTextBox focused && focused.Style == FindResource("HotkeyRecorder")) return;

        var index = e.Key switch
        {
            Key.D1 or Key.NumPad1 => 0,
            Key.D2 or Key.NumPad2 => 1,
            Key.D3 or Key.NumPad3 => 2,
            Key.D4 or Key.NumPad4 => 3,
            Key.D5 or Key.NumPad5 => 4,
            Key.D6 or Key.NumPad6 => 5,
            Key.D7 or Key.NumPad7 => 6,
            _ => -1
        };
        if (index < 0 || index >= SettingsTabs.Items.Count) return;
        SettingsTabs.SelectedIndex = index;
        e.Handled = true;
    }

    private void OnThemeSelectionChanged(object sender, System.Windows.Controls.SelectionChangedEventArgs e)
    {
        if (!_readyForLiveApply || _refreshingBindings) return;
        if (ThemePicker?.SelectedValue is string theme) ThemeService.Apply(theme);
    }

    private void UpdateUrlSchemeLabel()
    {
        if (!AppBuildIdentity.Current.IsDebug || UrlSchemeDescriptionText is null || string.IsNullOrEmpty(UrlSchemeDescriptionText.Text)) return;
        UrlSchemeDescriptionText.Text = UrlSchemeDescriptionText.Text.Replace(
            "shotpaste://",
            $"{AppBuildIdentity.Current.UrlScheme}://",
            StringComparison.OrdinalIgnoreCase);
    }

    private void OnCopyMcpConfiguration(object sender, RoutedEventArgs e)
    {
        EnsureMcpToken();
        var configuration = JsonSerializer.Serialize(new
        {
            mcpServers = new Dictionary<string, object>
            {
                ["shotpaste"] = new
                {
                    url = $"http://127.0.0.1:{_draft.McpServerPort}/mcp",
                    headers = new Dictionary<string, string>
                    {
                        ["Authorization"] = $"Bearer {_draft.McpServerAuthToken}"
                    }
                }
            }
        }, new JsonSerializerOptions { WriteIndented = true });
        System.Windows.Clipboard.SetText(configuration);
        McpServerStatusText.Text = ShotPaste.Windows.Services.LocalizationService.TranslatePhrase("连接配置已复制；其中包含私密 Token，请勿公开或提交到仓库。");
        ScheduleLiveApply();
    }

    private void EnsureMcpToken()
    {
        if (!string.IsNullOrWhiteSpace(_draft.McpServerAuthToken)) return;
        _draft.McpServerAuthToken = Convert.ToBase64String(System.Security.Cryptography.RandomNumberGenerator.GetBytes(32))
            .TrimEnd('=').Replace('+', '-').Replace('/', '_');
    }

    private async Task RefreshRecordingFormatSupportAsync()
    {
        var support = await RecordingFormatCapabilityService.ProbeAsync();
        var decision = RecordingFormatCapabilityService.Resolve(
            _draft.RecordingVideoFormat,
            _draft.RecordingVideoCodec,
            support);
        RecordingHevcItem.IsEnabled = support.HevcEncoderAvailable;
        RecordingHevcItem.ToolTip = LocalizationService.TranslatePhrase(support.HevcEncoderAvailable
            ? $"Windows 已检测到 {support.HevcEncoderCount} 个 HEVC 编码器。"
            : "当前系统没有可用的 HEVC 编码器；选择或导入 HEVC 时会安全回退到 H.264。");
        RecordingFormatStatus.Text = LocalizationService.TranslatePhrase(decision.UsedFallback
            ? $"当前偏好将实际输出 {decision.ActualContainer.ToUpperInvariant()} / {DisplayRecordingCodec(decision.ActualCodec)}。{support.Detail}"
            : $"可用：{decision.ActualContainer.ToUpperInvariant()} / {DisplayRecordingCodec(decision.ActualCodec)}。{support.Detail}");
    }

    private static string DisplayRecordingCodec(string codec) => codec.Equals("Hevc", StringComparison.OrdinalIgnoreCase)
        ? "HEVC (H.265)"
        : "H.264";

    private async void OnRecordingFormatChanged(object sender, System.Windows.Controls.SelectionChangedEventArgs e)
    {
        if (!IsLoaded) return;
        await Dispatcher.InvokeAsync(() => { }, System.Windows.Threading.DispatcherPriority.DataBind);
        await RefreshRecordingFormatSupportAsync();
    }

    private void SelectInitialTab(string? tab)
    {
        // Local navigation only; this does not extend the automation allow-list.
        if (tab == "ai") { AiTab.IsSelected = true; return; }
        var item = UrlSchemeService.NormalizeSettingsTab(tab) switch
        {
            "general" => GeneralTab,
            "capture-recording" => CaptureRecordingTab,
            "quick-access" => QuickAccessTab,
            "history" => HistoryTab,
            "shortcuts-appearance" => ShortcutsTab,
            "scrolling" or "screenshot" => CaptureRecordingTab,
            "appearance" => GeneralTab,
            "advanced" => AdvancedTab,
            _ => null
        };
        if (item is not null) item.IsSelected = true;
    }

    public void NavigateToTab(string? tab)
    {
        if (!string.IsNullOrWhiteSpace(tab)) SelectInitialTab(tab);
    }

    private void OnSettingsTabChanged(object sender, System.Windows.Controls.SelectionChangedEventArgs e)
    {
        if (!IsLoaded || !ReferenceEquals(e.Source, SettingsTabs)) return;
        if (AccessibilityPreferences.ReduceMotion) return;
        _ = Dispatcher.BeginInvoke(() =>
        {
            if (SettingsTabs.Template.FindName("PART_SelectedContentHost", SettingsTabs) is not System.Windows.Controls.ContentPresenter host) return;
            host.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(150))
            {
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut }
            });
            var translate = host.RenderTransform as TranslateTransform ?? new TranslateTransform();
            host.RenderTransform = translate;
            translate.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(4, 0, TimeSpan.FromMilliseconds(150))
            {
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut }
            });
        });
    }

    private void OnLiveSettingChanged(object sender, RoutedEventArgs e) => ScheduleLiveApply();
    private void OnLiveSelectionChanged(object sender, System.Windows.Controls.SelectionChangedEventArgs e)
    {
        if (e.OriginalSource is System.Windows.Controls.TabControl) return;
        ScheduleLiveApply();
    }
    private void OnLiveRangeChanged(object sender, RoutedPropertyChangedEventArgs<double> e) => ScheduleLiveApply();
    private void OnLiveKeyboardFocusLost(object sender, KeyboardFocusChangedEventArgs e) => ScheduleLiveApply();

    private bool SaveTranscriptionCredentials()
    {
        try
        {
            var speech = string.IsNullOrWhiteSpace(RecordingTranscriptionApiKeyBox.Password) ? _draft.RecordingTranscriptionApiKey : RecordingTranscriptionApiKeyBox.Password.Trim();
            var access = string.IsNullOrWhiteSpace(RecordingTranscriptionAccessKeyBox.Password) ? _draft.RecordingTranscriptionAccessKey : RecordingTranscriptionAccessKeyBox.Password.Trim();
            var secret = string.IsNullOrWhiteSpace(RecordingTranscriptionSecretKeyBox.Password) ? _draft.RecordingTranscriptionSecretKey : RecordingTranscriptionSecretKeyBox.Password.Trim();
            foreach (var value in new[] { speech, access, secret })
                if (value.Length != 0 && !VolcengineTosSigner.ValidCredential(value)) throw new ArgumentException("Invalid credential.");
            // Validate and encrypt every draft before replacing any saved credential.
            var protectedSpeech = RecordingTranscriptionCredentialProtector.Protect(speech);
            var protectedAccess = RecordingTranscriptionCredentialProtector.Protect(access);
            var protectedSecret = RecordingTranscriptionCredentialProtector.Protect(secret);
            var changedAccount = access != _draft.RecordingTranscriptionAccessKey || secret != _draft.RecordingTranscriptionSecretKey;
            var changedSpeech = speech != _draft.RecordingTranscriptionApiKey;
            _draft.RecordingTranscriptionApiKeyProtected = protectedSpeech;
            _draft.RecordingTranscriptionAccessKeyProtected = protectedAccess;
            _draft.RecordingTranscriptionSecretKeyProtected = protectedSecret;
            if (changedAccount || string.IsNullOrEmpty(_draft.RecordingTranscriptionBucket))
            {
                _draft.RecordingTranscriptionBucket = "shotpaste-tmp-" + Guid.NewGuid().ToString("N") + (AppBuildIdentity.Current.IsDebug ? "-debug" : "-release");
                _draft.RecordingTranscriptionStorageInitialized = false;
            }
            if (changedAccount || changedSpeech) _draft.RecordingTranscriptionCloudVerified = false;
            if (!TryApplyDraft(showErrors: true)) return false;
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase(_draft.RecordingTranscriptionCloudVerified ? "云端验证通过，可以在开始录音或录屏时选择转写。" : "凭证已保存，云端尚未测试。");
            return true;
        }
        catch (Exception exception) when (exception is ArgumentException or System.Security.Cryptography.CryptographicException)
        {
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase("无法安全保存 API Key，请检查凭证后重试。");
            return false;
        }
    }
    private void OnSaveTranscriptionCredentials(object sender, RoutedEventArgs e) => SaveTranscriptionCredentials();
    private void OnSaveLlmCredentials(object sender, RoutedEventArgs e)
    {
        CancelLlmConnectionTest();
        try
        {
            var key = string.IsNullOrWhiteSpace(AgentApiKeyBox.Password) ? _draft.AgentApiKey : AgentApiKeyBox.Password.Trim();
            if (key.Length > 0 && !VolcengineTosSigner.ValidCredential(key)) throw new ArgumentException();
            _draft.AgentApiKey = key;
            if (TryApplyDraft(showErrors: true)) LlmCredentialStatus.Text = LocalizationService.TranslatePhrase("凭证已保存，云端尚未测试。");
        }
        catch (Exception exception) when (exception is ArgumentException or System.Security.Cryptography.CryptographicException)
        { LlmCredentialStatus.Text = LocalizationService.TranslatePhrase("无法安全保存 API Key，请检查凭证后重试。"); }
    }

    private void OnLlmSettingsChanged(object sender, RoutedEventArgs e)
    {
        if (_refreshingBindings || LlmConnectionStatus is null) return;
        CancelLlmConnectionTest();
    }

    private void CancelLlmConnectionTest()
    {
        var previous = _llmConnectionTest;
        _llmConnectionTest = null;
        previous?.Cancel();
        if (LlmConnectionStatus is not null) LlmConnectionStatus.Text = "";
        if (TestLlmConnectionButton is not null) TestLlmConnectionButton.IsEnabled = true;
    }

    private async void OnTestLlmConnection(object sender, RoutedEventArgs e)
    {
        if (_llmConnectionTest is not null) return;
        // Capture only this provider draft. Testing does not persist the entered credential or send user content.
        var key = string.IsNullOrWhiteSpace(AgentApiKeyBox.Password) ? _draft.AgentApiKey : AgentApiKeyBox.Password.Trim();
        var configuration = new RecordingTranscriptionConfiguration("", "", "", "", "", "auto",
            AgentEndpoint: LlmEndpointBox.Text.Trim(), AgentModel: LlmModelBox.Text.Trim(), AgentApiKey: key,
            AgentApiProtocol: LlmProtocolBox.SelectedValue as string ?? "");
        using var cancellation = new CancellationTokenSource();
        _llmConnectionTest = cancellation;
        TestLlmConnectionButton.IsEnabled = false;
        LlmConnectionStatus.Text = LocalizationService.Text(LocalizationService.CurrentLanguage, "agent.testing-connection");
        try
        {
            var result = await new LlmConnectionTestService().TestAsync(configuration, cancellation.Token);
            // Edits and window closure cancel the request and prevent stale results from appearing.
            if (ReferenceEquals(_llmConnectionTest, cancellation))
                LlmConnectionStatus.Text = LocalizationService.Text(LocalizationService.CurrentLanguage, result);
        }
        catch (OperationCanceledException) when (cancellation.IsCancellationRequested) { }
        finally
        {
            if (ReferenceEquals(_llmConnectionTest, cancellation))
            {
                _llmConnectionTest = null;
                TestLlmConnectionButton.IsEnabled = true;
            }
        }
    }
    private void OnShowTranscriptionResults(object sender, RoutedEventArgs e) => new TranscriptionResultsWindow().Show();
    private async void OnTestTranscription(object sender, RoutedEventArgs e)
    {
        if (!SaveTranscriptionCredentials()) return;
        var config = RecordingTranscriptionConfiguration.FromSettings(_draft, requireInitialized: false);
        if (config is null)
        {
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase("请填写豆包语音 API Key 和 TOS AK/SK。");
            return;
        }
        _draft.RecordingTranscriptionCloudVerified = false;
        if (!TryApplyDraft(showErrors: true)) return;
        TestTranscriptionButton.IsEnabled = false;
        using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(5));
        string? sample = null;
        RecordingTranscriptionJob? verificationJob = null;
        try
        {
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase("正在初始化私有临时存储…");
            var service = new VolcengineRecordingTranscriptionService();
            await service.InitializeStorageAsync(config, timeout.Token);
            _draft.RecordingTranscriptionStorageInitialized = true;
            if (!TryApplyDraft(showErrors: true)) return;
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase("正在转写公开测试音频…");
            var (bytes, response) = await VolcengineRecordingTranscriptionService.SendAsync(new HttpRequestMessage(HttpMethod.Get,
                "https://lf3-static.bytednsdoc.com/obj/eden-cn/lm_hz_ihsph/ljhwZthlaukjlkulzlp/console/bigtts/zh_female_cancan_mars_bigtts.mp3"), timeout.Token, 2_000_000);
            using (response) VolcengineRecordingTranscriptionService.EnsureSuccess(response);
            sample = Path.Combine(AppPaths.Temp, "transcription-test-" + Guid.NewGuid().ToString("N") + ".mp3");
            await File.WriteAllBytesAsync(sample, bytes, timeout.Token);
            var job = RecordingTranscriptionJobs.Shared.Start(sample, config with { UseAI = false, SourceLanguage = "auto" });
            verificationJob = job;
            while (job.State is not ("completed" or "failed" or "cancelled")) await Task.Delay(500, timeout.Token);
            if (job.State != "completed" || !job.HasTranscript || job.CleanupPending)
                throw new RecordingTranscriptionException(RecordingTranscriptionFailure.Service);
            // Do not validate a different account if the user changed credentials during the request.
            if (_draft.RecordingTranscriptionBucket != config.Bucket || _draft.RecordingTranscriptionApiKey != config.ApiKey)
                return;
            _draft.RecordingTranscriptionCloudVerified = true;
            TryApplyDraft(showErrors: true);
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase("云端验证通过，可以在开始录音或录屏时选择转写。");
        }
        catch (Exception)
        {
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase("测试未通过，请检查网络、凭证、TOS 权限及语音服务开通状态。已保存的配置会保留。");
        }
        finally
        {
            TestTranscriptionButton.IsEnabled = true;
            if (verificationJob is not null && verificationJob.State is not ("completed" or "failed" or "cancelled")) RecordingTranscriptionJobs.Shared.Cancel(verificationJob);
            if (sample is not null) { try { File.Delete(sample); } catch (IOException) { } }
        }
    }

    private void ScheduleLiveApply()
    {
        if (!_readyForLiveApply || _refreshingBindings) return;
        _liveApplyTimer.Stop();
        _liveApplyTimer.Start();
    }

    private void OnChooseDirectory(object sender, RoutedEventArgs e)
    {
        using var dialog = new System.Windows.Forms.FolderBrowserDialog
        {
            InitialDirectory = _draft.SaveDirectory,
            Description = LocalizedDialogService.Text("选择 ShotPaste 保存目录"),
            UseDescriptionForTitle = true
        };
        if (dialog.ShowDialog() == System.Windows.Forms.DialogResult.OK)
            _draft.SaveDirectory = dialog.SelectedPath;
        RefreshBindings();
    }

    private void OnHotkeyGotKeyboardFocus(object sender, KeyboardFocusChangedEventArgs e)
    {
        if (sender is WpfTextBox textBox)
            textBox.SelectAll();
    }

    private void OnHotkeyPreviewMouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (sender is not WpfTextBox textBox || textBox.IsKeyboardFocusWithin)
            return;

        e.Handled = true;
        textBox.Focus();
    }

    private void OnHotkeyPreviewKeyDown(object sender, System.Windows.Input.KeyEventArgs e)
    {
        if (sender is not WpfTextBox textBox)
            return;

        e.Handled = true;
        if (e.Key == Key.Escape)
        {
            textBox.GetBindingExpression(WpfTextBox.TextProperty)?.UpdateTarget();
            Keyboard.ClearFocus();
            return;
        }

        if (e.Key is Key.Delete or Key.Back)
        {
            if (textBox.Tag is string clearPropertyName && typeof(AppSettings).GetProperty(clearPropertyName) is { PropertyType: not null } clearProperty)
            {
                clearProperty.SetValue(_draft, string.Empty);
                textBox.GetBindingExpression(WpfTextBox.TextProperty)?.UpdateTarget();
                RefreshHotkeyStatuses();
            }
            return;
        }

        if (!HotkeyGestureFormatter.TryFormat(e.Key, e.SystemKey, Keyboard.Modifiers, out var gesture))
            return;

        if (textBox.Tag is not string propertyName)
            return;

        var property = typeof(AppSettings).GetProperty(propertyName);
        if (property?.PropertyType != typeof(string))
            return;

        property.SetValue(_draft, gesture);
        textBox.GetBindingExpression(WpfTextBox.TextProperty)?.UpdateTarget();
        textBox.SelectAll();
        RefreshHotkeyStatuses();
    }

    private void OnSave(object sender, RoutedEventArgs e)
    {
        if (TryApplyDraft(showErrors: true)) DialogResult = true;
    }

    private bool TryApplyDraft(bool showErrors)
    {
        if (_draft.ShortcutsEnabled)
        {
            var gestures = GetHotkeys().Where(entry => !string.IsNullOrWhiteSpace(entry.Gesture)).ToArray();
            if (gestures.Any(entry => !GlobalHotkeyService.TryParseGesture(entry.Gesture, out _, out _)))
            {
                if (showErrors) LocalizedDialogService.Show(this, "快捷键格式无效。请使用类似 Ctrl+Shift+4 的组合。", "ShotPaste", MessageBoxButton.OK, MessageBoxImage.Warning);
                return false;
            }
            var conflicts = gestures.GroupBy(entry => entry.Gesture, StringComparer.OrdinalIgnoreCase)
                .Where(group => group.Count() > 1)
                .Select(group => $"{group.Key}：{string.Join("、", group.Select(entry => entry.Name))}")
                .ToArray();
            if (conflicts.Length > 0)
            {
                if (showErrors) LocalizedDialogService.Show(this, "快捷键存在内部冲突：\n\n" + string.Join("\n", conflicts), "ShotPaste", MessageBoxButton.OK, MessageBoxImage.Warning);
                return false;
            }
        }
        _draft.JpegQuality = Math.Clamp(_draft.JpegQuality, 1, 100);
        _draft.HistoryRetentionDays = Math.Max(0, _draft.HistoryRetentionDays);
        _draft.HistoryMaxCount = Math.Max(0, _draft.HistoryMaxCount);
        _draft.DiagnosticsRetentionDays = Math.Clamp(_draft.DiagnosticsRetentionDays, 1, 30);
        _draft.QuickAccessAutoDismissSeconds = Math.Clamp(_draft.QuickAccessAutoDismissSeconds, 3, 30);
        _draft.QuickAccessScale = Math.Clamp(_draft.QuickAccessScale, 0.75d, 1.5d);
        _draft.RecordingGifFps = Math.Clamp(_draft.RecordingGifFps, 5, 30);
        try
        {
            _draft.SaveDirectory = Path.GetFullPath(_draft.SaveDirectory);
            Directory.CreateDirectory(_draft.SaveDirectory);
            if (_draft.McpServerEnabled) EnsureMcpToken();
            var persisted = JsonSerializer.Deserialize<AppSettings>(JsonSerializer.Serialize(_draft)) ?? new AppSettings();
            _store.Replace(persisted);
            _settingsApplied?.Invoke();
            RefreshHotkeyStatuses();
            if (McpServerStatusText is not null)
                McpServerStatusText.Text = LocalizationService.TranslatePhrase(_draft.McpServerEnabled
                    ? $"监听地址：http://127.0.0.1:{_draft.McpServerPort}/mcp"
                    : "MCP Server 已关闭；仅启用时监听本机回环地址。");
            return true;
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
        {
            if (showErrors) LocalizedDialogService.Show(this, "无法保存设置：" + exception.Message, "ShotPaste",
                MessageBoxButton.OK, MessageBoxImage.Warning);
            return false;
        }
    }

    private async void OnPreviewRecordingEffects(object sender, RoutedEventArgs e)
    {
        var width = Math.Min(520, Math.Max(320, ActualWidth - 180));
        var localTopLeft = new System.Windows.Point((ActualWidth - width) / 2d, Math.Max(90, ActualHeight / 2d - 90));
        var localBottomRight = new System.Windows.Point(localTopLeft.X + width, localTopLeft.Y + 180);
        var screenTopLeft = PointToScreen(localTopLeft);
        var screenBottomRight = PointToScreen(localBottomRight);
        var preview = new System.Drawing.Rectangle(
            (int)Math.Round(screenTopLeft.X),
            (int)Math.Round(screenTopLeft.Y),
            Math.Max(1, (int)Math.Round(screenBottomRight.X - screenTopLeft.X)),
            Math.Max(1, (int)Math.Round(screenBottomRight.Y - screenTopLeft.Y)));
        var clicks = new MouseClickOverlayWindow(preview, _draft);
        var keys = new KeystrokeOverlayWindow(preview, _draft);
        try
        {
            clicks.Show();
            keys.Show();
            clicks.ShowClick(new System.Drawing.Point(preview.Left + preview.Width / 2, preview.Top + preview.Height / 2), false);
            keys.ShowGesture("Ctrl + Shift + 5");
            await Task.Delay(Math.Max(_draft.RecordingClickDurationMs, _draft.RecordingKeystrokeDurationMs) + 350);
        }
        finally
        {
            clicks.Close();
            keys.Close();
        }
    }

    private void OnCancel(object sender, RoutedEventArgs e) => DialogResult = false;

    private void OnQuickActionChanged(object sender, System.Windows.Controls.SelectionChangedEventArgs e)
    {
        if (!IsLoaded) return;
        _ = Dispatcher.BeginInvoke(UpdateQuickAccessPreview, System.Windows.Threading.DispatcherPriority.DataBind);
    }

    private async void OnRefreshHistoryStorage(object sender, RoutedEventArgs e) =>
        await RefreshHistoryStorageAsync();

    private void OnOpenCaptureDirectory(object sender, RoutedEventArgs e)
    {
        Directory.CreateDirectory(_draft.SaveDirectory);
        OpenTarget(_draft.SaveDirectory);
    }

    private void UpdateDiagnosticRecoveryNotice()
    {
        if (PreviousCrashNoticeBanner is null) return;
        PreviousCrashNoticeBanner.Visibility = File.Exists(Path.Combine(AppPaths.Root, "crash.log"))
            ? Visibility.Visible
            : Visibility.Collapsed;
    }

    private void OnExportDiagnosticBundle(object sender, RoutedEventArgs e)
    {
        var dialog = new Microsoft.Win32.SaveFileDialog
        {
            Title = LocalizedDialogService.Text("导出 ShotPaste 诊断包"),
            Filter = LocalizedDialogService.Text("ZIP 压缩包|*.zip|所有文件|*.*"),
            DefaultExt = ".zip",
            AddExtension = true,
            FileName = $"ShotPaste-Diagnostics-{DateTime.Now:yyyyMMdd-HHmmss}.zip"
        };
        if (dialog.ShowDialog(this) != true) return;
        try
        {
            DiagnosticsService.CreateSupportBundle(dialog.FileName, _draft);
            LocalizedDialogService.Show(this,
                $"{LocalizationService.TranslatePhrase("诊断包已导出：")}\n{dialog.FileName}\n\n" +
                LocalizationService.TranslatePhrase("包内设置已移除保存路径、设备标识和 MCP Token。"),
                "ShotPaste", MessageBoxButton.OK, MessageBoxImage.Information);
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or InvalidDataException)
        {
            LocalizedDialogService.Show(this,
                LocalizationService.TranslatePhrase("无法导出诊断包：") + exception.Message, "ShotPaste",
                MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }

    private void OnOpenClipboardDirectory(object sender, RoutedEventArgs e)
    {
        Directory.CreateDirectory(AppPaths.ClipboardFiles);
        OpenTarget(AppPaths.ClipboardFiles);
    }

    private async Task RefreshHistoryStorageAsync()
    {
        if (CaptureStorageUsageText is null || ClipboardStorageUsageText is null) return;
        CaptureStorageUsageText.Text = ShotPaste.Windows.Services.LocalizationService.TranslatePhrase("正在计算截图与录屏目录占用…");
        ClipboardStorageUsageText.Text = ShotPaste.Windows.Services.LocalizationService.TranslatePhrase("正在计算媒体剪贴板目录占用…");
        try
        {
            var sizes = await Task.Run(() => (
                Capture: DirectorySize(_draft.SaveDirectory),
                Clipboard: DirectorySize(AppPaths.ClipboardFiles)));
            CaptureStorageUsageText.Text = LocalizationService.TranslatePhrase("截图与录屏目录占用：") +
                                           FormatByteSize(sizes.Capture);
            ClipboardStorageUsageText.Text = LocalizationService.TranslatePhrase("媒体剪贴板目录占用：") +
                                             FormatByteSize(sizes.Clipboard);
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
            CaptureStorageUsageText.Text = LocalizationService.TranslatePhrase($"无法读取存储占用：{exception.Message}");
            ClipboardStorageUsageText.Text = LocalizationService.TranslatePhrase($"无法读取存储占用：{exception.Message}");
        }
    }

    private static long DirectorySize(string path) => Directory.Exists(path)
        ? Directory.EnumerateFiles(path, "*", SearchOption.AllDirectories).Sum(file =>
        {
            try { return new FileInfo(file).Length; }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException) { return 0L; }
        })
        : 0L;

    private static string FormatByteSize(long bytes)
    {
        string[] units = ["B", "KB", "MB", "GB"];
        var value = (double)Math.Max(0, bytes);
        var unit = 0;
        while (value >= 1024 && unit < units.Length - 1) { value /= 1024; unit++; }
        return $"{value:0.#} {units[unit]}";
    }

    private void OnQuickActionDragStart(object sender, MouseButtonEventArgs e)
    {
        if (sender is not FrameworkElement { Tag: not null } handle ||
            !int.TryParse(handle.Tag.ToString(), out _quickActionDragIndex)) return;
        _quickActionDragOrigin = e.GetPosition(this);
    }

    private void OnQuickActionDragMove(object sender, System.Windows.Input.MouseEventArgs e)
    {
        if (_quickActionDragIndex < 0 || e.LeftButton != MouseButtonState.Pressed) return;
        var current = e.GetPosition(this);
        if (Math.Abs(current.X - _quickActionDragOrigin.X) < SystemParameters.MinimumHorizontalDragDistance &&
            Math.Abs(current.Y - _quickActionDragOrigin.Y) < SystemParameters.MinimumVerticalDragDistance) return;
        System.Windows.DragDrop.DoDragDrop((DependencyObject)sender, _quickActionDragIndex, System.Windows.DragDropEffects.Move);
        _quickActionDragIndex = -1;
    }

    private void OnQuickActionHandleKeyDown(object sender, System.Windows.Input.KeyEventArgs e)
    {
        if ((Keyboard.Modifiers & ModifierKeys.Alt) == 0 ||
            sender is not FrameworkElement { Tag: not null } handle ||
            !int.TryParse(handle.Tag.ToString(), out var sourceIndex)) return;
        var delta = e.Key switch
        {
            Key.Left or Key.Up => -1,
            Key.Right or Key.Down => 1,
            _ => 0
        };
        var targetIndex = sourceIndex + delta;
        if (delta == 0 || targetIndex is < 0 or > 5) return;
        EnsureQuickActionSlots();
        (_draft.QuickAccessActions[sourceIndex], _draft.QuickAccessActions[targetIndex]) =
            (_draft.QuickAccessActions[targetIndex], _draft.QuickAccessActions[sourceIndex]);
        RefreshQuickActionDesigner();
        e.Handled = true;
    }

    private void OnQuickActionDrop(object sender, System.Windows.DragEventArgs e)
    {
        if (sender is not FrameworkElement { Tag: not null } target ||
            !int.TryParse(target.Tag.ToString(), out var targetIndex) ||
            e.Data.GetData(typeof(int)) is not int sourceIndex ||
            sourceIndex == targetIndex) return;
        EnsureQuickActionSlots();
        (_draft.QuickAccessActions[sourceIndex], _draft.QuickAccessActions[targetIndex]) =
            (_draft.QuickAccessActions[targetIndex], _draft.QuickAccessActions[sourceIndex]);
        RefreshQuickActionDesigner();
        e.Handled = true;
    }

    private void OnResetQuickActions(object sender, RoutedEventArgs e)
    {
        _draft.QuickAccessActions = ["Copy", "SaveOrOpen", "Close", "Delete", "Pin", "None"];
        RefreshQuickActionDesigner();
    }

    private void RefreshQuickActionDesigner()
    {
        RefreshBindings();
        UpdateQuickAccessPreview();
    }

    private void RefreshBindings()
    {
        _refreshingBindings = true;
        try
        {
            DataContext = null;
            DataContext = _draft;
            RefreshRecordingTranscriptionPassword();
        }
        finally { _refreshingBindings = false; }
        ScheduleLiveApply();
    }

    private void RefreshRecordingTranscriptionPassword()
    {
        if (RecordingTranscriptionApiKeyBox is null) return;
        if (AgentApiKeyBox.Password != _draft.AgentApiKey) CancelLlmConnectionTest();
        var wasRefreshing = _refreshingBindings;
        _refreshingBindings = true;
        try
        {
            RecordingTranscriptionApiKeyBox.Password = _draft.RecordingTranscriptionApiKey;
            RecordingTranscriptionAccessKeyBox.Password = _draft.RecordingTranscriptionAccessKey;
            RecordingTranscriptionSecretKeyBox.Password = _draft.RecordingTranscriptionSecretKey;
            AgentApiKeyBox.Password = _draft.AgentApiKey;
            RecordingTranscriptionCredentialStatus.Text = LocalizationService.TranslatePhrase(_draft.RecordingTranscriptionCloudVerified ? "云端验证通过，可以在开始录音或录屏时选择转写。" : "凭证已保存，云端尚未测试。");
        }
        finally { _refreshingBindings = wasRefreshing; }
    }

    private void EnsureQuickActionSlots()
    {
        _draft.QuickAccessActions ??= [];
        while (_draft.QuickAccessActions.Count < 6) _draft.QuickAccessActions.Add("None");
        if (_draft.QuickAccessActions.Count > 6) _draft.QuickAccessActions = _draft.QuickAccessActions.Take(6).ToList();
    }

    private void UpdateQuickAccessPreview()
    {
        if (QuickPreviewAction1 is null) return;
        EnsureQuickActionSlots();
        var buttons = new[]
        {
            QuickPreviewAction1, QuickPreviewAction2, QuickPreviewAction3,
            QuickPreviewAction4, QuickPreviewAction5, QuickPreviewAction6
        };
        for (var index = 0; index < buttons.Length; index++)
        {
            var action = _draft.QuickAccessActions[index];
            buttons[index].Content = action switch
            {
                "Copy" => LocalizationService.TranslatePhrase("复制"),
                "SaveOrOpen" => LocalizationService.TranslatePhrase("保存"),
                "Close" => LocalizationService.TranslatePhrase("关闭"),
                "Delete" => LocalizationService.TranslatePhrase("删除"),
                "Pin" => LocalizationService.TranslatePhrase("贴图"),
                "Drag" => LocalizationService.TranslatePhrase("拖出"),
                _ => "—"
            };
            buttons[index].Opacity = action == "None" ? 0.35 : 1;
            buttons[index].IsEnabled = action != "None";
        }
    }

    private async void OnCheckForUpdates(object sender, RoutedEventArgs e)
    {
        CheckForUpdatesButton.IsEnabled = false;
        CheckForUpdatesButton.Content = LocalizedDialogService.Text("正在检查更新...");
        UpdateStatus.Text = LocalizedDialogService.Text("正在检查更新...");
        try
        {
            var result = await _updateService.CheckForUpdatesAsync();
            _draft.LastUpdateCheckUtc = DateTimeOffset.UtcNow;
            if (result.Availability == AppUpdateAvailability.UpdateAvailable)
            {
                _availableUpdatePageUri = result.LatestRelease.PageUri;
                _draft.LastPromptedUpdateVersion = result.LatestRelease.Version.ToString();
                UpdateStatus.Text = $"{LocalizedDialogService.Text("发现新版本")} · v{result.LatestRelease.Version}";
                OpenUpdatePageButton.Content = LocalizedDialogService.Text("前往 GitHub");
                OpenUpdatePageButton.Visibility = Visibility.Visible;
                if (ShowUpdateAvailablePrompt(result) == MessageBoxResult.Yes)
                    OpenTarget(result.LatestRelease.PageUri.AbsoluteUri);
            }
            else
            {
                _availableUpdatePageUri = null;
                OpenUpdatePageButton.Visibility = Visibility.Collapsed;
                UpdateStatus.Text = $"{LocalizedDialogService.Text("ShotPaste 已是最新版本。")} · v{result.CurrentVersion}";
                LocalizedDialogService.Show(
                    this,
                    $"{LocalizedDialogService.Text("ShotPaste 已是最新版本。")}\n\n{LocalizedDialogService.Text("当前版本")}: {result.CurrentVersion}",
                    LocalizedDialogService.Text("软件更新"),
                    MessageBoxButton.OK,
                    MessageBoxImage.Information);
            }
        }
        catch (Exception exception) when (exception is HttpRequestException or TaskCanceledException or JsonException or InvalidDataException)
        {
            _availableUpdatePageUri = null;
            OpenUpdatePageButton.Visibility = Visibility.Collapsed;
            UpdateStatus.Text = LocalizedDialogService.Text("无法检查更新，请确认网络连接后重试。");
            App.WriteQuickAccessLog($"GitHub update check failed: {exception.GetType().Name}");
            LocalizedDialogService.Show(
                this,
                "无法检查更新，请确认网络连接后重试。",
                "软件更新",
                MessageBoxButton.OK,
                MessageBoxImage.Warning);
        }
        finally
        {
            CheckForUpdatesButton.Content = LocalizedDialogService.Text("检查更新");
            CheckForUpdatesButton.IsEnabled = true;
        }
    }

    private MessageBoxResult ShowUpdateAvailablePrompt(AppUpdateCheckResult result) =>
        LocalizedDialogService.Show(
            this,
            $"{LocalizedDialogService.Text("当前版本")}: {result.CurrentVersion}\n" +
            $"{LocalizedDialogService.Text("最新版本")}: {result.LatestRelease.Version}\n\n" +
            LocalizedDialogService.Text("是否前往 GitHub Release 页面下载更新？"),
            LocalizedDialogService.Text("软件更新"),
            MessageBoxButton.YesNo,
            MessageBoxImage.Information);

    private void OnOpenUpdatePage(object sender, RoutedEventArgs e)
    {
        if (_availableUpdatePageUri is not null)
            OpenTarget(_availableUpdatePageUri.AbsoluteUri);
    }

    private void OnOpenReportPage(object sender, RoutedEventArgs e) => OpenTarget("https://github.com/shotpaste/shotpaste/issues");

    private void OnOpenLogDirectory(object sender, RoutedEventArgs e)
    {
        Directory.CreateDirectory(AppPaths.Root);
        OpenTarget(AppPaths.Root);
    }

    private void OnOpenLegalNotices(object sender, RoutedEventArgs e)
    {
        var localNotices = Path.Combine(AppContext.BaseDirectory, "THIRD_PARTY_NOTICES.md");
        OpenTarget(File.Exists(localNotices)
            ? localNotices
            : "https://github.com/shotpaste/shotpaste/blob/main/THIRD_PARTY_NOTICES.md");
    }

    private static void OpenTarget(string target) =>
        System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(target) { UseShellExecute = true });

    private (string Name, string Gesture)[] GetHotkeys() =>
    [
        ("One Shot", _draft.OneShotHotkey),
        ("剪贴板历史", _draft.HistoryHotkey),
        ("开始录音", _draft.AudioRecordingHotkey),
        ("录屏暂停/继续", _draft.RecordingPauseHotkey),
        ("录屏标注", _draft.RecordingAnnotationHotkey), ("重新录制", _draft.RecordingRestartHotkey),
        ("删除当前录屏", _draft.RecordingDeleteHotkey)
    ];

    private void OnResetHotkeys(object sender, RoutedEventArgs e)
    {
        var defaults = new AppSettings();
        CopyHotkeys(defaults);
    }

    private void OnClearHotkeys(object sender, RoutedEventArgs e)
    {
        var empty = new AppSettings
        {
            OneShotHotkey = string.Empty,
            HistoryHotkey = string.Empty,
            AudioRecordingHotkey = string.Empty,
            RecordingPauseHotkey = string.Empty,
            RecordingAnnotationHotkey = string.Empty,
            RecordingRestartHotkey = string.Empty,
            RecordingDeleteHotkey = string.Empty
        };
        CopyHotkeys(empty);
    }

    private void CopyHotkeys(AppSettings source)
    {
        _draft.OneShotHotkey = source.OneShotHotkey;
        _draft.HistoryHotkey = source.HistoryHotkey;
        _draft.AudioRecordingHotkey = source.AudioRecordingHotkey;
        _draft.RecordingPauseHotkey = source.RecordingPauseHotkey;
        _draft.RecordingAnnotationHotkey = source.RecordingAnnotationHotkey;
        _draft.RecordingRestartHotkey = source.RecordingRestartHotkey; _draft.RecordingDeleteHotkey = source.RecordingDeleteHotkey;
        RefreshBindings();
        RefreshHotkeyStatuses();
    }

    private void OnRefreshHotkeyStatus(object sender, RoutedEventArgs e) => RefreshHotkeyStatuses();

    private void RefreshHotkeyStatuses()
    {
        if (OneShotHotkeyStatus is null) return;
        IReadOnlyDictionary<HotkeyAction, HotkeyAvailabilityResult> results;
        try { results = GlobalHotkeyService.ProbeConfigured(_draft); }
        catch (Exception exception) when (exception is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            HotkeySummaryText.Text = LocalizationService.TranslatePhrase("无法检查快捷键状态：") + exception.Message;
            UpdateHotkeySummaryVisual("Icon.Warning", "WarningBrush");
            return;
        }
        var targets = new Dictionary<HotkeyAction, System.Windows.Controls.TextBlock>
        {
            [HotkeyAction.OneShot] = OneShotHotkeyStatus,
            [HotkeyAction.History] = HistoryHotkeyStatus,
            [HotkeyAction.AudioRecording] = AudioRecordingHotkeyStatus,
            [HotkeyAction.RecordingPause] = RecordingPauseHotkeyStatus,
            [HotkeyAction.RecordingAnnotation] = RecordingAnnotationHotkeyStatus,
            [HotkeyAction.RecordingRestart] = RecordingRestartHotkeyStatus,
            [HotkeyAction.RecordingDelete] = RecordingDeleteHotkeyStatus
        };
        foreach (var pair in targets)
        {
            var result = results[pair.Key];
            pair.Value.TextWrapping = TextWrapping.Wrap;
            var message = LocalizationService.TranslatePhrase(result.Message);
            pair.Value.Text = result.Availability switch
            {
                HotkeyAvailability.Available => "✓ " + message,
                HotkeyAvailability.Disabled => "— " + message,
                _ => "⚠ " + message
            };
            pair.Value.SetResourceReference(System.Windows.Controls.TextBlock.ForegroundProperty,
                result.Availability == HotkeyAvailability.Available ? "SuccessBrush" :
                result.Availability == HotkeyAvailability.Disabled ? "SecondaryTextBrush" : "WarningBrush");
        }
        var conflicts = results.Values.Count(result => result.Availability is HotkeyAvailability.Conflict or HotkeyAvailability.Invalid);
        if (!_draft.ShortcutsEnabled)
        {
            HotkeySummaryText.Text = LocalizationService.TranslatePhrase("全局快捷键已停用");
            UpdateHotkeySummaryVisual("Icon.Info", "SecondaryTextBrush");
        }
        else if (conflicts == 0)
        {
            HotkeySummaryText.Text = LocalizationService.TranslatePhrase("所有已启用快捷键均可注册。");
            UpdateHotkeySummaryVisual("Icon.CheckCircle", "SuccessBrush");
        }
        else
        {
            HotkeySummaryText.Text = $"{conflicts} " + LocalizationService.TranslatePhrase(
                "个快捷键不可注册。请选择其他组合，或关闭占用该组合的应用后刷新状态。Windows 没有统一的全局快捷键管理页。");
            UpdateHotkeySummaryVisual("Icon.Warning", "WarningBrush");
        }
    }

    private void UpdateHotkeySummaryVisual(string iconKey, string brushKey)
    {
        if (HotkeySummaryIcon is null) return;
        HotkeySummaryIcon.Content = FindResource(iconKey);
        HotkeySummaryIcon.SetResourceReference(System.Windows.Controls.Control.ForegroundProperty, brushKey);
    }

    private void OnRestoreDefaults(object sender, RoutedEventArgs e)
    {
        if (LocalizedDialogService.Show(this, "恢复全部默认设置？全局快捷键也会恢复默认值。", "ShotPaste",
                MessageBoxButton.OKCancel, MessageBoxImage.Warning) != MessageBoxResult.OK) return;

        CancelLlmConnectionTest();
        _draft = new AppSettings();
        RefreshBindings();
    }
}
