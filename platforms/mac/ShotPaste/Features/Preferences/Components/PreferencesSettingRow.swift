//
//  PreferencesSettingRow.swift
//  ShotPaste
//
//  Reusable settings row with icon, title, description, and trailing content
//

import SwiftUI

struct SettingRow<Content: View>: View {
  let icon: String
  let title: String
  let description: String?
  var tooltip: String?
  @ViewBuilder let content: () -> Content

  private var visibleDescription: String? {
    guard let description, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return nil
    }
    return description
  }

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(ShotPastePalette.secondaryText)
        .frame(width: 28, height: 28)
        .background(
          ShotPastePalette.surfaceSubtle,
          in: RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
        )
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        if let tooltip {
          Text(title)
            .font(ShotPasteTypography.label)
            .foregroundStyle(ShotPastePalette.text)
            .hint(tooltip, variant: .icon(.info))
        } else {
          Text(title)
            .font(ShotPasteTypography.label)
            .foregroundStyle(ShotPastePalette.text)
        }
        if let visibleDescription {
          Text(visibleDescription)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .multilineTextAlignment(.leading)
      .layoutPriority(1)

      Spacer(minLength: 10)
      content()
        .fixedSize(horizontal: true, vertical: false)
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(title)
  }
}
