//
//  KeyCapView.swift
//  ShotPaste
//
//  macOS-native keycap rendering for keyboard shortcuts
//

import SwiftUI

/// Renders a single keyboard key as a raised tactile keycap pill
struct KeyCapView: View {
  let symbol: String
  var fontSize: CGFloat = 12
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Text(symbol)
      .font(.system(size: fontSize, weight: .semibold, design: .rounded))
      .foregroundStyle(ShotPastePalette.text)
      .frame(minWidth: max(22, fontSize + 11), minHeight: max(20, fontSize + 10))
      .padding(.horizontal, 6)
      .background(
        RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
          .fill(ShotPastePalette.card)
          .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08),
            radius: 0.75,
            x: 0,
            y: 1
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
          .strokeBorder(ShotPastePalette.innerHighlight, lineWidth: 0.5)
          .padding(0.5)
      )
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
          .strokeBorder(ShotPastePalette.border, lineWidth: 1)
      )
  }
}

/// Renders an array of key parts as keycap pills separated by subtle spacing
struct KeyCapGroupView: View {
  let parts: [String]
  var fontSize: CGFloat = 12

  var body: some View {
    HStack(spacing: 3) {
      ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
        KeyCapView(symbol: part, fontSize: fontSize)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(parts.joined(separator: " + "))
  }
}

#Preview("KeyCap Group") {
  VStack(spacing: 16) {
    KeyCapGroupView(parts: ["⌘", "⇧", "3"])
    KeyCapGroupView(parts: ["⌃", "Y"])
    KeyCapGroupView(parts: ["⌥", "⌘", "A"])
    KeyCapView(symbol: "R")
  }
  .padding(32)
}
