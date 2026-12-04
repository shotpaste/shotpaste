//
//  QuickAccessIconButton.swift
//  ShotPaste
//
//  Reusable icon button with hover effect and cursor state for quick access cards
//

import AppKit
import SwiftUI

/// Icon button with hover effect, tactile press scale, and pointer cursor for card action buttons
struct QuickAccessIconButton: View {
  let icon: String
  let action: () -> Void
  var helpText: String?
  var isDestructive: Bool? = nil

  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovering = false
  @State private var hasPushedCursor = false

  private var resolvedDestructive: Bool {
    isDestructive ?? icon.contains("trash")
  }

  var body: some View {
    Button(action: {
      guard isEnabled else { return }
      action()
    }) {
      Image(systemName: icon)
        .font(.system(size: 11, weight: .semibold))
    }
    .buttonStyle(
      QuickAccessCornerButtonStyle(
        isHovering: isHovering,
        isDestructive: resolvedDestructive,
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
    .if(helpText != nil) { view in
      view.help(helpText!)
        .accessibilityLabel(helpText!)
    }
  }

  private func popCursorIfNeeded() {
    guard hasPushedCursor else { return }
    NSCursor.pop()
    hasPushedCursor = false
  }
}

private struct QuickAccessCornerButtonStyle: ButtonStyle {
  let isHovering: Bool
  let isDestructive: Bool
  let isEnabled: Bool
  let reduceMotion: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(isDestructive ? ShotPastePalette.danger : ShotPastePalette.text)
      .frame(width: 24, height: 24)
      .background(
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .fill(backgroundColor(isPressed: configuration.isPressed))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .strokeBorder(
            isDestructive && isHovering ? ShotPastePalette.danger.opacity(0.35) : ShotPastePalette.border,
            lineWidth: 0.75
          )
      )
      .shadow(color: ShotPastePalette.contactShadow, radius: 2, x: 0, y: 1)
      .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.9 : 1.0)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
  }

  private func backgroundColor(isPressed: Bool) -> Color {
    if !isEnabled {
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
