//
//  DesignTokens.swift
//  ShotPaste
//
//  Shared visual tokens for native controls and floating capture surfaces.
//

import AppKit
import SwiftUI

enum Spacing {
  static let xs: CGFloat = 4
  static let sm: CGFloat = 8
  static let md: CGFloat = 16
  static let lg: CGFloat = 24
}

enum Size {
  static let radiusSm: CGFloat = 6
  static let radiusMd: CGFloat = 8
  static let radiusLg: CGFloat = 12
  static let radiusXl: CGFloat = 16
  static let toolbarButton: CGFloat = 32
  static let compactButton: CGFloat = 28
}

/// Unified motion tokens. Always resolve through `resolve(_:reduceMotion:)` for accessibility.
enum ShotPasteMotion {
  static let quick = Animation.easeOut(duration: 0.14)
  static let standard = Animation.easeInOut(duration: 0.18)
  static let snappySpring = Animation.spring(response: 0.24, dampingFraction: 0.86)
  static let gentleSpring = Animation.spring(response: 0.30, dampingFraction: 0.88)

  static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
    reduceMotion ? nil : animation
  }
}

/// Keep app chrome distinct from captured content and annotation colors.
enum ShotPastePalette {
  static let nsLightWindow = rgb(0xF6F7FB)
  static let nsDarkWindow = rgb(0x171B24)
  static let nsWindow = adaptive("window", light: 0xF6F7FB, dark: 0x171B24)
  static let nsChrome = adaptive("chrome", light: 0xFBFCFF, dark: 0x222835)
  static let nsCard = adaptive("card", light: 0xFFFFFF, dark: 0x252C3A)
  static let nsSurfaceSubtle = adaptive("surfaceSubtle", light: 0xEFF2F8, dark: 0x1C222E)
  static let nsText = adaptive("text", light: 0x202534, dark: 0xF3F5FA)
  static let nsSecondaryText = adaptive("secondaryText", light: 0x606978, dark: 0xADB7C8)
  static let nsBorder = adaptive("border", light: 0xDCE1EA, dark: 0x394355)
  static let nsDivider = adaptive("divider", light: 0xE5E9F1, dark: 0x313A4B)
  static let nsHover = adaptive("hover", light: 0xEDF1F8, dark: 0x30394A)
  static let nsPressed = adaptive("pressed", light: 0xE2E8F4, dark: 0x3A455A)
  static let nsSelected = adaptive("selected", light: 0xE8F0FF, dark: 0x2C3A55)
  static let nsAccent = adaptive("accent", light: 0x2563EB, dark: 0x78A7FF)
  static let nsDanger = adaptive("danger", light: 0xC92A3A, dark: 0xFF8792)
  static let nsSuccess = adaptive("success", light: 0x15803D, dark: 0x4ADE80)
  static let nsWarning = adaptive("warning", light: 0xC26A00, dark: 0xFBBF24)

  static let window = Color(nsColor: nsWindow)
  static let chrome = Color(nsColor: nsChrome)
  static let card = Color(nsColor: nsCard)
  static let surfaceSubtle = Color(nsColor: nsSurfaceSubtle)
  static let text = Color(nsColor: nsText)
  static let secondaryText = Color(nsColor: nsSecondaryText)
  static let border = Color(nsColor: nsBorder)
  static let divider = Color(nsColor: nsDivider)
  static let hover = Color(nsColor: nsHover)
  static let pressed = Color(nsColor: nsPressed)
  static let selected = Color(nsColor: nsSelected)
  static let accent = Color(nsColor: nsAccent)
  // This darker blue preserves contrast for white, small button labels.
  static let action = Color(nsColor: rgb(0x2563EB))
  static let actionHover = Color(nsColor: rgb(0x1D4ED8))
  static let actionPressed = Color(nsColor: rgb(0x1E40AF))
  static let danger = Color(nsColor: nsDanger)
  static let success = Color(nsColor: nsSuccess)
  static let warning = Color(nsColor: nsWarning)

  static let accentSubtle = Color(nsColor: adaptiveAlpha("accentSubtle", light: (0x2563EB, 0.11), dark: (0x78A7FF, 0.18)))
  static let dangerSubtle = Color(nsColor: adaptiveAlpha("dangerSubtle", light: (0xC92A3A, 0.10), dark: (0xFF8792, 0.16)))
  static let warningSubtle = Color(nsColor: adaptiveAlpha("warningSubtle", light: (0xC26A00, 0.11), dark: (0xFBBF24, 0.16)))
  static let successSubtle = Color(nsColor: adaptiveAlpha("successSubtle", light: (0x15803D, 0.11), dark: (0x4ADE80, 0.16)))
  static let innerHighlight = Color(nsColor: adaptiveAlpha("innerHighlight", light: (0xFFFFFF, 0.85), dark: (0xFFFFFF, 0.08)))

  static let shadow = Color(nsColor: NSColor(name: NSColor.Name("ShotPaste.shadow")) { appearance in
    NSColor.black.withAlphaComponent(
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.30 : 0.13
    )
  })

  static let contactShadow = Color(nsColor: NSColor(name: NSColor.Name("ShotPaste.contactShadow")) { appearance in
    NSColor.black.withAlphaComponent(
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.22 : 0.07
    )
  })

  private static func adaptive(_ name: String, light: UInt32, dark: UInt32) -> NSColor {
    NSColor(name: NSColor.Name("ShotPaste.\(name)")) { appearance in
      rgb(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
    }
  }

  private static func adaptiveAlpha(
    _ name: String,
    light: (UInt32, CGFloat),
    dark: (UInt32, CGFloat)
  ) -> NSColor {
    NSColor(name: NSColor.Name("ShotPaste.\(name)")) { appearance in
      let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      let pair = isDark ? dark : light
      return rgb(pair.0).withAlphaComponent(pair.1)
    }
  }

  private static func rgb(_ value: UInt32) -> NSColor {
    NSColor(
      srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
      green: CGFloat((value >> 8) & 0xFF) / 255,
      blue: CGFloat(value & 0xFF) / 255,
      alpha: 1
    )
  }
}

enum ShotPasteTypography {
  static let title = Font.system(size: 16, weight: .semibold)
  static let headline = Font.system(size: 14, weight: .semibold)
  static let sectionTitle = Font.system(size: 13, weight: .semibold)
  static let body = Font.system(size: 13)
  static let label = Font.system(size: 13, weight: .medium)
  static let subheadline = Font.system(size: 12, weight: .medium)
  static let caption = Font.system(size: 12)
  static let footnote = Font.system(size: 11)
  static let badge = Font.system(size: 11, weight: .semibold)
  static let selected = Font.system(size: 13, weight: .semibold)
  static let mono = Font.system(size: 12, weight: .medium, design: .monospaced)
  static let monoSmall = Font.system(size: 11, weight: .medium, design: .monospaced)
}

struct ShotPastePanelBackground: View {
  var cornerRadius: CGFloat = Size.radiusLg
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    shape
      .fill(ShotPastePalette.chrome)
      .overlay(
        shape
          .strokeBorder(ShotPastePalette.innerHighlight, lineWidth: 0.5)
          .padding(0.5)
      )
      .overlay(
        shape
          .strokeBorder(
            contrast == .increased ? ShotPastePalette.secondaryText : ShotPastePalette.border,
            lineWidth: contrast == .increased ? 1.5 : 1
          )
      )
  }
}
