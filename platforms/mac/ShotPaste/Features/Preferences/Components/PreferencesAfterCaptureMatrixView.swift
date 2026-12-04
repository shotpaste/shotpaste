//
//  PreferencesAfterCaptureMatrixView.swift
//  ShotPaste
//
//  Grid component for configuring post-capture actions
//

import SwiftUI

struct AfterCaptureMatrixView: View {
  @ObservedObject private var manager = PreferencesManager.shared

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Spacer()
          .frame(width: 28)
        Spacer()
        HStack(spacing: 12) {
          Text(CaptureType.screenshot.displayName)
            .font(ShotPasteTypography.badge)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(width: 82)
          Text(CaptureType.recording.displayName)
            .font(ShotPasteTypography.badge)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(width: 82)
        }
      }
      .padding(.bottom, 8)

      ForEach(Array(AfterCaptureAction.allCases.enumerated()), id: \.element) { index, action in
        if index > 0 {
          Divider()
            .padding(.leading, 40)
            .opacity(0.6)
        }
        actionRow(for: action)
      }
    }
  }

  private func actionRow(for action: AfterCaptureAction) -> some View {
    HStack(spacing: 12) {
      Image(systemName: iconName(for: action))
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(ShotPastePalette.secondaryText)
        .frame(width: 28, height: 28)
        .background(
          ShotPastePalette.surfaceSubtle,
          in: RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
        )
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Text(action.displayName)
          .font(ShotPasteTypography.label)
          .foregroundStyle(ShotPastePalette.text)
        Text(description(for: action))
          .font(ShotPasteTypography.caption)
          .foregroundStyle(ShotPastePalette.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      .layoutPriority(1)

      Spacer(minLength: 10)

      HStack(spacing: 12) {
        toggleColumn(captureType: .screenshot, action: action)
        toggleColumn(captureType: .recording, action: action)
      }
    }
    .padding(.vertical, 6)
  }

  private func toggleColumn(captureType: CaptureType, action: AfterCaptureAction) -> some View {
    Toggle("", isOn: binding(for: action, type: captureType))
      .labelsHidden()
      .accessibilityLabel(L10n.AfterCapture.accessibilityLabel(
        action.displayName,
        captureKind: captureType.displayName
      ))
      .frame(width: 82)
  }

  private func iconName(for action: AfterCaptureAction) -> String {
    switch action {
    case .showQuickAccess:
      "rectangle.on.rectangle.angled"
    case .copyFile:
      "doc.on.clipboard"
    case .save:
      "square.and.arrow.down"
    }
  }

  private func description(for action: AfterCaptureAction) -> String {
    switch action {
    case .showQuickAccess:
      L10n.AfterCapture.showQuickAccessDescription
    case .copyFile:
      L10n.AfterCapture.copyFileDescription
    case .save:
      L10n.AfterCapture.saveDescription
    }
  }

  private func binding(for action: AfterCaptureAction, type: CaptureType) -> Binding<Bool> {
    Binding(
      get: { manager.isActionEnabled(action, for: type) },
      set: { manager.setAction(action, for: type, enabled: $0) }
    )
  }
}

#Preview {
  AfterCaptureMatrixView()
    .padding()
}
