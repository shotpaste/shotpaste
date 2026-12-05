using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using ShotPaste.Windows.Interop;
using ShotPaste.Windows.Models;
using ShotPaste.Windows.Services;

namespace ShotPaste.Windows.Views;

public partial class KeystrokeOverlayWindow : Window
{
    private readonly DispatcherTimer _hideTimer = new();
    private System.Drawing.Rectangle _recordingRegion;
    private readonly string _position;

    internal string VisibilityRule { get; }

    public KeystrokeOverlayWindow(System.Drawing.Rectangle recordingRegion)
        : this(recordingRegion, new AppSettings())
    {
    }

    public KeystrokeOverlayWindow(System.Drawing.Rectangle recordingRegion, AppSettings settings)
    {
        InitializeComponent();
        _position = settings.RecordingKeystrokePosition;
        VisibilityRule = settings.RecordingKeystrokeVisibility;
        GestureText.FontSize = Math.Clamp(settings.RecordingKeystrokeFontSize, 10d, 48d);
        _hideTimer.Interval = TimeSpan.FromMilliseconds(Math.Clamp(settings.RecordingKeystrokeDurationMs, 250, 10000));
        UpdateRecordingRegion(recordingRegion);
        SourceInitialized += (_, _) =>
        {
            var handle = new WindowInteropHelper(this).Handle;
            var style = NativeMethods.GetWindowLongPtr(handle, NativeMethods.GwlExStyle).ToInt64();
            NativeMethods.SetWindowLongPtr(handle, NativeMethods.GwlExStyle,
                new IntPtr(style | NativeMethods.WsExTransparent | NativeMethods.WsExNoActivate | NativeMethods.WsExToolWindow));
            ApplyRecordingRegion();
        };
        SizeChanged += (_, _) => ApplyRecordingRegion();
        DpiChanged += (_, _) => Dispatcher.BeginInvoke(ApplyRecordingRegion);
        _hideTimer.Tick += (_, _) =>
        {
            _hideTimer.Stop();
            HideBadge();
        };
    }

    public void UpdateRecordingRegion(System.Drawing.Rectangle recordingRegion)
    {
        _recordingRegion = recordingRegion;
        ApplyRecordingRegion();
    }

    private void ApplyRecordingRegion()
    {
        var transform = (PresentationSource.FromVisual(this) as HwndSource)?
            .CompositionTarget?.TransformFromDevice ?? System.Windows.Media.Matrix.Identity;
        var topLeft = transform.Transform(new System.Windows.Point(_recordingRegion.Left, _recordingRegion.Top));
        var bottomRight = transform.Transform(new System.Windows.Point(_recordingRegion.Right, _recordingRegion.Bottom));
        var regionWidth = Math.Max(0, bottomRight.X - topLeft.X);
        var regionHeight = Math.Max(0, bottomRight.Y - topLeft.Y);
        var width = ActualWidth > 0 ? ActualWidth : Math.Max(MinWidth, 160d);
        var height = ActualHeight > 0 ? ActualHeight : 64d;
        var horizontal = _position.EndsWith("Left", StringComparison.OrdinalIgnoreCase)
            ? 18d
            : _position.EndsWith("Right", StringComparison.OrdinalIgnoreCase)
                ? Math.Max(0, regionWidth - width - 18d)
                : Math.Max(0, (regionWidth - width) / 2d);
        var vertical = _position.StartsWith("Top", StringComparison.OrdinalIgnoreCase)
            ? 18d
            : Math.Max(0, regionHeight - height - 18d);
        Left = topLeft.X + horizontal;
        Top = topLeft.Y + vertical;
    }

    public void ShowGesture(string gesture)
    {
        var handle = new WindowInteropHelper(this).Handle;
        if (handle != IntPtr.Zero)
            NativeMethods.SetWindowPos(
                handle,
                NativeMethods.HwndTopmost,
                0, 0, 0, 0,
                NativeMethods.SwpNoMove |
                NativeMethods.SwpNoSize |
                NativeMethods.SwpNoActivate |
                NativeMethods.SwpShowWindow);
        GestureText.Text = gesture;
        GesturePanel.BeginAnimation(OpacityProperty, null);
        if (AccessibilityPreferences.ReduceMotion)
        {
            GesturePanel.Opacity = 1;
        }
        else
        {
            GesturePanel.BeginAnimation(OpacityProperty, new DoubleAnimation(GesturePanel.Opacity, 1, TimeSpan.FromMilliseconds(110))
            {
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut }
            });
        }
        _ = Dispatcher.BeginInvoke(ApplyRecordingRegion, DispatcherPriority.Loaded);
        _hideTimer.Stop();
        _hideTimer.Start();
    }

    public void ClearGesture()
    {
        _hideTimer.Stop();
        GesturePanel.BeginAnimation(OpacityProperty, null);
        GesturePanel.Opacity = 0;
    }

    private void HideBadge()
    {
        if (AccessibilityPreferences.ReduceMotion)
        {
            GesturePanel.BeginAnimation(OpacityProperty, null);
            GesturePanel.Opacity = 0;
            return;
        }
        GesturePanel.BeginAnimation(OpacityProperty, new DoubleAnimation(GesturePanel.Opacity, 0, TimeSpan.FromMilliseconds(160))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseIn }
        });
    }

    protected override void OnClosed(EventArgs e)
    {
        _hideTimer.Stop();
        base.OnClosed(e);
    }
}
