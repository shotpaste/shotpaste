using System.Globalization;
using System.Text.RegularExpressions;
using System.Xml.Linq;

namespace ShotPaste.Windows.Tests;

public sealed class UiDesignSystemTests
{
    [Fact]
    public void App_MergesCompleteDesignSystemDictionaries()
    {
        var app = File.ReadAllText(FindRepositoryFile(
            "platforms", "windows", "src", "ShotPaste.Windows", "App.xaml"));
        foreach (var resource in new[]
                 {
                     "Resources/DesignTokens.xaml",
                     "Resources/Themes/Colors.Light.xaml",
                     "Resources/Icons.xaml",
                     "Resources/Controls/TextBox.xaml",
                     "Resources/Controls/RadioButton.xaml",
                     "Resources/Controls/Slider.xaml",
                     "Resources/Controls/ScrollBar.xaml",
                     "Resources/Controls/Menu.xaml",
                     "Resources/Controls/Tabs.xaml"
                 })
            Assert.Contains(resource, app, StringComparison.Ordinal);
    }

    [Fact]
    public void Views_DoNotReintroduceHardcodedHexColorsOrNumericCornerRadii()
    {
        var views = Directory.EnumerateFiles(FindRepositoryFile(
                "platforms", "windows", "src", "ShotPaste.Windows", "Views"), "*.xaml")
            .Select(path => (Path: path, Source: File.ReadAllText(path)))
            .ToArray();

        var colorOffenders = views.Where(file => Regex.IsMatch(file.Source, "#[0-9A-Fa-f]{6,8}"))
            .Select(file => Path.GetFileName(file.Path)).ToArray();
        var radiusOffenders = views.Where(file => Regex.IsMatch(file.Source, "CornerRadius=\"[0-9]"))
            .Select(file => Path.GetFileName(file.Path)).ToArray();

        Assert.Empty(colorOffenders);
        Assert.Empty(radiusOffenders);
    }

    [Fact]
    public void ProductUi_UsesVectorIconsAndCustomNotifications()
    {
        var sourceRoot = FindRepositoryFile("platforms", "windows", "src", "ShotPaste.Windows");
        var viewSource = string.Join('\n', Directory.EnumerateFiles(Path.Combine(sourceRoot, "Views"), "*.xaml")
            .Select(File.ReadAllText));
        var forbiddenStandaloneGlyph = new Regex(
            "(?:Content|Header|Text)=\"(?:⚙|▣|◷|⌨|↕|☷|▦|◉|⬡|↗|↱|↰|↷|↶|➤|⇢|▶|●|╱|✦|⠇|▒|▰|▧|⚑|⌛|⌕|×|Ⅱ)\"",
            RegexOptions.CultureInvariant);
        Assert.DoesNotMatch(forbiddenStandaloneGlyph, viewSource);

        var tray = File.ReadAllText(Path.Combine(sourceRoot, "Services", "TrayIconService.cs"));
        var dialogs = File.ReadAllText(Path.Combine(sourceRoot, "Services", "LocalizedDialogService.cs"));
        Assert.DoesNotContain("ContextMenuStrip", tray, StringComparison.Ordinal);
        Assert.DoesNotContain("ShowBalloonTip", tray, StringComparison.Ordinal);
        Assert.Contains("ToastService.Show", tray, StringComparison.Ordinal);
        Assert.DoesNotContain("MessageBox.Show", dialogs, StringComparison.Ordinal);
        Assert.Contains("ShotPasteDialogWindow", dialogs, StringComparison.Ordinal);
    }

    [Fact]
    public void WindowAppearance_UsesNativeCornersAndBackdropsWithFallback()
    {
        var source = File.ReadAllText(FindRepositoryFile(
            "platforms", "windows", "src", "ShotPaste.Windows", "Services", "WindowAppearanceService.cs"));
        Assert.Contains("DwmaWindowCornerPreference = 33", source, StringComparison.Ordinal);
        Assert.Contains("DwmaSystemBackdropType = 38", source, StringComparison.Ordinal);
        Assert.Contains("OperatingSystem.IsWindowsVersionAtLeast(10, 0, 22621)", source, StringComparison.Ordinal);
        Assert.Contains("window.AllowsTransparency = true", source, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("Colors.Light.xaml")]
    [InlineData("Colors.Dark.xaml")]
    public void ThemeTextColors_MeetWcagAaContrast(string themeFile)
    {
        var document = XDocument.Load(FindRepositoryFile(
            "platforms", "windows", "src", "ShotPaste.Windows", "Resources", "Themes", themeFile));
        var colors = document.Root!.Elements()
            .Where(element => element.Name.LocalName == "Color")
            .ToDictionary(
                element => element.Attributes().Single(attribute => attribute.Name.LocalName == "Key").Value,
                element => ParseRgb(element.Value));
        foreach (var (foreground, background) in new[]
                 {
                     ("TextColor", "WindowColor"),
                     ("TextColor", "SurfaceColor"),
                     ("SecondaryTextColor", "SurfaceColor"),
                     ("SecondaryTextColor", "SurfaceSecondaryColor")
                 })
        {
            var ratio = Contrast(colors[foreground], colors[background]);
            Assert.True(ratio >= 4.5,
                $"{themeFile}: {foreground} on {background} has {ratio:0.00}:1 contrast; expected at least 4.50:1.");
        }
    }

    [Theory]
    [InlineData("Colors.Light.xaml")]
    [InlineData("Colors.Dark.xaml")]
    public void OcrResultCard_UsesReadableHudTextSurface(string themeFile)
    {
        var brushes = ReadEffectiveBrushes(themeFile);
        var inputSurface = Composite(brushes["HudInputBrush"], brushes["HudBrush"]);
        var ratio = Contrast(brushes["HudTextBrush"].Rgb, inputSurface);
        Assert.True(ratio >= 4.5,
            $"HudTextBrush on HudInputBrush has {ratio:0.00}:1 contrast; expected at least 4.50:1.");

        var view = File.ReadAllText(FindRepositoryFile(
            "platforms", "windows", "src", "ShotPaste.Windows", "Views", "OcrResultWindow.xaml"));
        Assert.Contains("AutomationProperties.AutomationId=\"OcrResultText\"", view, StringComparison.Ordinal);
        Assert.Contains("Background=\"{DynamicResource HudInputBrush}\"", view, StringComparison.Ordinal);
        Assert.Contains("Foreground=\"{DynamicResource HudTextBrush}\"", view, StringComparison.Ordinal);
        Assert.DoesNotContain("<TextBox Grid.Row=\"1\"", view, StringComparison.Ordinal);
    }

    [Fact]
    public void QuickAccessPreview_TracksAsynchronouslyDecodedThumbnail()
    {
        var sourceRoot = FindRepositoryFile("platforms", "windows", "src", "ShotPaste.Windows");
        var view = File.ReadAllText(Path.Combine(sourceRoot, "Views", "QuickAccessWindow.xaml"));
        var code = File.ReadAllText(Path.Combine(sourceRoot, "Views", "QuickAccessWindow.xaml.cs"));

        Assert.Contains("Source=\"{Binding PreviewSource}\"", view, StringComparison.Ordinal);
        Assert.Contains("DataTrigger Binding=\"{Binding PreviewSource}\" Value=\"{x:Null}\"", view,
            StringComparison.Ordinal);
        Assert.Contains("AutomationProperties.AutomationId=\"QuickAccessTextPreview\"", view,
            StringComparison.Ordinal);
        Assert.DoesNotContain("Preview.Source = preview", code, StringComparison.Ordinal);
    }

    [Fact]
    public void QuickAccessCard_MatchesMacGeometryCountdownAndGestureFeedback()
    {
        var sourceRoot = FindRepositoryFile("platforms", "windows", "src", "ShotPaste.Windows");
        var view = File.ReadAllText(Path.Combine(sourceRoot, "Views", "QuickAccessWindow.xaml"));
        var code = File.ReadAllText(Path.Combine(sourceRoot, "Views", "QuickAccessWindow.xaml.cs"));

        Assert.Contains("Width=\"180\" Height=\"112\"", view, StringComparison.Ordinal);
        Assert.Contains("x:Name=\"CountdownProgress\"", view, StringComparison.Ordinal);
        Assert.Contains("MouseDoubleClick=\"OnWindowMouseDoubleClick\"", view, StringComparison.Ordinal);
        Assert.Contains("x:Name=\"CardSwipeRotate\"", view, StringComparison.Ordinal);
        Assert.Contains("SystemParameters.MinimumHorizontalDragDistance", code, StringComparison.Ordinal);
        Assert.Contains("ExecuteConfiguredActionAsync(\"SaveOrOpen\")", code, StringComparison.Ordinal);
        Assert.Contains("CompleteSwipeAsync", code, StringComparison.Ordinal);
        Assert.Contains("Width + 50d", code, StringComparison.Ordinal);
        Assert.Contains("TimeSpan.FromMilliseconds(400)", code, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("Colors.Light.xaml")]
    [InlineData("Colors.Dark.xaml")]
    public void PinnedImageToolbar_RemainsReadableOverLightAndDarkScreenshots(string themeFile)
    {
        var sourceRoot = FindRepositoryFile("platforms", "windows", "src", "ShotPaste.Windows");
        var brushes = ReadEffectiveBrushes(themeFile);
        foreach (var screenshot in new[] { (1d, 1d, 1d), (0d, 0d, 0d) })
        {
            var toolbarSurface = Composite(brushes["Pinned.ToolbarBackgroundBrush"], (1d, screenshot));
            var ratio = Contrast(brushes["HudTextBrush"].Rgb, toolbarSurface);
            Assert.True(ratio >= 4.5,
                $"{themeFile}: pinned toolbar text over a screenshot has {ratio:0.00}:1 contrast; expected at least 4.50:1.");
        }

        var view = File.ReadAllText(Path.Combine(sourceRoot, "Views", "PinnedImageWindow.xaml"));
        Assert.Contains("AutomationProperties.AutomationId=\"PinnedToolbarChrome\"", view,
            StringComparison.Ordinal);
        Assert.Contains("Background=\"{DynamicResource Pinned.ToolbarBackgroundBrush}\"", view,
            StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("Colors.Light.xaml")]
    [InlineData("Colors.Dark.xaml")]
    public void FloatingControlsAndAccentStates_MeetWcagAaContrast(string themeFile)
    {
        var brushes = ReadEffectiveBrushes(themeFile);
        foreach (var (foreground, background) in new[]
                 {
                     ("HudTextBrush", "HudBrush"),
                     ("HudSecondaryTextBrush", "HudBrush"),
                     ("HudTextBrush", "HudInputBrush"),
                     ("HudSecondaryTextBrush", "HudInputBrush"),
                     ("HudSelectedTextBrush", "HudSelectedBrush"),
                     ("AccentForegroundBrush", "AccentFillBrush"),
                     ("AccentForegroundBrush", "AccentHoverBrush"),
                     ("AccentForegroundBrush", "AccentPressedBrush"),
                     ("AccentSoftForegroundBrush", "AccentSoftBrush"),
                     ("AccentForegroundBrush", "DangerFillBrush"),
                     ("AccentForegroundBrush", "DangerHoverBrush"),
                     ("AccentForegroundBrush", "DangerPressedBrush"),
                     ("ScrimBadgeForegroundBrush", "ScrimBadgeBrush"),
                     ("ScrimBadgeForegroundBrush", "KeystrokeBadgeBrush")
                 })
        {
            var surface = Composite(brushes[background], brushes["WindowBrush"]);
            var ratio = Contrast(brushes[foreground].Rgb, surface);
            Assert.True(ratio >= 4.5,
                $"{themeFile}: {foreground} on {background} has {ratio:0.00}:1 contrast; expected at least 4.50:1.");
        }
    }

    [Fact]
    public void AccessibilityPreferences_UseSystemContrastAndReduceMotionSignals()
    {
        var sourceRoot = FindRepositoryFile("platforms", "windows", "src", "ShotPaste.Windows");
        var preferences = File.ReadAllText(Path.Combine(sourceRoot, "Services", "AccessibilityPreferences.cs"));
        Assert.Contains("SystemParameters.HighContrast", preferences, StringComparison.Ordinal);
        Assert.Contains("SystemParameters.ClientAreaAnimation", preferences, StringComparison.Ordinal);
        Assert.Contains("SystemColors.WindowTextBrush", preferences, StringComparison.Ordinal);
        Assert.Contains("SystemColors.HighlightTextBrush", preferences, StringComparison.Ordinal);

        foreach (var view in new[]
                 {
                     "RecordingToolbarWindow.xaml.cs", "MouseClickOverlayWindow.xaml.cs", "QuickAccessWindow.xaml.cs",
                     "PinnedImageWindow.xaml.cs", "SettingsWindow.xaml.cs", "ToastWindow.xaml.cs"
                 })
            Assert.Contains("ReduceMotion", File.ReadAllText(Path.Combine(sourceRoot, "Views", view)),
                StringComparison.Ordinal);
    }

    [Fact]
    public void WindowsUiOverhaul_ProvidesDarkSafeControlsChromeAndFocusGuards()
    {
        var sourceRoot = FindRepositoryFile("platforms", "windows", "src", "ShotPaste.Windows");

        var textBoxStyles = File.ReadAllText(Path.Combine(sourceRoot, "Resources", "Controls", "TextBox.xaml"));
        Assert.Contains("ShotPastePasswordBox", textBoxStyles, StringComparison.Ordinal);
        Assert.Contains("BorderlessSearchTextBox", textBoxStyles, StringComparison.Ordinal);

        var tabStyles = File.ReadAllText(Path.Combine(sourceRoot, "Resources", "Controls", "Tabs.xaml"));
        Assert.Contains("ShotPasteTabControl", tabStyles, StringComparison.Ordinal);
        Assert.Contains("Settings.SidebarWidth", tabStyles, StringComparison.Ordinal);

        var commonStyles = File.ReadAllText(Path.Combine(sourceRoot, "Resources", "Controls", "Common.xaml"));
        Assert.Contains("ToolbarVerticalSeparator", commonStyles, StringComparison.Ordinal);
        Assert.Contains("KeyCapBadge", commonStyles, StringComparison.Ordinal);
        Assert.Contains("CalloutBannerInfo", commonStyles, StringComparison.Ordinal);

        var toastCode = File.ReadAllText(Path.Combine(sourceRoot, "Views", "ToastWindow.xaml.cs"));
        Assert.Contains("_presentationToken", toastCode, StringComparison.Ordinal);
        Assert.Contains("WsExTransparent", toastCode, StringComparison.Ordinal);

        var transcriptionWindow = File.ReadAllText(Path.Combine(sourceRoot, "Views", "TranscriptionResultsWindow.cs"));
        Assert.Contains("WindowTitleBar", transcriptionWindow, StringComparison.Ordinal);

        var mainView = File.ReadAllText(Path.Combine(sourceRoot, "Views", "MainWindow.xaml"));
        var mainCode = File.ReadAllText(Path.Combine(sourceRoot, "Views", "MainWindow.xaml.cs"));
        Assert.Contains("BorderlessSearchTextBox", mainView, StringComparison.Ordinal);
        Assert.Contains("SearchBox.IsKeyboardFocusWithin", mainCode, StringComparison.Ordinal);

        var pinnedCode = File.ReadAllText(Path.Combine(sourceRoot, "Views", "PinnedImageWindow.xaml.cs"));
        Assert.Contains("SyncZoomLabel", pinnedCode, StringComparison.Ordinal);

        var trayCode = File.ReadAllText(Path.Combine(sourceRoot, "Services", "TrayIconService.cs"));
        Assert.Contains("NativeMethods.DestroyIcon", trayCode, StringComparison.Ordinal);
    }

    private static Dictionary<string, (double Alpha, (double R, double G, double B) Rgb)> ReadEffectiveBrushes(string themeFile)
    {
        var resources = FindRepositoryFile("platforms", "windows", "src", "ShotPaste.Windows", "Resources");
        var documents = new[]
        {
            XDocument.Load(Path.Combine(resources, "DesignTokens.xaml")),
            XDocument.Load(Path.Combine(resources, "Themes", themeFile))
        };
        static string Key(XElement element) => element.Attributes().Single(attribute => attribute.Name.LocalName == "Key").Value;
        var colors = documents.SelectMany(document => document.Root!.Elements())
            .Where(element => element.Name.LocalName == "Color")
            .GroupBy(Key)
            .ToDictionary(group => group.Key, group => ParseArgb(group.Last().Value));
        var brushes = new Dictionary<string, (double Alpha, (double R, double G, double B) Rgb)>();
        foreach (var brush in documents.SelectMany(document => document.Root!.Elements())
                     .Where(element => element.Name.LocalName == "SolidColorBrush"))
        {
            var colorValue = brush.Attribute("Color")!.Value;
            var color = colorValue.StartsWith('#')
                ? ParseArgb(colorValue)
                : colors[Regex.Match(colorValue, @"^\{(?:Static|Dynamic)Resource ([^}]+)\}$").Groups[1].Value];
            var opacity = brush.Attribute("Opacity") is { } attribute
                ? double.Parse(attribute.Value, CultureInfo.InvariantCulture)
                : 1d;
            brushes[Key(brush)] = (color.Alpha * opacity, color.Rgb);
        }
        return brushes;
    }

    private static (double R, double G, double B) ParseRgb(string value)
    {
        var hex = value.Trim().TrimStart('#');
        if (hex.Length == 8) hex = hex[2..];
        Assert.Equal(6, hex.Length);
        return (Convert.ToInt32(hex[..2], 16) / 255d,
            Convert.ToInt32(hex.Substring(2, 2), 16) / 255d,
            Convert.ToInt32(hex.Substring(4, 2), 16) / 255d);
    }

    private static (double Alpha, (double R, double G, double B) Rgb) ParseArgb(string value)
    {
        var hex = value.Trim().TrimStart('#');
        Assert.True(hex.Length is 6 or 8);
        var alpha = hex.Length == 8 ? Convert.ToInt32(hex[..2], 16) / 255d : 1d;
        var rgb = ParseRgb(hex.Length == 8 ? hex[2..] : hex);
        return (alpha, rgb);
    }

    private static (double R, double G, double B) Composite(
        (double Alpha, (double R, double G, double B) Rgb) foreground,
        (double Alpha, (double R, double G, double B) Rgb) background)
    {
        var alpha = foreground.Alpha;
        return (
            foreground.Rgb.R * alpha + background.Rgb.R * (1 - alpha),
            foreground.Rgb.G * alpha + background.Rgb.G * (1 - alpha),
            foreground.Rgb.B * alpha + background.Rgb.B * (1 - alpha));
    }

    private static double Contrast((double R, double G, double B) first, (double R, double G, double B) second)
    {
        static double Luminance((double R, double G, double B) color)
        {
            static double Linear(double component) => component <= 0.04045
                ? component / 12.92
                : Math.Pow((component + 0.055) / 1.055, 2.4);
            return 0.2126 * Linear(color.R) + 0.7152 * Linear(color.G) + 0.0722 * Linear(color.B);
        }
        var one = Luminance(first);
        var two = Luminance(second);
        return (Math.Max(one, two) + 0.05) / (Math.Min(one, two) + 0.05);
    }

    private static string FindRepositoryFile(params string[] relativeParts)
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null &&
               !Directory.Exists(Path.Combine(directory.FullName, ".git")) &&
               !File.Exists(Path.Combine(directory.FullName, ".git")))
            directory = directory.Parent;
        Assert.NotNull(directory);
        return Path.Combine([directory!.FullName, .. relativeParts]);
    }
}
