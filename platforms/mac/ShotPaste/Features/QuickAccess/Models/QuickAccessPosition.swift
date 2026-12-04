//
//  QuickAccessPosition.swift
//  ShotPaste
//
//  Screen corner positions for quick access panel placement
//

import AppKit
import Foundation

/// Screen corner positions for quick access screenshot panel
enum QuickAccessPosition: String, CaseIterable, Codable {
  case topLeft
  case topRight
  case bottomLeft
  case bottomRight

  /// Calculate origin point for panel placement
  func calculateOrigin(for size: CGSize, on screen: NSScreen, padding: CGFloat = 20) -> CGPoint {
    let frame = screen.visibleFrame

    switch self {
    case .topLeft:
      return CGPoint(x: frame.minX + padding, y: frame.maxY - size.height - padding)
    case .topRight:
      return CGPoint(x: frame.maxX - size.width - padding, y: frame.maxY - size.height - padding)
    case .bottomLeft:
      return CGPoint(x: frame.minX + padding, y: frame.minY + padding)
    case .bottomRight:
      return CGPoint(x: frame.maxX - size.width - padding, y: frame.minY + padding)
    }
  }

  /// Display name for UI
  var displayName: String {
    switch self {
    case .topLeft: L10n.KeystrokePosition.topLeft
    case .topRight: L10n.KeystrokePosition.topRight
    case .bottomLeft: L10n.KeystrokePosition.bottomLeft
    case .bottomRight: L10n.KeystrokePosition.bottomRight
    }
  }

  /// Check if position is on left side of screen
  var isLeftSide: Bool {
    self == .topLeft || self == .bottomLeft
  }

  /// Check if position is anchored to the top edge of screen
  var isTopSide: Bool {
    self == .topLeft || self == .topRight
  }

  // MARK: - Animation Support

  /// Calculate off-screen origin for slide-in animation
  /// Panel starts off-screen and slides into view from the edge
  func offscreenOrigin(for size: CGSize, on screen: NSScreen, padding: CGFloat = 20) -> CGPoint {
    let frame = screen.visibleFrame
    let offscreenMargin: CGFloat = 50 // Extra margin to ensure fully off-screen

    switch self {
    case .topLeft:
      return CGPoint(
        x: frame.minX - size.width - offscreenMargin,
        y: frame.maxY - size.height - padding
      )
    case .topRight:
      return CGPoint(
        x: frame.maxX + offscreenMargin,
        y: frame.maxY - size.height - padding
      )
    case .bottomLeft:
      return CGPoint(
        x: frame.minX - size.width - offscreenMargin,
        y: frame.minY + padding
      )
    case .bottomRight:
      return CGPoint(
        x: frame.maxX + offscreenMargin,
        y: frame.minY + padding
      )
    }
  }

  /// Swipe dismiss direction based on position (toward nearest edge)
  var dismissDirection: CGFloat {
    isLeftSide ? -1 : 1
  }
}
