using System.Windows;
using WpfBrush = System.Windows.Media.Brush;

namespace ShotPaste.Windows.Services;

internal static class AccessibilityPreferences
{
    private static readonly string[] OverrideKeys =
    [
        "WindowBrush", "HistoryHudBrush", "ChromeBrush", "SurfaceBrush", "SurfaceSecondaryBrush", "SurfaceSubtleBrush",
        "ControlBackgroundBrush", "ControlBackgroundHoverBrush", "ControlBackgroundPressedBrush",
        "PopupBackgroundBrush", "WindowBackdropBrush", "TitleBarBrush", "ToastBackgroundBrush",
        "TextBrush", "SecondaryTextBrush", "HudTextBrush", "HudSecondaryTextBrush",
        "BorderBrush", "DividerBrush", "MenuSeparatorBrush", "ControlBorderBrush", "ControlBorderHoverBrush", "PopupBorderBrush",
        "HudBrush", "HudBorderBrush", "HudInputBrush", "HudOverlayBrush", "HudBadgeBrush",
        "HudPreviewBrush", "HudDividerBrush", "HudSwatchBorderBrush",
        "HudHoverBrush", "HudPressedBrush", "HudSelectedBrush", "HudSelectedTextBrush",
        "Pinned.BackgroundBrush", "Pinned.BorderBrush",
        "Pinned.ToolbarBackgroundBrush", "Pinned.ToolbarBorderBrush",
        "AccentBrush", "AccentFillBrush", "AccentHoverBrush", "AccentPressedBrush",
        "AccentSoftBrush", "AccentSubtleBrush", "AccentSoftForegroundBrush",
        "FocusRingBrush", "AccentForegroundBrush", "InnerHighlightBrush",
        "DangerFillBrush", "DangerHoverBrush", "DangerPressedBrush", "DangerSoftBrush",
        "WarningSoftBrush", "SuccessSoftBrush",
        "ScrimDarkBrush", "ScrimBadgeBrush", "ScrimBadgeForegroundBrush", "KeystrokeBadgeBrush",
        "HoverBackgroundBrush", "PressedBackgroundBrush", "CardHoverBrush", "CardHoverBorderBrush"
    ];

    public static bool ReduceMotion => !SystemParameters.ClientAreaAnimation;
    public static bool HighContrast => SystemParameters.HighContrast;

    public static void ApplyHighContrastResources(ResourceDictionary resources)
    {
        foreach (var key in OverrideKeys) resources.Remove(key);
        if (!HighContrast) return;

        Set(resources, System.Windows.SystemColors.WindowBrush,
            "WindowBrush", "HistoryHudBrush", "ChromeBrush", "SurfaceBrush", "SurfaceSecondaryBrush", "SurfaceSubtleBrush",
            "ControlBackgroundBrush", "ControlBackgroundHoverBrush", "ControlBackgroundPressedBrush",
            "PopupBackgroundBrush", "WindowBackdropBrush", "TitleBarBrush", "ToastBackgroundBrush", "HudBrush", "HudInputBrush", "HudOverlayBrush", "HudBadgeBrush",
            "HudPreviewBrush", "HudHoverBrush", "HudPressedBrush",
            "Pinned.BackgroundBrush", "Pinned.ToolbarBackgroundBrush", "CardHoverBrush",
            "DangerSoftBrush", "WarningSoftBrush", "SuccessSoftBrush", "AccentSubtleBrush", "ScrimBadgeBrush", "KeystrokeBadgeBrush");
        Set(resources, System.Windows.SystemColors.WindowTextBrush,
            "TextBrush", "SecondaryTextBrush", "HudTextBrush", "HudSecondaryTextBrush", "ScrimBadgeForegroundBrush");
        Set(resources, System.Windows.SystemColors.ActiveBorderBrush,
            "BorderBrush", "DividerBrush", "MenuSeparatorBrush", "ControlBorderBrush", "ControlBorderHoverBrush", "PopupBorderBrush",
            "HudBorderBrush", "HudDividerBrush", "HudSwatchBorderBrush",
            "Pinned.BorderBrush", "Pinned.ToolbarBorderBrush", "CardHoverBorderBrush");
        Set(resources, System.Windows.SystemColors.HighlightBrush,
            "AccentBrush", "AccentFillBrush", "AccentHoverBrush", "AccentPressedBrush", "AccentSoftBrush", "FocusRingBrush",
            "HudSelectedBrush", "DangerFillBrush", "DangerHoverBrush", "DangerPressedBrush");
        Set(resources, System.Windows.SystemColors.HighlightTextBrush,
            "AccentForegroundBrush", "HudSelectedTextBrush", "AccentSoftForegroundBrush");
        Set(resources, System.Windows.Media.Brushes.Transparent,
            "HoverBackgroundBrush", "PressedBackgroundBrush", "InnerHighlightBrush", "ScrimDarkBrush");
    }

    private static void Set(ResourceDictionary resources, WpfBrush brush, params string[] keys)
    {
        foreach (var key in keys) resources[key] = brush;
    }
}
