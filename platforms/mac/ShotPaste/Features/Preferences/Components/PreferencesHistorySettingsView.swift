//
//  PreferencesHistorySettingsView.swift
//  ShotPaste
//
//  History settings tab for the floating panel and retention
//

import SwiftUI

struct HistorySettingsView: View {
  @ObservedObject private var manager = HistoryFloatingManager.shared
  @AppStorage(PreferencesKeys.historyRetentionDays) private var historyRetentionDays =
    PreferencesKeys.defaultHistoryRetentionDays
  @AppStorage(PreferencesKeys.historyMaxCount) private var historyMaxCount = PreferencesKeys.defaultHistoryMaxCount
  @AppStorage(PreferencesKeys.mediaClipboardEnabled) private var mediaClipboardEnabled = true
  @AppStorage(PreferencesKeys.historyBackgroundStyle) private var historyBackgroundStyle: HistoryBackgroundStyle =
    .defaultStyle
  @State private var captureStorageSizeText = L10n.PreferencesGeneral.calculating
  private let storageManager = CaptureStorageManager.shared

  var body: some View {
    Form {
      Section(L10n.Preferences.historyTab) {
        SettingRow(
          icon: "clipboard",
          title: L10n.PreferencesHistory.mediaClipboardTitle,
          description: L10n.PreferencesHistory.mediaClipboardDescription
        ) {
          Toggle("", isOn: $mediaClipboardEnabled)
            .labelsHidden()
            .accessibilityLabel(L10n.PreferencesHistory.mediaClipboardTitle)
        }
      }

      Section(L10n.PreferencesHistory.displaySection) {
        SettingRow(
          icon: "arrow.up.and.down",
          title: L10n.PreferencesHistory.panelPositionTitle,
          description: L10n.PreferencesHistory.panelPositionDescription
        ) {
          Picker("", selection: $manager.position) {
            ForEach(HistoryPanelPosition.allCases, id: \.self) { position in
              Text(position.displayName).tag(position)
            }
          }
          .labelsHidden()
          .pickerStyle(.menu)
          .fixedSize()
          .frame(minWidth: 140, alignment: .trailing)
        }

        SettingRow(
          icon: "line.3.horizontal.decrease.circle",
          title: L10n.PreferencesHistory.defaultFilterTitle,
          description: L10n.PreferencesHistory.defaultFilterDescription
        ) {
          Picker("", selection: $manager.defaultFilter) {
            Text(L10n.CaptureKind.screenshot).tag(CaptureHistoryCategory?.some(.screenshot))
            Text(L10n.Actions.scrollingCapture).tag(CaptureHistoryCategory?.some(.scrollingScreenshot))
            Text(L10n.CaptureKind.recording).tag(CaptureHistoryCategory?.some(.recording))
            Text(L10n.OneShot.clipboard).tag(CaptureHistoryCategory?.some(.clipboard))
          }
          .labelsHidden()
          .pickerStyle(.menu)
          .fixedSize()
          .frame(minWidth: 140, alignment: .trailing)
        }

        SettingRow(
          icon: "macwindow",
          title: L10n.PreferencesHistory.backgroundStyleTitle,
          description: L10n.PreferencesHistory.backgroundStyleDescription
        ) {
          HistoryBackgroundStylePicker(selection: $historyBackgroundStyle)
        }

        SettingRow(
          icon: "arrow.up.left.and.arrow.down.right",
          title: L10n.PreferencesHistory.panelSizeTitle,
          description: L10n.PreferencesHistory.panelSizeDescription
        ) {
          HStack(spacing: 8) {
            Text(L10n.PreferencesHistory.panelSizeSmall)
              .font(ShotPasteTypography.footnote)
              .foregroundStyle(ShotPastePalette.secondaryText)
            Slider(
              value: $manager.panelScale.stepped(by: 0.05, in: HistoryFloatingLayout.scaleRange),
              in: HistoryFloatingLayout.scaleRange
            )
            .frame(width: 120)
            Text(L10n.PreferencesHistory.panelSizeLarge)
              .font(ShotPasteTypography.footnote)
              .foregroundStyle(ShotPastePalette.secondaryText)
            Text("\(Int(manager.panelScale * 100))%")
              .font(ShotPasteTypography.monoSmall)
              .frame(width: 44, alignment: .trailing)
              .monospacedDigit()
              .foregroundStyle(ShotPastePalette.secondaryText)
          }
        }
      }

      Section(L10n.PreferencesHistory.retentionSection) {
        SettingRow(
          icon: "clock.arrow.circlepath",
          title: L10n.PreferencesHistory.retentionDaysTitle,
          description: retentionDaysDescription
        ) {
          HStack(spacing: 8) {
            Slider(value: Binding(
              get: { Double(historyRetentionDays) },
              set: { historyRetentionDays = Int($0) }
            ).stepped(by: 1, in: 0 ... 90), in: 0 ... 90)
              .frame(width: 132)
            Text(historyRetentionDays == 0 ? "∞" : "\(historyRetentionDays)")
              .font(ShotPasteTypography.monoSmall)
              .frame(width: 40, alignment: .trailing)
              .monospacedDigit()
              .foregroundStyle(ShotPastePalette.secondaryText)
          }
        }

        SettingRow(
          icon: "archivebox",
          title: L10n.PreferencesHistory.maxCountTitle,
          description: L10n.PreferencesHistory.maxCountDescription
        ) {
          HStack(spacing: 8) {
            Slider(value: Binding(
              get: { Double(historyMaxCount) },
              set: { historyMaxCount = Int($0) }
            ).stepped(by: 50, in: 0 ... 1000), in: 0 ... 1000)
              .frame(width: 132)
            Text(historyMaxCount == 0 ? "∞" : "\(historyMaxCount)")
              .font(ShotPasteTypography.monoSmall)
              .frame(width: 40, alignment: .trailing)
              .monospacedDigit()
              .foregroundStyle(ShotPastePalette.secondaryText)
          }
        }
      }

      Section(L10n.PreferencesHistory.storageSection) {
        SettingRow(
          icon: "externaldrive.fill",
          title: L10n.PreferencesHistory.storageSection,
          description: captureStorageSizeText
        ) {
          HStack(spacing: 8) {
            Button(L10n.PreferencesHistory.capturesFolderButton) {
              revealCaptureStorage()
            }
            Button(L10n.PreferencesHistory.clipboardFolderButton) {
              revealMediaClipboardStorage()
            }
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }

        SettingRow(
          icon: "trash",
          title: L10n.PreferencesHistory.clearHistoryTitle,
          description: L10n.PreferencesHistory.clearHistoryDescription
        ) {
          Button(L10n.PreferencesHistory.clearHistoryButton, role: .destructive) {
            clearHistoryWithConfirmation()
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
      }
    }
    .formStyle(.grouped)
    .onAppear {
      updateCaptureStorageSize()
    }
  }

  private var retentionDaysDescription: String {
    if historyRetentionDays == 0 {
      return L10n.PreferencesHistory.keepForever
    }
    return L10n.PreferencesHistory.deleteAfterDays(historyRetentionDays)
  }

  private func clearHistoryWithConfirmation() {
    HistoryWindowController.shared.clearAllRecords { _ in
      updateCaptureStorageSize()
    }
  }

  private func updateCaptureStorageSize() {
    Task {
      let bytes = await storageManager.calculateCacheSize()
      captureStorageSizeText = CaptureStorageManager.formattedSize(bytes)
    }
  }

  private func revealCaptureStorage() {
    guard let url = storageManager.ensureCapturesDirectory() else { return }
    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path)
  }

  private func revealMediaClipboardStorage() {
    guard let url = storageManager.mediaClipboardDirectoryURL else { return }
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path)
  }
}

private struct HistoryBackgroundStylePicker: View {
  @Binding var selection: HistoryBackgroundStyle
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 12) {
      ForEach(HistoryBackgroundStyle.allCases) { style in
        HistoryBackgroundStyleOptionButton(
          style: style,
          isSelected: selection == style
        ) {
          withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
            selection = style
          }
        }
      }
    }
    .padding(.vertical, 4)
  }
}

private struct HistoryBackgroundStyleOptionButton: View {
  let style: HistoryBackgroundStyle
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        HistoryBackdropView(style: style, cornerRadius: Size.radiusMd, compact: true)
          .frame(width: 76, height: 52)
          .clipShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
              .strokeBorder(borderColor, lineWidth: isSelected ? 2.5 : 1)
          )
          .shadow(
            color: isSelected ? ShotPastePalette.action.opacity(0.22) : ShotPastePalette.contactShadow,
            radius: isSelected ? 5 : 2,
            x: 0,
            y: isSelected ? 2 : 1
          )
          .scaleEffect(isHovering && !reduceMotion ? 1.03 : 1.0)

        Text(style.displayName)
          .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
          .foregroundStyle(isSelected ? ShotPastePalette.accent : ShotPastePalette.secondaryText)
      }
    }
    .buttonStyle(.plain)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isSelected)
    .onHover { isHovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var borderColor: Color {
    if isSelected { return ShotPastePalette.action }
    return isHovering ? ShotPastePalette.secondaryText.opacity(0.6) : ShotPastePalette.border
  }
}

#Preview {
  HistorySettingsView()
    .frame(width: 600, height: 450)
}
