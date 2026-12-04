//
//  HistoryBackdropView.swift
//  ShotPaste
//
//  Shared background used by the live history panel and its settings preview.
//

import SwiftUI

struct HistoryBackdropView: View {
  let style: HistoryBackgroundStyle
  var cornerRadius: CGFloat = 0
  var compact = false

  @ObservedObject private var themeManager = ThemeManager.shared
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ZStack {
      if compact {
        compactBackdrop
        compactPreviewOverlay
      } else {
        switch style {
        case .hud:
          // Let the underlying NSVisualEffectView(.hudWindow) breathe cleanly
          // through a refined adaptive glass tint + top specular sheen.
          Rectangle().fill(hudGlassTint)
          Rectangle().fill(hudTopSheen)
        case .solid:
          Color(nsColor: WindowSurfacePalette.backgroundColor(for: themeManager.preferredAppearance))
        }
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
  }

  private var hudGlassTint: LinearGradient {
    LinearGradient(
      colors: colorScheme == .dark
        ? [
          Color(red: 0.08, green: 0.10, blue: 0.14).opacity(0.54),
          Color(red: 0.07, green: 0.09, blue: 0.12).opacity(0.66),
        ]
        : [
          Color(red: 0.97, green: 0.98, blue: 1.0).opacity(0.64),
          Color(red: 0.94, green: 0.96, blue: 0.99).opacity(0.74),
        ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  private var hudTopSheen: LinearGradient {
    LinearGradient(
      colors: [
        Color.white.opacity(colorScheme == .dark ? 0.07 : 0.36),
        Color.clear,
        Color.black.opacity(colorScheme == .dark ? 0.12 : 0.03),
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  @ViewBuilder
  private var compactBackdrop: some View {
    switch style {
    case .hud:
      ZStack {
        // Subtle blurred desktop hint behind frosted glass to clearly distinguish HUD from Solid.
        LinearGradient(
          colors: colorScheme == .dark
            ? [
              Color(red: 0.11, green: 0.15, blue: 0.24),
              Color(red: 0.09, green: 0.11, blue: 0.16),
              Color(red: 0.13, green: 0.14, blue: 0.22),
            ]
            : [
              Color(red: 0.84, green: 0.90, blue: 0.99),
              Color(red: 0.94, green: 0.96, blue: 1.0),
              Color(red: 0.88, green: 0.92, blue: 0.98),
            ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
        Rectangle().fill(.ultraThinMaterial)
        Rectangle().fill(hudGlassTint.opacity(0.7))
      }
    case .solid:
      Color(nsColor: WindowSurfacePalette.backgroundColor(for: themeManager.preferredAppearance))
    }
  }

  private var compactPreviewOverlay: some View {
    VStack(spacing: 5) {
      // Borderless floating header: filter pills + search capsule + utility dot.
      HStack(spacing: 3) {
        Capsule()
          .fill(ShotPastePalette.action)
          .frame(width: 12, height: 4.5)
        Capsule()
          .fill(previewPillFill)
          .frame(width: 10, height: 4.5)
        Capsule()
          .fill(previewPillFill)
          .frame(width: 10, height: 4.5)

        Spacer(minLength: 2)

        Capsule()
          .fill(previewCardFill)
          .frame(width: 16, height: 4.5)
          .overlay(
            Capsule()
              .stroke(previewWindowStroke, lineWidth: 0.5)
          )
      }
      .padding(.horizontal, 6)
      .padding(.top, 6)

      // 4-column landscape card grid matching the real floating history layout.
      VStack(spacing: 4) {
        ForEach(0 ..< 2, id: \.self) { row in
          HStack(spacing: 4) {
            ForEach(0 ..< 4, id: \.self) { col in
              let isFirst = row == 0 && col == 0
              RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(previewCardFill.opacity(isFirst ? 1.0 : 0.78))
                .frame(height: 11)
                .overlay(
                  RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .stroke(
                      isFirst ? ShotPastePalette.accent : previewWindowStroke,
                      lineWidth: isFirst ? 0.9 : 0.5
                    )
                )
            }
          }
        }
      }
      .padding(.horizontal, 6)

      Spacer(minLength: 0)
    }
  }

  private var previewCardFill: Color {
    colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.86)
  }

  private var previewPillFill: Color {
    colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.1)
  }

  private var previewWindowStroke: Color {
    colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
  }
}
