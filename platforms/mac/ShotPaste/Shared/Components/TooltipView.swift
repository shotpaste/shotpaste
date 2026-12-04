//
//  TooltipView.swift
//  ShotPaste
//
//  Reusable .hint() View extension — shows a styled tooltip on hover with brief delay.
//  Supports inline (hover the view) and icon variants (e.g. info circle).
//

import SwiftUI

// MARK: - Public API

enum HintIconStyle {
  case info

  var systemImage: String {
    switch self {
    case .info: "info.circle"
    }
  }
}

enum HintVariant {
  /// Tooltip appears when hovering the view itself
  case inline
  /// Appends a small icon next to the view; tooltip appears on icon hover
  case icon(HintIconStyle)
}

extension View {
  /// Adds a hint tooltip to the view.
  func hint(_ text: String, variant: HintVariant = .inline) -> some View {
    modifier(HintModifier(text: text, variant: variant))
  }
}

// MARK: - Modifier

private struct HintModifier: ViewModifier {
  let text: String
  let variant: HintVariant

  @State private var isHovering = false
  @State private var isPopoverPresented = false
  @State private var hoverTask: DispatchWorkItem?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    switch variant {
    case .inline:
      content
        .onHover { handleHover($0) }
        .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
          HintPopoverContent(text: text)
        }
        .onDisappear { cancelPendingHover() }

    case .icon(let style):
      HStack(spacing: 5) {
        content

        Image(systemName: style.systemImage)
          .font(.system(size: 12, weight: .regular))
          .foregroundStyle(isHovering ? ShotPastePalette.accent : ShotPastePalette.secondaryText)
          .frame(width: 18, height: 18)
          .contentShape(Circle())
          .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
          .onHover { handleHover($0) }
          .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
            HintPopoverContent(text: text)
          }
          .accessibilityLabel(text)
      }
      .onDisappear { cancelPendingHover() }
    }
  }

  private func handleHover(_ hovering: Bool) {
    isHovering = hovering
    hoverTask?.cancel()
    hoverTask = nil

    if hovering {
      let workItem = DispatchWorkItem {
        if isHovering {
          isPopoverPresented = true
        }
      }
      hoverTask = workItem
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: workItem)
    } else {
      isPopoverPresented = false
    }
  }

  private func cancelPendingHover() {
    hoverTask?.cancel()
    hoverTask = nil
    isHovering = false
    isPopoverPresented = false
  }
}

// MARK: - Popover Content

private struct HintPopoverContent: View {
  let text: String

  var body: some View {
    Text(text)
      .font(ShotPasteTypography.caption)
      .foregroundStyle(ShotPastePalette.text)
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: 280, alignment: .leading)
  }
}
