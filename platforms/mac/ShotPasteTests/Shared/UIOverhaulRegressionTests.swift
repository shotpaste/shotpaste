//
//  UIOverhaulRegressionTests.swift
//  ShotPasteTests
//
//  Regression coverage for macOS UI & interaction overhaul invariants.
//

import AppKit
@testable import ShotPaste
import SwiftUI
import XCTest

@MainActor
final class UIOverhaulRegressionTests: XCTestCase {
  func testShotPasteMotion_respectsReduceMotion() {
    XCTAssertNotNil(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: false))
    XCTAssertNil(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: true))
    XCTAssertNil(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: true))
  }

  func testHistoryFloatingPanelController_offscreenFrameRecedesTowardNearestEdge() {
    let target = NSRect(x: 100, y: 200, width: 900, height: 500)

    let topOffscreen = HistoryFloatingPanelController.offscreenTransitionFrame(
      for: target,
      position: .topCenter
    )
    XCTAssertGreaterThan(topOffscreen.origin.y, target.origin.y)
    XCTAssertEqual(topOffscreen.size, target.size)

    let bottomOffscreen = HistoryFloatingPanelController.offscreenTransitionFrame(
      for: target,
      position: .bottomCenter
    )
    XCTAssertLessThan(bottomOffscreen.origin.y, target.origin.y)
    XCTAssertEqual(bottomOffscreen.size, target.size)

    let centerOffscreen = HistoryFloatingPanelController.offscreenTransitionFrame(
      for: target,
      position: .center
    )
    XCTAssertLessThan(centerOffscreen.origin.y, target.origin.y)
  }

  func testQuickAccessPosition_isTopSideFlagsTopCorners() {
    XCTAssertTrue(QuickAccessPosition.topLeft.isTopSide)
    XCTAssertTrue(QuickAccessPosition.topRight.isTopSide)
    XCTAssertFalse(QuickAccessPosition.bottomLeft.isTopSide)
    XCTAssertFalse(QuickAccessPosition.bottomRight.isTopSide)
  }

  func testQuickAccessPanel_topAlignedInteractiveRegionMatchesTopCardsOnly() {
    let panelHeight =
      QuickAccessLayout.scaledCardHeight(1) * 5
        + QuickAccessLayout.cardSpacing * 4
        + QuickAccessLayout.containerPadding * 2
    let panel = QuickAccessPanel(
      contentRect: NSRect(x: 100, y: 100, width: 204, height: panelHeight)
    )
    defer { panel.close() }

    panel.updatePassthroughRegion(itemCount: 1, scale: 1, isTopAligned: true)

    XCTAssertTrue(panel.containsInteractivePoint(NSPoint(x: 150, y: panel.frame.maxY - 20)))
    XCTAssertFalse(panel.containsInteractivePoint(NSPoint(x: 150, y: panel.frame.minY + 20)))
  }

  func testQuickAccessDragGhost_preservesAspectRatio() {
    let portrait = QuickAccessDragMonitorView.aspectPreservingDragSize(
      for: NSSize(width: 400, height: 800),
      maxDimension: 128
    )
    XCTAssertEqual(portrait.height, 128, accuracy: 0.5)
    XCTAssertEqual(portrait.width, 64, accuracy: 0.5)

    let landscape = QuickAccessDragMonitorView.aspectPreservingDragSize(
      for: NSSize(width: 1600, height: 900),
      maxDimension: 128
    )
    XCTAssertEqual(landscape.width, 128, accuracy: 0.5)
    XCTAssertEqual(landscape.height, 72, accuracy: 0.5)

    let fallback = QuickAccessDragMonitorView.aspectPreservingDragSize(
      for: .zero,
      maxDimension: 128
    )
    XCTAssertEqual(fallback, NSSize(width: 120, height: 75))
  }

  func testPreferencesNavigationState_switchesAcrossAllEightTabs() {
    let nav = PreferencesNavigationState.shared
    let original = nav.selectedTab
    defer { nav.selectedTab = original }

    let tabs: [PreferencesTab] = [
      .general, .capture, .quickAccess, .history, .agent, .shortcuts, .permissions, .advanced,
    ]
    XCTAssertEqual(Set(tabs).count, 8)
    for tab in tabs {
      nav.selectedTab = tab
      XCTAssertEqual(nav.selectedTab, tab)
    }
  }

  func testCrashReportAccessoryView_updatesLayerColorsAcrossAppearances() throws {
    let tempURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("shotpaste-ui-test-\(UUID().uuidString).zip")
    FileManager.default.createFile(atPath: tempURL.path, contents: Data("test".utf8))
    defer { try? FileManager.default.removeItem(at: tempURL) }

    let view = CrashReportAccessoryView(fileURL: tempURL)
    view.appearance = NSAppearance(named: .aqua)
    view.updateLayer()
    let lightBackground = view.layer?.backgroundColor

    view.appearance = NSAppearance(named: .darkAqua)
    view.updateLayer()
    let darkBackground = view.layer?.backgroundColor

    XCTAssertNotNil(lightBackground)
    XCTAssertNotNil(darkBackground)
    XCTAssertNotEqual(lightBackground, darkBackground)
  }
}
