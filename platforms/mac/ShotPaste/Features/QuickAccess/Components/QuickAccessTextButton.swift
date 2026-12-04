//
//  QuickAccessTextButton.swift
//  ShotPaste
//
//  Text-based action button for quick access screenshot cards
//

import AppKit
import SwiftUI

/// Text-based action button with hover, press feedback, and pointer cursor for card overlays
struct QuickAccessTextButton: View {
  let label: String
  var isDestructive = false
  let action: () -> Void

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovering = false
  @State private var hasPushedCursor = false

  var body: some View {
    Button(action: action) {
      Text(label)
        .font(ShotPasteTypography.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .allowsTightening(true)
    }
    .buttonStyle(
      QuickAccessOverlayTextButtonStyle(
        isHovering: isHovering,
        isDestructive: isDestructive,
        isEnabled: isEnabled,
        reduceMotion: reduceMotion
      )
    )
    .onHover { hovering in
      guard isEnabled else {
        isHovering = false
        popCursorIfNeeded()
        return
      }
      withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
        isHovering = hovering
      }
      if hovering {
        if !hasPushedCursor {
          NSCursor.pointingHand.push()
          hasPushedCursor = true
        }
      } else {
        popCursorIfNeeded()
      }
    }
    .onDisappear {
      isHovering = false
      popCursorIfNeeded()
    }
  }

  private func popCursorIfNeeded() {
    guard hasPushedCursor else { return }
    NSCursor.pop()
    hasPushedCursor = false
  }
}

private struct QuickAccessOverlayTextButtonStyle: ButtonStyle {
  let isHovering: Bool
  let isDestructive: Bool
  let isEnabled: Bool
  let reduceMotion: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(isDestructive ? ShotPastePalette.danger : ShotPastePalette.text)
      .padding(.horizontal, 12)
      .frame(minHeight: 28)
      .background(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .fill(backgroundColor(isPressed: configuration.isPressed))
      )
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(
            isDestructive && isHovering ? ShotPastePalette.danger.opacity(0.35) : ShotPastePalette.border,
            lineWidth: 0.75
          )
      )
      .shadow(color: ShotPastePalette.contactShadow, radius: 3, x: 0, y: 1.5)
      .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.96 : 1.0)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
  }

  private func backgroundColor(isPressed: Bool) -> Color {
    guard isEnabled else {
      return ShotPastePalette.chrome.opacity(0.8)
    }
    if isDestructive {
      if isPressed { return ShotPastePalette.dangerSubtle.opacity(1.5) }
      return isHovering ? ShotPastePalette.dangerSubtle : ShotPastePalette.chrome
    }
    if isPressed {
      return ShotPastePalette.pressed
    }
    return isHovering ? ShotPastePalette.hover : ShotPastePalette.chrome
  }
}
