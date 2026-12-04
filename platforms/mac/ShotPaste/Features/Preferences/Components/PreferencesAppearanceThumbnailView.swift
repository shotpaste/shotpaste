//
//  PreferencesAppearanceThumbnailView.swift
//  ShotPaste
//
//  Visual thumbnail picker for appearance mode, styled with ShotPaste tokens.
//

import SwiftUI

/// Individual appearance mode thumbnail with window chrome preview
struct AppearanceThumbnailView: View {
  let mode: AppearanceMode
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var isDarkPreview: Bool {
    switch mode {
    case .system, .light: false
    case .dark: true
    }
  }

  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        thumbnailPreview
          .overlay(
            RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
              .strokeBorder(
                borderColor,
                lineWidth: isSelected ? 2.5 : 1
              )
          )
          .shadow(
            color: isSelected ? ShotPastePalette.action.opacity(0.22) : ShotPastePalette.contactShadow,
            radius: isSelected ? 5 : 2,
            x: 0,
            y: isSelected ? 2 : 1
          )
          .scaleEffect(isHovering && !reduceMotion ? 1.03 : 1.0)

        Text(mode.displayName)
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

  @ViewBuilder
  private var thumbnailPreview: some View {
    if mode == .system {
      splitThumbnail
    } else {
      singleThumbnail(isDark: isDarkPreview)
    }
  }

  // MARK: - Split Thumbnail (Auto mode)

  private var splitThumbnail: some View {
    HStack(spacing: 0) {
      windowPreview(isDark: false)
        .frame(width: 38)
        .clipped()
      windowPreview(isDark: true)
        .frame(width: 38)
        .clipped()
    }
    .frame(width: 76, height: 52)
    .clipShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
  }

  // MARK: - Single Thumbnail

  private func singleThumbnail(isDark: Bool) -> some View {
    windowPreview(isDark: isDark)
      .frame(width: 76, height: 52)
      .clipShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
  }

  // MARK: - Window Preview

  private func windowPreview(isDark: Bool) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 3.5) {
        Circle().fill(Color.red.opacity(0.85)).frame(width: 5.5, height: 5.5)
        Circle().fill(Color.yellow.opacity(0.85)).frame(width: 5.5, height: 5.5)
        Circle().fill(Color.green.opacity(0.85)).frame(width: 5.5, height: 5.5)
        Spacer()
      }
      .padding(.horizontal, 6)
      .padding(.vertical, 4.5)
      .background(isDark ? Color(red: 0.16, green: 0.19, blue: 0.25) : Color(red: 0.94, green: 0.95, blue: 0.98))

      HStack(spacing: 0) {
        VStack(spacing: 3) {
          RoundedRectangle(cornerRadius: 2)
            .fill(ShotPastePalette.action.opacity(0.85))
            .frame(height: 4.5)
          ForEach(0 ..< 2, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 2)
              .fill(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.09))
              .frame(height: 4)
          }
          Spacer()
        }
        .padding(4)
        .frame(width: 22)
        .background(isDark ? Color(red: 0.13, green: 0.16, blue: 0.21) : Color(red: 0.97, green: 0.98, blue: 1.0))

        VStack(spacing: 4) {
          RoundedRectangle(cornerRadius: 2.5)
            .fill(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.08))
            .frame(height: 7)
          RoundedRectangle(cornerRadius: 2)
            .fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
            .frame(height: 5)
          Spacer()
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(isDark ? Color(red: 0.09, green: 0.11, blue: 0.14) : Color.white)
      }
    }
    .background(isDark ? Color(red: 0.09, green: 0.11, blue: 0.14) : Color.white)
  }
}

/// Horizontal picker showing all appearance mode thumbnails
struct AppearanceModePicker: View {
  @Binding var selection: AppearanceMode
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 12) {
      ForEach(AppearanceMode.allCases) { mode in
        AppearanceThumbnailView(
          mode: mode,
          isSelected: selection == mode
        ) {
          withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
            selection = mode
          }
        }
      }
    }
    .padding(.vertical, 4)
  }
}

#Preview("Appearance Picker") {
  VStack {
    AppearanceModePicker(selection: .constant(.system))
  }
  .padding()
  .frame(width: 400)
}
