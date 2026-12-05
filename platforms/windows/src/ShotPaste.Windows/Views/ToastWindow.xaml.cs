using System.Windows;
using System.Windows.Automation.Peers;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using System.Windows.Threading;
using ShotPaste.Windows.Interop;
using ShotPaste.Windows.Services;
using Forms = System.Windows.Forms;

namespace ShotPaste.Windows.Views;

public partial class ToastWindow : Window
{
    private readonly DispatcherTimer _dismissTimer = new();
    private bool _dismissing;
    private int _presentationToken;

    public ToastWindow()
    {
        InitializeComponent();
        WindowAppearanceService.Attach(this, WindowBackdropKind.Acrylic);
        _dismissTimer.Tick += (_, _) => Dismiss();
        SourceInitialized += (_, _) =>
        {
            var handle = new WindowInteropHelper(this).Handle;
            var style = NativeMethods.GetWindowLongPtr(handle, NativeMethods.GwlExStyle).ToInt64();
            NativeMethods.SetWindowLongPtr(handle, NativeMethods.GwlExStyle,
                new IntPtr(style | NativeMethods.WsExTransparent | NativeMethods.WsExNoActivate | NativeMethods.WsExToolWindow));
        };
        Closed += (_, _) => _dismissTimer.Stop();
    }

    public void Present(string title, string message, ToastKind kind, TimeSpan duration)
    {
        var wasVisible = IsVisible && !_dismissing;
        var token = ++_presentationToken;
        _dismissing = false;
        TitleText.Text = title;
        MessageText.Text = message;
        MessageText.Visibility = string.IsNullOrWhiteSpace(message) || string.Equals(title, message, StringComparison.Ordinal)
            ? Visibility.Collapsed
            : Visibility.Visible;
        var (iconKey, backgroundKey, accentKey) = kind switch
        {
            ToastKind.Success => ("Icon.CheckCircle", "SuccessSoftBrush", "SuccessBrush"),
            ToastKind.Warning => ("Icon.Warning", "WarningSoftBrush", "WarningBrush"),
            ToastKind.Error => ("Icon.Error", "DangerSoftBrush", "DangerBrush"),
            _ => ("Icon.Info", "AccentSubtleBrush", "AccentBrush")
        };
        IconPath.Data = (Geometry)FindResource(iconKey);
        IconPath.SetResourceReference(Shape.StrokeProperty, accentKey);
        IconBackground.SetResourceReference(System.Windows.Controls.Border.BackgroundProperty, backgroundKey);
        IconBackground.SetResourceReference(System.Windows.Controls.Border.BorderBrushProperty, accentKey);

        BeginAnimation(OpacityProperty, null);
        ToastScale.BeginAnimation(ScaleTransform.ScaleXProperty, null);
        ToastScale.BeginAnimation(ScaleTransform.ScaleYProperty, null);

        if (!IsVisible) Show();
        UpdateLayout();
        PositionOnPointerScreen();

        if (AccessibilityPreferences.ReduceMotion || wasVisible)
        {
            Opacity = 1;
            ToastScale.ScaleX = ToastScale.ScaleY = 1;
        }
        else
        {
            Opacity = 0;
            ToastScale.ScaleX = ToastScale.ScaleY = 0.96;
            BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(150)));
            var easing = new CubicEase { EasingMode = EasingMode.EaseOut };
            ToastScale.BeginAnimation(ScaleTransform.ScaleXProperty, new DoubleAnimation(0.96, 1, TimeSpan.FromMilliseconds(220)) { EasingFunction = easing });
            ToastScale.BeginAnimation(ScaleTransform.ScaleYProperty, new DoubleAnimation(0.96, 1, TimeSpan.FromMilliseconds(220)) { EasingFunction = easing });
        }

        _ = Dispatcher.BeginInvoke(() =>
        {
            if (_presentationToken != token || !IsVisible) return;
            var peer = FrameworkElementAutomationPeer.FromElement(ToastChrome) ??
                       new FrameworkElementAutomationPeer(ToastChrome);
            peer.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
        }, DispatcherPriority.ContextIdle);

        _dismissTimer.Stop();
        _dismissTimer.Interval = duration < TimeSpan.FromMilliseconds(800) ? TimeSpan.FromMilliseconds(800) : duration;
        _dismissTimer.Start();
    }

    public void Dismiss()
    {
        if (_dismissing || !IsVisible) return;
        _dismissing = true;
        var token = _presentationToken;
        _dismissTimer.Stop();
        if (AccessibilityPreferences.ReduceMotion)
        {
            Close();
            return;
        }
        var fade = new DoubleAnimation(Opacity, 0, TimeSpan.FromMilliseconds(160));
        fade.Completed += (_, _) =>
        {
            if (_presentationToken == token && _dismissing) Close();
        };
        BeginAnimation(OpacityProperty, fade);
    }

    private void PositionOnPointerScreen()
    {
        var screen = Forms.Screen.FromPoint(Forms.Cursor.Position).WorkingArea;
        var transform = (PresentationSource.FromVisual(this) as HwndSource)?
            .CompositionTarget?.TransformFromDevice;
        Rect area;
        if (transform is { } toDip)
        {
            var topLeft = toDip.Transform(new System.Windows.Point(screen.Left, screen.Top));
            var bottomRight = toDip.Transform(new System.Windows.Point(screen.Right, screen.Bottom));
            area = new Rect(topLeft, bottomRight);
        }
        else
        {
            area = WindowAppearanceService.WorkingAreaInDips(this);
        }
        Left = Math.Clamp(area.Left + (area.Width - ActualWidth) / 2d, area.Left + 12, Math.Max(area.Left + 12, area.Right - ActualWidth - 12));
        Top = area.Top + 28d;
    }
}
