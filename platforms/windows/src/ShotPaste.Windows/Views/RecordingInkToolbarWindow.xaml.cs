using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using ShotPaste.Windows.Models;
using ShotPaste.Windows.Services;
using Forms = System.Windows.Forms;
using WpfButton = System.Windows.Controls.Button;
using WpfPoint = System.Windows.Point;

namespace ShotPaste.Windows.Views;

public partial class RecordingInkToolbarWindow : Window
{
    private readonly RecordingInkWindow _ink;
    private bool _initializing;

    public event EventHandler? CloseRequested;

    private readonly RecordingToolbarWindow? _recordingToolbar;

    public RecordingInkToolbarWindow(RecordingInkWindow ink, RecordingToolbarWindow? recordingToolbar = null)
    {
        _ink = ink;
        _recordingToolbar = recordingToolbar;
        _initializing = true;
        InitializeComponent();
        WindowAppearanceService.Attach(this, WindowBackdropKind.Acrylic);
        WidthSlider.Value = ink.State.StrokeWidth;
        WidthValueText.Text = Math.Round(ink.State.StrokeWidth).ToString();
        FadeCheckBox.IsChecked = ink.State.FadeEnabled;
        RefreshPolicyEditor();
        RefreshSelectedTool();
        RefreshSelectedColor();
        _initializing = false;
        Loaded += (_, _) => PositionNearCapture();
        if (_recordingToolbar is not null)
        {
            Owner = _recordingToolbar;
            _recordingToolbar.LocationChanged += OnOwnerGeometryChanged;
            _recordingToolbar.SizeChanged += OnOwnerGeometryChanged;
            Closed += (_, _) =>
            {
                _recordingToolbar.LocationChanged -= OnOwnerGeometryChanged;
                _recordingToolbar.SizeChanged -= OnOwnerGeometryChanged;
            };
        }
    }

    private void OnWindowMouseDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ChangedButton != MouseButton.Left) return;
        var source = e.OriginalSource as DependencyObject;
        while (source is not null)
        {
            if (source is System.Windows.Controls.Primitives.ButtonBase or System.Windows.Controls.Primitives.RangeBase or System.Windows.Controls.Primitives.TextBoxBase or System.Windows.Controls.Primitives.Selector)
                return;
            source = VisualTreeHelper.GetParent(source);
        }
        try { DragMove(); } catch (InvalidOperationException) { }
    }

    private void PositionNearCapture()
    {
        if (PresentationSource.FromVisual(this) is not HwndSource source) return;
        var toDip = source.CompositionTarget.TransformFromDevice;
        if (_recordingToolbar is not null)
        {
            var anchor = _recordingToolbar.GetPenAnchorBounds();
            var work = _recordingToolbar.GetMonitorWorkingAreaInDips();
            var origin = ResolveAnchoredPlacement(anchor, work, new System.Windows.Size(ActualWidth, ActualHeight));
            Left = origin.X;
            Top = origin.Y;
            return;
        }
        var bounds = _ink.CaptureBounds;
        var screen = Forms.Screen.FromRectangle(bounds);
        var captureTopLeft = toDip.Transform(new WpfPoint(bounds.Left, bounds.Top));
        var workTopLeft = toDip.Transform(new WpfPoint(screen.WorkingArea.Left, screen.WorkingArea.Top));
        var workBottomRight = toDip.Transform(new WpfPoint(screen.WorkingArea.Right, screen.WorkingArea.Bottom));
        Left = Math.Clamp(captureTopLeft.X + 8, workTopLeft.X + 8, Math.Max(workTopLeft.X + 8, workBottomRight.X - ActualWidth - 8));
        var above = captureTopLeft.Y - ActualHeight - 8;
        Top = above >= workTopLeft.Y ? above : Math.Min(workBottomRight.Y - ActualHeight - 8, captureTopLeft.Y + 8);
    }

    private void OnOwnerGeometryChanged(object? sender, EventArgs e) => PositionNearCapture();

    internal static WpfPoint ResolveAnchoredPlacement(Rect anchor, Rect workingArea, System.Windows.Size windowSize, double gap = 8)
    {
        var minimumLeft = workingArea.Left + gap;
        var maximumLeft = Math.Max(minimumLeft, workingArea.Right - windowSize.Width - gap);
        var left = Math.Clamp(anchor.Left + anchor.Width / 2 - windowSize.Width / 2, minimumLeft, maximumLeft);
        var above = anchor.Top - windowSize.Height - gap;
        var minimumTop = workingArea.Top + gap;
        var maximumTop = Math.Max(minimumTop, workingArea.Bottom - windowSize.Height - gap);
        var top = above >= minimumTop ? above : Math.Min(maximumTop, anchor.Bottom + gap);
        return new WpfPoint(left, Math.Clamp(top, minimumTop, maximumTop));
    }

    private void OnTool(object sender, RoutedEventArgs e)
    {
        if (sender is not WpfButton button || !Enum.TryParse(button.Tag?.ToString(), out RecordingAnnotationTool tool)) return;
        _ink.SelectTool(tool);
        RefreshPolicyEditor();
        RefreshSelectedTool();
    }

    private void RefreshSelectedTool()
    {
        foreach (var child in ToolPanel.Children.OfType<WpfButton>())
        {
            var selected = Enum.TryParse(child.Tag?.ToString(), out RecordingAnnotationTool tool) && tool == _ink.State.SelectedTool;
            if (selected) child.SetResourceReference(WpfButton.BackgroundProperty, "HudSelectedBrush");
            else child.ClearValue(BackgroundProperty);
            child.SetResourceReference(WpfButton.ForegroundProperty, selected ? "HudSelectedTextBrush" : "HudTextBrush");
            child.FontWeight = selected ? FontWeights.SemiBold : FontWeights.Medium;
            AutomationProperties.SetItemStatus(child, selected ? LocalizationService.TranslatePhrase("已选择") : string.Empty);
        }
    }

    private void RefreshSelectedColor()
    {
        if (ColorPanel is null) return;
        var current = _ink.State.StrokeColor;
        foreach (var swatch in ColorPanel.Children.OfType<WpfButton>())
        {
            var selected = swatch.Tag is string color && string.Equals(color, current, StringComparison.OrdinalIgnoreCase);
            swatch.SetResourceReference(BorderBrushProperty, selected ? "AccentBrush" : "HudSwatchBorderBrush");
            swatch.BorderThickness = selected ? new Thickness(2) : new Thickness(1);
            AutomationProperties.SetItemStatus(swatch, selected ? LocalizationService.TranslatePhrase("已选择") : string.Empty);
        }
    }

    private void OnColor(object sender, RoutedEventArgs e)
    {
        if (sender is WpfButton { Tag: string color })
        {
            _ink.SetStrokeColor(color);
            RefreshSelectedColor();
        }
    }

    private void OnWidthChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (WidthValueText is not null) WidthValueText.Text = Math.Round(e.NewValue).ToString();
        if (!_initializing) _ink.SetStrokeWidth(e.NewValue);
    }

    private void OnClearModeChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_initializing) return;
        if (ClearModePicker.SelectedItem is not ComboBoxItem item ||
            !Enum.TryParse(item.Tag?.ToString(), out RecordingAnnotationClearMode mode)) return;
        _ink.SetClearMode(mode);
        UpdateClearValueEditor();
    }

    private void UpdateClearValueEditor()
    {
        if (ClearValueBox is null || ClearValueUnit is null) return;
        var policy = _ink.CurrentPolicy;
        var hidden = policy.ClearMode == RecordingAnnotationClearMode.Manual;
        ClearValueBox.Visibility = hidden ? Visibility.Collapsed : Visibility.Visible;
        ClearValueUnit.Visibility = ClearValueBox.Visibility;
        if (hidden) return;
        _initializing = true;
        ClearValueBox.Text = _ink.CurrentClearValue.ToString();
        ClearValueUnit.Text = LocalizationService.TranslatePhrase(policy.ClearMode == RecordingAnnotationClearMode.AfterSeconds ? "秒" : "笔");
        _initializing = false;
    }

    private void OnClearValueChanged(object sender, TextChangedEventArgs e)
    {
        if (!_initializing && int.TryParse(ClearValueBox.Text, out var value)) _ink.SetClearValue(value);
    }

    private void OnUndo(object sender, RoutedEventArgs e) => _ink.UndoLast();
    private void OnClear(object sender, RoutedEventArgs e) => _ink.ClearAnnotations();
    private void OnFadeChanged(object sender, RoutedEventArgs e)
    {
        if (!_initializing) _ink.SetFadeEnabled(FadeCheckBox.IsChecked == true);
    }

    private void RefreshPolicyEditor()
    {
        if (ClearModePicker is null) return;
        _initializing = true;
        var policy = _ink.CurrentPolicy;
        ClearModePicker.SelectedItem = ClearModePicker.Items.Cast<ComboBoxItem>()
            .FirstOrDefault(item => string.Equals(item.Tag?.ToString(), policy.ClearMode.ToString(), StringComparison.OrdinalIgnoreCase));
        _initializing = false;
        UpdateClearValueEditor();
    }

    private void OnClose(object sender, RoutedEventArgs e) => CloseRequested?.Invoke(this, EventArgs.Empty);
}
