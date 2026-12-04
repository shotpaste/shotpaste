//
//  QuickAccessStackView.swift
//  ShotPaste
//
//  Vertical stacked container view for quick access cards
//

import SwiftUI

/// Displays a vertical stack of quick access cards, bottom-aligned in fixed-size panel
struct QuickAccessStackView: View {
  @ObservedObject var manager: QuickAccessManager
  @Environment(\.accessibilityReduceMotion) var reduceMotion

  var body: some View {
    let visibleItems = manager.items.filter { !(manager.hideCardWhenWindowOpen && $0.isWindowOpen) }
    let isTopAligned = manager.position.isTopSide

    VStack(spacing: QuickAccessLayout.cardSpacing) {
      if !isTopAligned {
        Spacer(minLength: 0)
      }
      ForEach(visibleItems) { item in
        QuickAccessCardView(
          item: item,
          manager: manager,
          onHover: nil
        )
        .id(item.id)
        .transition(cardTransition(for: item, isTopAligned: isTopAligned))
      }
      if isTopAligned {
        Spacer(minLength: 0)
      }
    }
    .frame(width: QuickAccessLayout.scaledCardWidth(manager.overlayScale))
    .padding(QuickAccessLayout.containerPadding)
    .animation(
      ShotPasteMotion.resolve(ShotPasteMotion.gentleSpring, reduceMotion: reduceMotion),
      value: visibleItems.count
    )
  }

  private func cardTransition(for _: QuickAccessItem, isTopAligned: Bool) -> AnyTransition {
    if reduceMotion {
      return .opacity
    }

    switch manager.animationStyle {
    case .scale:
      let anchor: UnitPoint = isTopAligned ? .top : .bottom
      return .asymmetric(
        insertion: .scale(scale: 0.9, anchor: anchor).combined(with: .opacity),
        removal: .scale(scale: 0.84, anchor: anchor).combined(with: .opacity)
      )
    case .slide:
      let edge: Edge = manager.position.isLeftSide ? .leading : .trailing
      return .asymmetric(
        insertion: .move(edge: edge).combined(with: .opacity),
        removal: .move(edge: edge).combined(with: .opacity)
      )
    }
  }
}
