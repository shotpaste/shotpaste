//
//  LegalNoticesView.swift
//  ShotPaste
//
//  Displays the third-party notices bundled with ShotPaste.
//

import SwiftUI

struct LegalNoticesView: View {
  @Environment(\.dismiss) private var dismiss

  private let notices = Self.loadNotices()

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "doc.text.fill")
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(ShotPastePalette.accent)
          .frame(width: 28, height: 28)
          .background(
            ShotPastePalette.accentSubtle,
            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          )

        Text(L10n.PreferencesAdvanced.licensesTitle)
          .font(ShotPasteTypography.headline)
          .foregroundStyle(ShotPastePalette.text)

        Spacer()

        Button(L10n.Common.done) {
          dismiss()
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
        .keyboardShortcut(.cancelAction)
      }
      .padding(.horizontal, 18)
      .padding(.vertical, 13)
      .background(ShotPastePalette.chrome)

      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(height: 1)

      ScrollView {
        Text(notices)
          .font(ShotPasteTypography.mono)
          .foregroundStyle(ShotPastePalette.text)
          .lineSpacing(4)
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(18)
      }
      .background(ShotPastePalette.window)
    }
    .frame(minWidth: 640, idealWidth: 700, minHeight: 500, idealHeight: 560)
  }

  private static func loadNotices() -> String {
    guard
      let url = Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "md"),
      let contents = try? String(contentsOf: url, encoding: .utf8)
    else {
      return L10n.PreferencesAdvanced.noticesUnavailable
    }

    return contents
  }
}

#Preview {
  LegalNoticesView()
}
