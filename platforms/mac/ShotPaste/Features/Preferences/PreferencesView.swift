//
//  PreferencesView.swift
//  ShotPaste
//
//  Modern macOS sidebar + detail preferences window with unified ShotPaste styling.
//

import AppKit
import SwiftUI

struct PreferencesView: View {
  @ObservedObject private var themeManager = ThemeManager.shared
  @ObservedObject private var navigationState = PreferencesNavigationState.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private static let primaryTabs: [PreferencesTab] = [.general, .capture, .quickAccess, .history]
  private static let workflowTabs: [PreferencesTab] = [.agent, .shortcuts]
  private static let systemTabs: [PreferencesTab] = [.permissions, .advanced]

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(width: 1)
      detailContainer
    }
    .font(ShotPasteTypography.body)
    .foregroundStyle(ShotPastePalette.text)
    .tint(ShotPastePalette.action)
    .scrollContentBackground(.hidden)
    .background(ShotPastePalette.window)
    .background(PreferencesWindowAppearanceBridge(appearance: themeManager.nsAppearance))
    .frame(
      minWidth: 780,
      idealWidth: 880,
      maxWidth: 1080,
      minHeight: 560,
      idealHeight: 650,
      maxHeight: 820
    )
  }

  // MARK: - Sidebar

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      brandHeader
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 14)

      ScrollView(.vertical, showsIndicators: false) {
        VStack(alignment: .leading, spacing: 14) {
          sidebarGroup(Self.primaryTabs)

          Divider()
            .padding(.horizontal, 10)
            .opacity(0.6)

          sidebarGroup(Self.workflowTabs)

          Divider()
            .padding(.horizontal, 10)
            .opacity(0.6)

          sidebarGroup(Self.systemTabs)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 16)
      }

      Spacer(minLength: 0)

      sidebarFooter
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
    .frame(width: 212)
    .background(ShotPastePalette.chrome)
  }

  private var brandHeader: some View {
    HStack(spacing: 10) {
      Image(nsImage: appIcon)
        .resizable()
        .interpolation(.high)
        .frame(width: 30, height: 30)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .shadow(color: ShotPastePalette.contactShadow, radius: 2, y: 1)

      VStack(alignment: .leading, spacing: 1) {
        Text(AppVariant.current.displayName)
          .font(ShotPasteTypography.headline)
          .foregroundStyle(ShotPastePalette.text)
          .lineLimit(1)

        if let versionString {
          Text(verbatim: "v\(versionString)")
            .font(ShotPasteTypography.monoSmall)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 0)
    }
  }

  private func sidebarGroup(_ tabs: [PreferencesTab]) -> some View {
    VStack(spacing: 3) {
      ForEach(tabs, id: \.self) { tab in
        PreferencesSidebarItem(
          tab: tab,
          isSelected: navigationState.selectedTab == tab,
          action: {
            withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
              navigationState.selectedTab = tab
            }
          }
        )
      }
    }
  }

  private var sidebarFooter: some View {
    HStack(spacing: 6) {
      Circle()
        .fill(ShotPastePalette.accent.opacity(0.7))
        .frame(width: 6, height: 6)
      Text(L10n.Common.preferences)
        .font(ShotPasteTypography.footnote)
        .foregroundStyle(ShotPastePalette.secondaryText)
      Spacer()
      Text(verbatim: "⌘1–8")
        .font(ShotPasteTypography.monoSmall)
        .foregroundStyle(ShotPastePalette.secondaryText.opacity(0.8))
    }
  }

  // MARK: - Detail Pane

  private var detailContainer: some View {
    VStack(spacing: 0) {
      detailHeader
      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(height: 1)
      detailContent
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(ShotPastePalette.window)
  }

  private var detailHeader: some View {
    HStack(spacing: 10) {
      Image(systemName: navigationState.selectedTab.iconName)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(ShotPastePalette.accent)
        .frame(width: 28, height: 28)
        .background(
          ShotPastePalette.accentSubtle,
          in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        )

      Text(navigationState.selectedTab.title)
        .font(ShotPasteTypography.title)
        .foregroundStyle(ShotPastePalette.text)

      Spacer()
    }
    .padding(.horizontal, 22)
    .padding(.vertical, 13)
    .background(ShotPastePalette.chrome.opacity(0.7))
  }

  @ViewBuilder
  private var detailContent: some View {
    switch navigationState.selectedTab {
    case .general:
      GeneralSettingsView()
    case .capture:
      CaptureSettingsView()
    case .quickAccess:
      QuickAccessSettingsView()
    case .history:
      HistorySettingsView()
    case .agent:
      AgentSettingsView()
    case .shortcuts:
      ShortcutsSettingsView()
    case .permissions:
      PermissionsSettingsView()
    case .advanced:
      AdvancedSettingsView()
    }
  }

  private var appIcon: NSImage {
    NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
  }

  private var versionString: String? {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
  }
}

// MARK: - Sidebar Item

private struct PreferencesSidebarItem: View {
  let tab: PreferencesTab
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(systemName: tab.iconName)
          .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
          .foregroundStyle(isSelected ? Color.white : ShotPastePalette.secondaryText)
          .frame(width: 22, height: 22)

        Text(tab.title)
          .font(isSelected ? ShotPasteTypography.selected : ShotPasteTypography.label)
          .foregroundStyle(isSelected ? Color.white : ShotPastePalette.text)
          .lineLimit(1)
          .truncationMode(.tail)

        Spacer(minLength: 4)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .background(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .fill(backgroundColor)
      )
      .contentShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
    }
    .buttonStyle(.plain)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isSelected)
    .onHover { isHovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier("preferences-sidebar-\(tab.accessibilitySuffix)")
  }

  private var backgroundColor: Color {
    if isSelected {
      return ShotPastePalette.action
    }
    return isHovering ? ShotPastePalette.hover : .clear
  }
}

// MARK: - Window Appearance Bridge

private struct PreferencesWindowAppearanceBridge: NSViewRepresentable {
  let appearance: NSAppearance?

  func makeNSView(context _: Context) -> NSView {
    let view = NSView()
    DispatchQueue.main.async {
      applyAppearance(to: view.window)
    }
    return view
  }

  func updateNSView(_ nsView: NSView, context _: Context) {
    DispatchQueue.main.async {
      applyAppearance(to: nsView.window)
    }
  }

  private func applyAppearance(to window: NSWindow?) {
    guard let window else { return }
    if window.appearance != appearance {
      window.appearance = appearance
    }
    window.backgroundColor = ShotPastePalette.nsWindow
  }
}

// MARK: - Tab Presentation Metadata

private extension PreferencesTab {
  var title: String {
    switch self {
    case .general: L10n.Preferences.generalTab
    case .capture: L10n.Preferences.captureTab
    case .quickAccess: L10n.Preferences.quickAccessTab
    case .history: L10n.Preferences.historyTab
    case .agent: L10n.Agent.tabTitle
    case .shortcuts: L10n.Preferences.shortcutsTab
    case .permissions: L10n.Preferences.permissionsTab
    case .advanced: L10n.Preferences.advancedTab
    }
  }

  var iconName: String {
    switch self {
    case .general: "gearshape.fill"
    case .capture: "camera.fill"
    case .quickAccess: "square.stack.fill"
    case .history: "clock.arrow.circlepath"
    case .agent: "sparkles"
    case .shortcuts: "keyboard.fill"
    case .permissions: "lock.shield.fill"
    case .advanced: "slider.horizontal.3"
    }
  }

  var accessibilitySuffix: String {
    switch self {
    case .general: "general"
    case .capture: "capture"
    case .quickAccess: "quick-access"
    case .history: "history"
    case .agent: "agent"
    case .shortcuts: "shortcuts"
    case .permissions: "permissions"
    case .advanced: "advanced"
    }
  }
}

#Preview {
  PreferencesView()
}
