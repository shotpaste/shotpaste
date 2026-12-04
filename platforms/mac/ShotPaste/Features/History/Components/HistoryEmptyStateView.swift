//
//  HistoryEmptyStateView.swift
//  ShotPaste
//
//  Empty state placeholder for capture history
//

import SwiftUI

struct HistoryEmptyStateView: View {
  let filter: CaptureHistoryCategory?
  let hasSearch: Bool
  var onClearSearch: (() -> Void)? = nil

  var body: some View {
    VStack(spacing: 14) {
      ZStack {
        Circle()
          .fill(ShotPastePalette.surfaceSubtle)
          .frame(width: 64, height: 64)
          .overlay(
            Circle()
              .strokeBorder(ShotPastePalette.border, lineWidth: 1)
          )

        Image(systemName: iconName)
          .font(.system(size: 26, weight: .medium))
          .foregroundStyle(ShotPastePalette.secondaryText)
      }

      VStack(spacing: 6) {
        Text(title)
          .font(ShotPasteTypography.headline)
          .foregroundStyle(ShotPastePalette.text)

        Text(subtitle)
          .font(ShotPasteTypography.body)
          .foregroundStyle(ShotPastePalette.secondaryText)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 320)
      }

      if hasSearch, let onClearSearch {
        Button(action: onClearSearch) {
          Label(L10n.PreferencesHistory.clearSelection, systemImage: "xmark.circle")
            .font(ShotPasteTypography.subheadline)
        }
        .buttonStyle(ShotPastePillButtonStyle(cornerRadius: 999, horizontalPadding: 14, minHeight: 30))
        .padding(.top, 2)
      }
    }
    .padding(.horizontal, 34)
    .padding(.vertical, 28)
    .background(ShotPastePalette.card, in: RoundedRectangle(cornerRadius: Size.radiusXl, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusXl, style: .continuous)
        .strokeBorder(ShotPastePalette.border, lineWidth: 1)
    )
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var iconName: String {
    if hasSearch {
      return "magnifyingglass"
    }
    switch filter {
    case .screenshot: return CaptureHistoryCategory.screenshot.systemIconName
    case .scrollingScreenshot: return CaptureHistoryCategory.scrollingScreenshot.systemIconName
    case .recording: return CaptureHistoryCategory.recording.systemIconName
    case .clipboard: return CaptureHistoryCategory.clipboard.systemIconName
    case nil: return "square.grid.2x2"
    }
  }

  private var title: String {
    if hasSearch {
      return L10n.PreferencesHistory.noMatches
    }
    switch filter {
    case .screenshot: return L10n.PreferencesHistory.noScreenshots
    case .scrollingScreenshot: return L10n.PreferencesHistory.noScrollingScreenshots
    case .recording: return L10n.AudioRecording.historyEmpty
    case .clipboard: return L10n.PreferencesHistory.noClipboardItems
    case nil: return L10n.PreferencesHistory.noCaptures
    }
  }

  private var subtitle: String {
    if hasSearch {
      return L10n.PreferencesHistory.searchSuggestion
    }
    return L10n.PreferencesHistory.captureSuggestion
  }
}
