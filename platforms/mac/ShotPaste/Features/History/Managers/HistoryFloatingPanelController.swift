//
//  HistoryFloatingPanelController.swift
//  ShotPaste
//
//  Controller for managing the floating history panel lifecycle
//

import AppKit
import Foundation
import SwiftUI

/// Manages the floating history panel with animated transitions
@MainActor
final class HistoryFloatingPanelController {
  var onPanelDidResignKey: (() -> Void)?

  private enum VisibilityState {
    case hidden
    case showing
    case visible
    case hiding
  }

  private struct Presentation {
    let content: AnyView
    let size: CGSize
    let position: HistoryPanelPosition
    let cornerRadius: CGFloat
  }

  private var panel: HistoryFloatingPanel?
  private weak var containerView: HistoryFloatingContainerView?
  private var position: HistoryPanelPosition = .topCenter
  private let padding: CGFloat = 20
  private var state: VisibilityState = .hidden
  private var pendingPresentation: Presentation?
  private var pendingHide = false
  private var shouldRefocusAfterShow = false
  private var reduceMotion: Bool {
    NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }

  /// Show SwiftUI content in floating panel with a soft fade + slide animation.
  func show(
    _ content: some View,
    size: CGSize,
    position: HistoryPanelPosition,
    cornerRadius: CGFloat
  ) {
    requestShow(
      Presentation(
        content: AnyView(content),
        size: size,
        position: position,
        cornerRadius: cornerRadius
      )
    )
  }

  /// Update panel position
  func updatePosition(_ newPosition: HistoryPanelPosition) {
    position = newPosition
    repositionPanel()
  }

  /// Hide panel with fade animation
  func hide() {
    pendingPresentation = nil

    switch state {
    case .hidden, .hiding:
      return
    case .showing:
      pendingHide = true
    case .visible:
      performHide()
    }
  }

  /// Check if panel is onscreen or transitioning.
  var isVisible: Bool {
    state != .hidden
  }

  /// Check if panel is intended to stay open.
  var isPresenting: Bool {
    state == .showing || state == .visible
  }

  /// The panel can briefly resign key while the capture overlay restores the
  /// previously active application. Treat that focus churn as part of the
  /// presentation transition instead of as an outside-click dismissal.
  var isShowing: Bool {
    state == .showing
  }

  func refocusAfterPresentation() {
    guard state == .showing else {
      focusPanel()
      return
    }
    shouldRefocusAfterShow = true
  }

  func focusPanel() {
    guard let panel else { return }
    // Avoid re-activating the app for this non-activating panel; doing so can
    // churn focus and destabilize the expanded history scroll position.
    guard !panel.isKeyWindow else { return }
    panel.makeKeyAndOrderFront(nil)
  }

  private func requestShow(_ presentation: Presentation) {
    pendingHide = false

    switch state {
    case .hidden:
      performShow(presentation)
    case .showing:
      pendingPresentation = presentation
    case .visible:
      applyPresentation(presentation, animated: !reduceMotion)
    case .hiding:
      pendingPresentation = presentation
    }
  }

  private func performShow(_ presentation: Presentation) {
    shouldRefocusAfterShow = false
    position = presentation.position
    let targetFrame = frame(for: presentation.size, position: presentation.position)
    let panel = HistoryFloatingPanel(contentRect: targetFrame)
    panel.onDidResignKey = { [weak self] in
      self?.handlePanelDidResignKey()
    }
    installContent(
      presentation.content,
      on: panel,
      size: presentation.size,
      cornerRadius: presentation.cornerRadius
    )

    self.panel = panel
    state = .showing

    if reduceMotion {
      panel.alphaValue = 0
      panel.setFrame(targetFrame, display: false)
      panel.makeKeyAndOrderFront(nil)
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.18
        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
        panel.animator().alphaValue = 1
      } completionHandler: { [weak self] in
        MainActor.assumeIsolated {
          self?.finishShow()
        }
      }
      return
    }

    panel.alphaValue = 0
    panel.setFrame(transitionFrame(for: targetFrame, isShowing: true), display: false)
    panel.makeKeyAndOrderFront(nil)

    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.22
      context.timingFunction = CAMediaTimingFunction(
        controlPoints: 0.22, 1.0, 0.36, 1.0
      )
      panel.animator().setFrame(targetFrame, display: true)
      panel.animator().alphaValue = 1
    } completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        self?.finishShow()
      }
    }
  }

  private func finishShow() {
    state = .visible

    if pendingHide {
      pendingHide = false
      shouldRefocusAfterShow = false
      performHide()
      return
    }

    if let pendingPresentation {
      self.pendingPresentation = nil
      requestShow(pendingPresentation)
    }

    if shouldRefocusAfterShow {
      shouldRefocusAfterShow = false
      focusPanel()
    }
  }

  private func performHide() {
    guard let panel else {
      state = .hidden
      return
    }

    shouldRefocusAfterShow = false
    state = .hiding
    let targetFrame = reduceMotion ? panel.frame : transitionFrame(for: panel.frame, isShowing: false)

    NSAnimationContext.runAnimationGroup { context in
      context.duration = reduceMotion ? 0.14 : 0.18
      context.timingFunction = CAMediaTimingFunction(name: .easeIn)
      if !reduceMotion {
        panel.animator().setFrame(targetFrame, display: true)
      }
      panel.animator().alphaValue = 0
    } completionHandler: { [weak self] in
      panel.close()
      MainActor.assumeIsolated {
        self?.panel = nil
        self?.state = .hidden
        self?.resumePendingPresentationIfNeeded()
      }
    }
  }

  private func resumePendingPresentationIfNeeded() {
    guard let pendingPresentation else { return }
    self.pendingPresentation = nil
    performShow(pendingPresentation)
  }

  private func applyPresentation(_ presentation: Presentation, animated: Bool) {
    guard let panel else { return }
    position = presentation.position
    updatePanelChrome(on: panel, cornerRadius: presentation.cornerRadius)

    let targetFrame = frame(for: presentation.size, position: presentation.position)
    if animated {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.18
        context.timingFunction = CAMediaTimingFunction(
          controlPoints: 0.2, 0.9, 0.3, 1.0
        )
        panel.animator().setFrame(targetFrame, display: true)
      }
    } else {
      panel.setFrame(targetFrame, display: true)
    }
  }

  private func installContent(
    _ content: AnyView,
    on panel: HistoryFloatingPanel,
    size: CGSize,
    cornerRadius: CGFloat
  ) {
    let hostingView = NSHostingView(rootView: content)
    hostingView.translatesAutoresizingMaskIntoConstraints = false
    hostingView.wantsLayer = true
    hostingView.layer?.backgroundColor = NSColor.clear.cgColor

    let containerView = HistoryFloatingContainerView()
    containerView.frame = NSRect(origin: .zero, size: size)
    containerView.autoresizingMask = [.width, .height]
    containerView.cornerRadius = cornerRadius
    containerView.addSubview(hostingView)

    NSLayoutConstraint.activate([
      hostingView.topAnchor.constraint(equalTo: containerView.topAnchor),
      hostingView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
      hostingView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
      hostingView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
    ])

    panel.contentView = containerView
    self.containerView = containerView
    updatePanelChrome(on: panel, cornerRadius: cornerRadius)
  }

  private func updatePanelChrome(on panel: HistoryFloatingPanel, cornerRadius: CGFloat) {
    panel.appearance = ThemeManager.shared.nsAppearance
    containerView?.cornerRadius = cornerRadius
    panel.applyCornerRadius(cornerRadius)
    panel.invalidateShadow()
  }

  private func frame(for size: CGSize, position: HistoryPanelPosition) -> NSRect {
    let screen = ScreenUtility.activeScreen()
    let origin = position.calculateOrigin(for: size, on: screen, padding: padding)
    return NSRect(origin: origin, size: size)
  }

  private func transitionFrame(for targetFrame: NSRect, isShowing _: Bool) -> NSRect {
    Self.offscreenTransitionFrame(for: targetFrame, position: position)
  }

  /// Computes the edge-retracted transition frame used for both show-start and hide-end
  /// so top panels slide down on show / back up on hide and bottom panels slide up on show / back down on hide.
  static func offscreenTransitionFrame(
    for targetFrame: NSRect,
    position: HistoryPanelPosition
  ) -> NSRect {
    let deltaY: CGFloat = switch position {
    case .topCenter:
      18
    case .bottomCenter:
      -18
    case .center:
      -10
    }
    var frame = targetFrame
    frame.origin.y += deltaY
    return frame
  }

  private func handlePanelDidResignKey() {
    guard state == .showing || state == .visible else { return }
    onPanelDidResignKey?()
  }

  private func repositionPanel() {
    guard let panel, state != .hiding else { return }
    let size = panel.frame.size
    let screen = ScreenUtility.activeScreen()
    let origin = position.calculateOrigin(for: size, on: screen, padding: padding)

    if reduceMotion {
      panel.setFrameOrigin(origin)
    } else {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.25
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        panel.animator().setFrameOrigin(origin)
      }
    }
  }
}

@MainActor
private final class HistoryFloatingContainerView: NSVisualEffectView {
  private var defaultsObserver: NSObjectProtocol?
  var cornerRadius: CGFloat = NSWindow.defaultCornerRadius {
    didSet {
      applyStyle()
    }
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    configureLayer()
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  deinit {
    if let defaultsObserver {
      NotificationCenter.default.removeObserver(defaultsObserver)
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    applyStyle()
  }

  private func configureLayer() {
    state = .active
    blendingMode = .behindWindow
    wantsLayer = true
    defaultsObserver = NotificationCenter.default.addObserver(
      forName: UserDefaults.didChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor [weak self] in
        self?.scheduleApplyStyle()
      }
    }
    applyStyle()
  }

  private var isApplyStyleScheduled = false

  /// Coalesce bursts of UserDefaults changes (e.g. slider drags) into one style
  /// application per runloop instead of a Task per notification (see issue #335).
  private func scheduleApplyStyle() {
    guard !isApplyStyleScheduled else { return }
    isApplyStyleScheduled = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      isApplyStyleScheduled = false
      applyStyle()
    }
  }

  private func applyStyle() {
    let style = HistoryBackgroundStyle.currentStoredStyle()
    appearance = ThemeManager.shared.nsAppearance
    window?.appearance = ThemeManager.shared.nsAppearance
    layer?.cornerRadius = cornerRadius
    layer?.cornerCurve = .continuous
    layer?.masksToBounds = true

    switch style {
    case .hud:
      blendingMode = .behindWindow
      material = .hudWindow
      layer?.backgroundColor = resolvedHUDBackgroundColor.cgColor
    case .solid:
      blendingMode = .withinWindow
      material = .contentBackground
      layer?.backgroundColor = resolvedSolidBackgroundColor.cgColor
    }
  }

  private var resolvedHUDBackgroundColor: NSColor {
    switch effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) {
    case .darkAqua:
      NSColor(
        srgbRed: 0.07,
        green: 0.08,
        blue: 0.11,
        alpha: 0.12
      )
    default:
      NSColor(
        srgbRed: 1.0,
        green: 1.0,
        blue: 1.0,
        alpha: 0.14
      )
    }
  }

  private var resolvedSolidBackgroundColor: NSColor {
    WindowSurfacePalette.backgroundColor(for: effectiveAppearance)
  }
}
