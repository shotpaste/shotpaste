//
//  PreferencesGeneralSettingsView.swift
//  ShotPaste
//
//  General preferences tab with startup, appearance, storage, updates, and help
//

import AppKit
import SwiftUI

struct GeneralSettingsView: View {
  @AppStorage(PreferencesKeys.playSounds) private var playSounds = true
  @AppStorage(PreferencesKeys.urlSchemeEnabled) private var urlSchemeEnabled = true
  @AppStorage(PreferencesKeys.mcpServerEnabled) private var mcpServerEnabled = false
  @AppStorage(PreferencesKeys.showMenuBarIcon) private var showMenuBarIcon = true
  @AppStorage(PreferencesKeys.exportLocation) private var exportLocation = ""
  @AppStorage(PreferencesKeys.checkForUpdatesAutomatically) private var checkForUpdatesAutomatically = true
  @ObservedObject private var themeManager = ThemeManager.shared
  @ObservedObject private var updateManager = AppUpdateManager.shared
  @ObservedObject private var mcpServer = ShotPasteMCPServer.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var startAtLogin = LoginItemManager.isEnabled
  @State private var isSynchronizingLoginItemState = false
  private let fileAccessManager = SandboxFileAccessManager.shared

  var body: some View {
    Form {
      Section(L10n.PreferencesGeneral.startupSection) {
        SettingRow(
          icon: "power.circle",
          title: L10n.PreferencesGeneral.startAtLoginTitle,
          description: L10n.PreferencesGeneral.startAtLoginDescription
        ) {
          Toggle("", isOn: $startAtLogin)
            .labelsHidden()
            .accessibilityLabel(L10n.PreferencesGeneral.startAtLoginTitle)
            .onChange(of: startAtLogin) { newValue in
              updateLoginItem(requestedEnabled: newValue)
            }
        }

        SettingRow(
          icon: "speaker.wave.2",
          title: L10n.PreferencesGeneral.playSoundsTitle,
          description: L10n.PreferencesGeneral.playSoundsDescription
        ) {
          Toggle("", isOn: $playSounds)
            .labelsHidden()
            .accessibilityLabel(L10n.PreferencesGeneral.playSoundsTitle)
        }

        SettingRow(
          icon: "menubar.rectangle",
          title: L10n.PreferencesGeneral.menuBarIconTitle,
          description: L10n.PreferencesGeneral.menuBarIconDescription
        ) {
          Toggle("", isOn: $showMenuBarIcon)
            .labelsHidden()
            .accessibilityLabel(L10n.PreferencesGeneral.menuBarIconTitle)
            .onChange(of: showMenuBarIcon) { newValue in
              AppStatusBarController.shared.setMenuBarIconVisible(newValue)
            }
        }
      }

      Section(L10n.PreferencesGeneral.appearanceSection) {
        PreferencesLanguageSettingRow()

        SettingRow(
          icon: "circle.lefthalf.filled",
          title: L10n.PreferencesGeneral.themeTitle,
          description: L10n.PreferencesGeneral.themeDescription
        ) {
          AppearanceModePicker(selection: $themeManager.preferredAppearance)
        }
      }

      Section(L10n.PreferencesGeneral.storageSection) {
        SettingRow(
          icon: "folder.fill",
          title: L10n.PreferencesGeneral.saveLocationTitle,
          description: exportLocationDisplay
        ) {
          HStack(spacing: 8) {
            if !exportLocation.isEmpty, !fileAccessManager.hasPersistedExportPermission {
              StatusBadge(
                label: L10n.Common.notGranted,
                systemImage: "exclamationmark.triangle.fill",
                tint: ShotPastePalette.warning
              )
            }
            Button(L10n.PreferencesGeneral.chooseButton) {
              chooseExportLocation()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
          }
        }
      }

      Section(L10n.PreferencesGeneral.automationSection) {
        SettingRow(
          icon: "link",
          title: L10n.PreferencesAdvanced.urlSchemeTitle,
          description: L10n.PreferencesAdvanced.urlSchemeDescription
        ) {
          Toggle("", isOn: $urlSchemeEnabled)
            .labelsHidden()
            .accessibilityLabel(L10n.PreferencesAdvanced.urlSchemeTitle)
        }

        SettingRow(
          icon: "network",
          title: L10n.PreferencesAdvanced.mcpServerTitle,
          description: mcpServerDescription
        ) {
          HStack(spacing: 8) {
            if mcpServerEnabled {
              Button(L10n.Common.copyToClipboard) {
                copyMCPConfiguration()
              }
              .buttonStyle(.bordered)
              .controlSize(.small)
              .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }

            Toggle("", isOn: $mcpServerEnabled)
              .labelsHidden()
              .accessibilityLabel(L10n.PreferencesAdvanced.mcpServerTitle)
              .onChange(of: mcpServerEnabled) { enabled in
                mcpServer.setEnabled(enabled)
              }
          }
          .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: mcpServerEnabled)
        }

        if case .failed(let error) = mcpServer.state {
          ShotPasteCalloutBanner(tone: .error, message: error)
        }
      }

      Section(L10n.PreferencesGeneral.updatesSection) {
        SettingRow(
          icon: "arrow.triangle.2.circlepath",
          title: L10n.PreferencesGeneral.checkAutomaticallyTitle,
          description: L10n.PreferencesGeneral.checkAutomaticallyDescription
        ) {
          Toggle("", isOn: $checkForUpdatesAutomatically)
            .labelsHidden()
            .accessibilityLabel(L10n.PreferencesGeneral.checkAutomaticallyTitle)
        }

        SettingRow(
          icon: "shippingbox.and.arrow.backward",
          title: L10n.PreferencesGeneral.updateCheckButton,
          description: updateStatusDescription
        ) {
          updateAction
        }
      }

      Section(L10n.PreferencesGeneral.helpSection) {
        SettingRow(
          icon: "exclamationmark.bubble",
          title: L10n.PreferencesGeneral.reportIssueTitle,
          description: L10n.PreferencesGeneral.reportIssueDescription(bugReportDisplayAddress)
        ) {
          Button(L10n.PreferencesGeneral.openReportPageButton) {
            openBugReportPage()
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
      }
    }
    .formStyle(.grouped)
    .onAppear {
      synchronizeLoginItemToggle(to: LoginItemManager.isEnabled)
      initializeExportLocation()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      synchronizeLoginItemToggle(to: LoginItemManager.isEnabled)
    }
  }

  private func updateLoginItem(requestedEnabled: Bool) {
    if isSynchronizingLoginItemState {
      isSynchronizingLoginItemState = false
      return
    }

    switch LoginItemManager.setEnabled(requestedEnabled) {
    case .applied(let isEnabled):
      synchronizeLoginItemToggle(to: isEnabled)
    case .requiresApproval:
      synchronizeLoginItemToggle(to: LoginItemManager.isEnabled)
      let alert = NSAlert()
      alert.messageText = L10n.PreferencesGeneral.loginItemRequiresApprovalTitle
      alert.informativeText = L10n.PreferencesGeneral.loginItemRequiresApprovalMessage
      alert.alertStyle = .informational
      alert.addButton(withTitle: L10n.Common.openSystemSettings)
      alert.addButton(withTitle: L10n.Common.cancel)
      if alert.runModal() == .alertFirstButtonReturn,
         let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
        NSWorkspace.shared.open(url)
      }
    case .failed(let message):
      synchronizeLoginItemToggle(to: LoginItemManager.isEnabled)
      AppToastManager.shared.show(
        message: message.isEmpty ? L10n.PreferencesGeneral.loginItemUpdateFailed : message,
        style: .error,
        position: .bottomCenter,
        duration: 4
      )
    }
  }

  private func synchronizeLoginItemToggle(to isEnabled: Bool) {
    guard startAtLogin != isEnabled else { return }
    isSynchronizingLoginItemState = true
    startAtLogin = isEnabled
  }

  // MARK: - Helpers

  private var mcpServerDescription: String {
    switch mcpServer.state {
    case .failed:
      L10n.PreferencesAdvanced.mcpServerDescription
    case .stopped, .starting, .running:
      "\(L10n.PreferencesAdvanced.mcpServerDescription) \(mcpServer.endpointURLString)"
    }
  }

  private func copyMCPConfiguration() {
    ClipboardHelper.copyText(mcpServer.connectionConfigurationJSON())
    AppToastManager.shared.show(
      message: L10n.Common.copiedToClipboard,
      style: .success,
      duration: 1.6,
      variant: .compact
    )
  }

  private var updateStatusDescription: String {
    switch updateManager.state {
    case let .idle(currentVersion):
      "\(L10n.PreferencesGeneral.updateCurrentVersion): \(currentVersion)"
    case .checking:
      L10n.PreferencesGeneral.updateChecking
    case let .upToDate(version):
      "\(L10n.PreferencesGeneral.updateUpToDate) · v\(version)"
    case let .updateAvailable(_, release):
      "\(L10n.PreferencesGeneral.updateAvailable) · v\(release.version)"
    case let .failed(currentVersion):
      "\(L10n.PreferencesGeneral.updateCheckFailed) \(L10n.PreferencesGeneral.updateCurrentVersion): \(currentVersion)"
    }
  }

  @ViewBuilder
  private var updateAction: some View {
    switch updateManager.state {
    case .checking:
      ProgressView()
        .controlSize(.small)
    case .updateAvailable:
      Button(L10n.PreferencesGeneral.updateOpenGitHubButton) {
        updateManager.openAvailableRelease()
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.small)
    default:
      Button(L10n.PreferencesGeneral.updateCheckButton) {
        updateManager.checkManually()
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
    }
  }

  private var exportLocationDisplay: String {
    if exportLocation.isEmpty {
      return L10n.PreferencesGeneral.defaultSaveLocation
    }

    let folderName = URL(fileURLWithPath: exportLocation).lastPathComponent
    if fileAccessManager.hasPersistedExportPermission {
      return folderName
    }

    return L10n.PreferencesGeneral.accessNotGranted(folderName)
  }

  private func initializeExportLocation() {
    fileAccessManager.ensureExportLocationInitialized()
    exportLocation = fileAccessManager.exportLocationPath
  }

  private func chooseExportLocation() {
    if let url = fileAccessManager.chooseExportDirectory(
      message: L10n.PreferencesGeneral.chooseSaveLocationMessage,
      prompt: L10n.PreferencesGeneral.saveHereButton,
      directoryURL: fileAccessManager.resolvedExportDirectoryURL()
    ) {
      exportLocation = url.path
    }
  }

  // MARK: - Help

  private var bugReportDisplayAddress: String {
    CrashReportService.bugReportURL.absoluteString.replacingOccurrences(of: "https://", with: "")
  }

  private func openBugReportPage() {
    NSWorkspace.shared.open(CrashReportService.bugReportURL)
  }
}

#Preview {
  GeneralSettingsView()
    .frame(width: 600, height: 500)
}
