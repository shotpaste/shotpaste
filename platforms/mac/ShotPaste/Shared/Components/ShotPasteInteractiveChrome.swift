//
//  ShotPasteInteractiveChrome.swift
//  ShotPaste
//
//  Reusable macOS-native interactive buttons, grips, search fields, and callout banners.
//

import AppKit
import SwiftUI

// MARK: - Floating Shadow Modifier

struct ShotPasteFloatingShadowModifier: ViewModifier {
  var radius: CGFloat = 12
  var y: CGFloat = 5

  func body(content: Content) -> some View {
    content
      .shadow(color: ShotPastePalette.shadow, radius: radius, x: 0, y: y)
      .shadow(color: ShotPastePalette.contactShadow, radius: 2, x: 0, y: 1)
  }
}

extension View {
  func shotPasteFloatingShadow(radius: CGFloat = 12, y: CGFloat = 5) -> some View {
    modifier(ShotPasteFloatingShadowModifier(radius: radius, y: y))
  }
}

// MARK: - Tactile Interactive Button Styles

struct ShotPasteIconButtonStyle: ButtonStyle {
  var size: CGFloat = Size.toolbarButton
  var cornerRadius: CGFloat = Size.radiusMd
  var isSelected: Bool = false
  var isProminent: Bool = false
  var isDestructive: Bool = false
  var isActiveTint: Color? = nil

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(foregroundColor(isPressed: configuration.isPressed))
      .frame(width: size, height: size)
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(backgroundColor(isPressed: configuration.isPressed))
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(borderColor, lineWidth: isSelected || isProminent ? 0.5 : 0)
      )
      .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.94 : 1.0)
      .opacity(isEnabled ? 1 : 0.42)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isSelected)
      .onHover { hovering in
        isHovering = hovering
      }
  }

  private func foregroundColor(isPressed: Bool) -> Color {
    if isProminent {
      return .white
    }
    if isSelected {
      return isActiveTint ?? .white
    }
    if isDestructive {
      return (isHovering || isPressed) ? ShotPastePalette.danger : ShotPastePalette.danger.opacity(0.88)
    }
    return ShotPastePalette.text
  }

  private func backgroundColor(isPressed: Bool) -> Color {
    if isProminent {
      if isPressed { return ShotPastePalette.actionPressed }
      return isHovering ? ShotPastePalette.actionHover : ShotPastePalette.action
    }
    if isSelected {
      if isActiveTint != nil {
        return isPressed ? ShotPastePalette.selected.opacity(0.9) : ShotPastePalette.selected
      }
      return isPressed ? ShotPastePalette.actionPressed : ShotPastePalette.action
    }
    if isDestructive {
      if isPressed { return ShotPastePalette.dangerSubtle.opacity(1.4) }
      return isHovering ? ShotPastePalette.dangerSubtle : .clear
    }
    if isPressed {
      return ShotPastePalette.pressed
    }
    return isHovering ? ShotPastePalette.hover : .clear
  }

  private var borderColor: Color {
    if isProminent {
      return Color.white.opacity(0.18)
    }
    if isSelected {
      return isActiveTint?.opacity(0.35) ?? Color.white.opacity(0.16)
    }
    return .clear
  }
}

struct ShotPastePillButtonStyle: ButtonStyle {
  var isSelected: Bool = false
  var isProminent: Bool = false
  var isDestructive: Bool = false
  var cornerRadius: CGFloat = Size.radiusMd
  var horizontalPadding: CGFloat = 12
  var minHeight: CGFloat = 32

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(foregroundColor)
      .padding(.horizontal, horizontalPadding)
      .frame(minHeight: minHeight)
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(backgroundColor(isPressed: configuration.isPressed))
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(borderColor, lineWidth: isProminent || isSelected ? 0.5 : 1)
      )
      .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.97 : 1.0)
      .opacity(isEnabled ? 1 : 0.45)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isSelected)
      .onHover { hovering in
        isHovering = hovering
      }
  }

  private var foregroundColor: Color {
    if isProminent || isSelected { return .white }
    if isDestructive { return ShotPastePalette.danger }
    return ShotPastePalette.text
  }

  private func backgroundColor(isPressed: Bool) -> Color {
    if isProminent || isSelected {
      if isPressed { return ShotPastePalette.actionPressed }
      return isHovering ? ShotPastePalette.actionHover : ShotPastePalette.action
    }
    if isDestructive {
      if isPressed { return ShotPastePalette.dangerSubtle.opacity(1.5) }
      return isHovering ? ShotPastePalette.dangerSubtle : ShotPastePalette.card
    }
    if isPressed { return ShotPastePalette.pressed }
    return isHovering ? ShotPastePalette.hover : ShotPastePalette.card
  }

  private var borderColor: Color {
    if isProminent || isSelected { return Color.white.opacity(0.18) }
    if isDestructive { return ShotPastePalette.danger.opacity(0.28) }
    return ShotPastePalette.border
  }
}

// MARK: - Subtle 6-Dot Drag Grip

struct ShotPasteDragGripView: View {
  var isDragging: Bool = false
  var showsHandCursor: Bool = true
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: 3) {
      ForEach(0 ..< 3, id: \.self) { _ in
        HStack(spacing: 3) {
          Circle().frame(width: 2.5, height: 2.5)
          Circle().frame(width: 2.5, height: 2.5)
        }
      }
    }
    .foregroundStyle(
      (isHovering || isDragging)
        ? ShotPastePalette.text.opacity(0.75)
        : ShotPastePalette.secondaryText.opacity(0.7)
    )
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .onHover { hovering in
      isHovering = hovering
      guard showsHandCursor else { return }
      if hovering {
        NSCursor.openHand.push()
      } else {
        NSCursor.pop()
      }
    }
    .onDisappear {
      if showsHandCursor, isHovering {
        isHovering = false
        NSCursor.pop()
      }
    }
  }
}

// MARK: - Semantic Callout Banner

struct ShotPasteCalloutBanner: View {
  enum Tone {
    case info
    case warning
    case error
    case success

    var iconName: String {
      switch self {
      case .info: "info.circle.fill"
      case .warning: "exclamationmark.triangle.fill"
      case .error: "xmark.octagon.fill"
      case .success: "checkmark.circle.fill"
      }
    }

    var tint: Color {
      switch self {
      case .info: ShotPastePalette.accent
      case .warning: ShotPastePalette.warning
      case .error: ShotPastePalette.danger
      case .success: ShotPastePalette.success
      }
    }

    var background: Color {
      switch self {
      case .info: ShotPastePalette.accentSubtle
      case .warning: ShotPastePalette.warningSubtle
      case .error: ShotPastePalette.dangerSubtle
      case .success: ShotPastePalette.successSubtle
      }
    }
  }

  let tone: Tone
  let message: String

  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: tone.iconName)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(tone.tint)
        .padding(.top, 1)

      Text(message)
        .font(ShotPasteTypography.caption)
        .foregroundStyle(ShotPastePalette.text)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .fill(tone.background)
    )
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .strokeBorder(tone.tint.opacity(0.24), lineWidth: 1)
    )
  }
}
