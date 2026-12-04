//
//  AgentActivityWindow.swift
//  ShotPaste
//
//  Persistent, translucent Agent activity HUD. It shows the auditable action
//  trail rather than private model reasoning, and remains excluded from Agent
//  observations with the rest of ShotPaste's own windows.
//

import AppKit
import CoreGraphics
import SwiftUI

enum AgentActivityPanelPlacement {
  static let panelSize = CGSize(width: 390, height: 440)
  static let margin: CGFloat = 22

  static func frame(
    visibleFrame: CGRect,
    panelSize: CGSize = panelSize
  ) -> CGRect {
    let width = min(panelSize.width, max(1, visibleFrame.width - margin * 2))
    let height = min(panelSize.height, max(1, visibleFrame.height - margin * 2))
    return CGRect(
      x: visibleFrame.maxX - width - margin,
      y: visibleFrame.maxY - height - margin,
      width: width,
      height: height
    )
  }
}

@MainActor
final class AgentActivityWindowController {
  static let shared = AgentActivityWindowController()

  private var panel: AgentActivityPanel?
  private var targetDisplayID: CGDirectDisplayID?

  private init() {}

  var isVisible: Bool {
    panel?.isVisible == true
  }

  func show(
    coordinator: AgentSessionCoordinator,
    displayID: CGDirectDisplayID
  ) {
    targetDisplayID = displayID
    let panel = panel ?? makePanel(coordinator: coordinator)
    self.panel = panel
    position(panel, displayID: displayID)
    present(panel)
    DiagnosticLogger.shared.log(.info, .agent, "Agent activity window shown")
  }

  func showLast(coordinator: AgentSessionCoordinator) {
    guard coordinator.hasTrajectory || coordinator.isActive else { return }
    let panel = panel ?? makePanel(coordinator: coordinator)
    self.panel = panel
    if !panel.isVisible {
      position(panel, displayID: targetDisplayID)
    }
    present(panel)
    DiagnosticLogger.shared.log(.info, .agent, "Agent activity window restored")
  }

  func hide() {
    guard let panel, panel.isVisible else { return }
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if reduceMotion {
      panel.orderOut(nil)
    } else {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.14
        panel.animator().alphaValue = 0
      } completionHandler: {
        MainActor.assumeIsolated {
          panel.orderOut(nil)
          panel.alphaValue = 1
        }
      }
    }
    DiagnosticLogger.shared.log(.info, .agent, "Agent activity window hidden")
  }

  func shutdown() {
    panel?.close()
    panel = nil
    targetDisplayID = nil
  }

  private func makePanel(coordinator: AgentSessionCoordinator) -> AgentActivityPanel {
    let panel = AgentActivityPanel(
      contentRect: CGRect(origin: .zero, size: AgentActivityPanelPlacement.panelSize)
    )
    panel.onEscapeRequested = { [weak self] in
      self?.hide()
    }
    let view = AgentActivityHUDView(
      coordinator: coordinator,
      onHide: { [weak self] in self?.hide() },
      onResume: { coordinator.resume() },
      onStop: { AgentModeController.shared.stopImmediately() }
    )
    let hostingView = AgentActivityHostingView(rootView: view)
    hostingView.wantsLayer = true
    hostingView.layer?.backgroundColor = NSColor.clear.cgColor
    panel.contentView = hostingView
    return panel
  }

  private func position(
    _ panel: NSPanel,
    displayID: CGDirectDisplayID?
  ) {
    let screen = displayID.flatMap { requestedID in
      NSScreen.screens.first { $0.displayID == requestedID }
    } ?? screenContainingMouse() ?? NSScreen.main
    guard let screen else { return }
    panel.setFrame(
      AgentActivityPanelPlacement.frame(visibleFrame: screen.visibleFrame),
      display: false
    )
  }

  private func present(_ panel: NSPanel) {
    panel.appearance = ThemeManager.shared.nsAppearance
    guard !panel.isVisible else {
      panel.alphaValue = 1
      panel.orderFrontRegardless()
      return
    }
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      panel.alphaValue = 1
      panel.orderFrontRegardless()
      return
    }
    panel.alphaValue = 0
    panel.orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.16
      panel.animator().alphaValue = 1
    }
  }

  private func screenContainingMouse() -> NSScreen? {
    let mouseLocation = NSEvent.mouseLocation
    return NSScreen.screens.first { $0.frame.contains(mouseLocation) }
  }
}

private final class AgentActivityPanel: NSPanel {
  var onEscapeRequested: (() -> Void)?

  init(contentRect: CGRect) {
    super.init(
      contentRect: contentRect,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    level = .statusBar
    isFloatingPanel = true
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    isMovable = true
    isMovableByWindowBackground = true
    becomesKeyOnlyIfNeeded = true
    worksWhenModal = true
    animationBehavior = .utilityWindow
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    isReleasedWhenClosed = false
    appearance = ThemeManager.shared.nsAppearance
  }

  override var canBecomeKey: Bool {
    true
  }

  override var canBecomeMain: Bool {
    false
  }

  override func keyDown(with event: NSEvent) {
    if event.keyCode == 53 {
      onEscapeRequested?()
      return
    }
    super.keyDown(with: event)
  }
}

private final class AgentActivityHostingView: NSHostingView<AgentActivityHUDView> {
  override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
    true
  }
}

private struct AgentActivityHUDView: View {
  @ObservedObject var coordinator: AgentSessionCoordinator
  @ObservedObject private var themeManager = ThemeManager.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let onHide: () -> Void
  let onResume: () -> Void
  let onStop: () -> Void

  var body: some View {
    ZStack {
      AgentActivityVisualEffect(appearance: themeManager.nsAppearance)
      ShotPastePalette.chrome.opacity(0.68)
      VStack(spacing: 0) {
        header
        Divider().opacity(0.6)
        taskCard
        statusCard
        trajectoryHeader
        trajectory
        footer
      }
      .padding(14)
    }
    .clipShape(RoundedRectangle(cornerRadius: Size.radiusXl, style: .continuous))
    .overlay(
      ZStack {
        RoundedRectangle(cornerRadius: Size.radiusXl, style: .continuous)
          .strokeBorder(ShotPastePalette.border, lineWidth: 1)
        RoundedRectangle(cornerRadius: Size.radiusXl, style: .continuous)
          .inset(by: 0.75)
          .strokeBorder(ShotPastePalette.innerHighlight, lineWidth: 0.75)
      }
    )
    .frame(minWidth: 320, minHeight: 360)
    .preferredColorScheme(themeManager.systemAppearance)
  }

  private var header: some View {
    HStack(spacing: 9) {
      ZStack {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .fill(ShotPastePalette.accentSubtle)
          .frame(width: 26, height: 26)
        Image(systemName: "cursorarrow.motionlines")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(ShotPastePalette.accent)
      }
      Text(L10n.Agent.activityTitle)
        .font(ShotPasteTypography.headline)
        .foregroundStyle(ShotPastePalette.text)
      if coordinator.phase == .paused {
        StatusBadge(label: L10n.Agent.activityEventPaused, tint: ShotPastePalette.warning)
      } else if coordinator.phase.isRunning {
        Text(L10n.Agent.activityLive)
          .font(ShotPasteTypography.badge)
          .foregroundStyle(.white)
          .padding(.horizontal, 8)
          .padding(.vertical, 3)
          .background(ShotPastePalette.action, in: Capsule())
      }
      Spacer()
      Button(action: onHide) {
        Image(systemName: "xmark")
          .font(.system(size: 11, weight: .semibold))
      }
      .buttonStyle(ShotPasteIconButtonStyle(size: 26, cornerRadius: 13))
      .help(L10n.Agent.hideActivity)
      .accessibilityLabel(L10n.Agent.hideActivity)
    }
    .padding(.bottom, 10)
  }

  private var taskCard: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(L10n.Agent.activityTask)
        .font(ShotPasteTypography.badge)
        .foregroundStyle(ShotPastePalette.secondaryText)
        .textCase(.uppercase)
      Text(coordinator.taskSummary ?? L10n.Agent.activityWaitingForTask)
        .font(ShotPasteTypography.subheadline)
        .foregroundStyle(ShotPastePalette.text)
        .lineLimit(3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(10)
    .background(ShotPastePalette.card, in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .strokeBorder(ShotPastePalette.border, lineWidth: 1)
    )
    .padding(.top, 10)
  }

  private var statusCard: some View {
    HStack(alignment: .top, spacing: 9) {
      statusIndicator
        .frame(width: 18, height: 18)
      VStack(alignment: .leading, spacing: 3) {
        Text(displayStatus)
          .font(ShotPasteTypography.subheadline)
          .fontWeight(.semibold)
          .foregroundStyle(statusColor)
          .lineLimit(3)
        if coordinator.isActive {
          Text(L10n.Agent.activityInputPauseHint)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.secondaryText)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 9)
  }

  @ViewBuilder
  private var statusIndicator: some View {
    if coordinator.phase.isRunning, coordinator.phase != .paused {
      ProgressView()
        .controlSize(.small)
        .tint(ShotPastePalette.accent)
    } else {
      Image(systemName: statusSymbol)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(statusColor)
    }
  }

  private var trajectoryHeader: some View {
    HStack {
      Text(L10n.Agent.activityTimeline)
        .font(ShotPasteTypography.caption)
        .fontWeight(.semibold)
        .foregroundStyle(ShotPastePalette.secondaryText)
      Spacer()
      Text("\(coordinator.trajectoryEvents.count)")
        .font(ShotPasteTypography.monoSmall)
        .monospacedDigit()
        .foregroundStyle(ShotPastePalette.secondaryText)
    }
    .padding(.bottom, 6)
  }

  private var trajectory: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if coordinator.trajectoryEvents.isEmpty {
            Text(L10n.Agent.activityNoEvents)
              .font(ShotPasteTypography.caption)
              .foregroundStyle(ShotPastePalette.secondaryText)
              .frame(maxWidth: .infinity, alignment: .center)
              .padding(.vertical, 26)
          } else {
            let count = coordinator.trajectoryEvents.count
            ForEach(Array(coordinator.trajectoryEvents.enumerated()), id: \.offset) { index, event in
              AgentActivityEventRow(event: event, isLast: index == count - 1)
                .id(index)
            }
          }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
      }
      .frame(maxHeight: .infinity)
      .onAppear {
        scrollToLatest(proxy)
      }
      .onChange(of: coordinator.trajectoryEvents.count) { _ in
        scrollToLatest(proxy)
      }
    }
    .background(ShotPastePalette.surfaceSubtle, in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .strokeBorder(ShotPastePalette.border, lineWidth: 1)
    )
  }

  private var footer: some View {
    HStack(spacing: 8) {
      Text(L10n.Agent.activityAuditNote)
        .font(ShotPasteTypography.caption)
        .foregroundStyle(ShotPastePalette.secondaryText)
        .lineLimit(2)
      Spacer(minLength: 6)
      if coordinator.canResume {
        Button(L10n.Agent.resumeAgent, action: onResume)
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
          .tint(ShotPastePalette.action)
      }
      if coordinator.isActive {
        Button(L10n.Agent.activityStop, role: .destructive, action: onStop)
          .buttonStyle(.bordered)
          .controlSize(.small)
          .foregroundStyle(ShotPastePalette.danger)
      }
    }
    .padding(.top, 10)
  }

  private var displayStatus: String {
    guard let lastEvent = coordinator.trajectoryEvents.last else {
      return coordinator.statusMessage
    }
    switch lastEvent.kind {
    case .stopped:
      return L10n.Agent.stoppedStatus
    default:
      return coordinator.statusMessage
    }
  }

  private var statusSymbol: String {
    switch coordinator.phase {
    case .paused:
      "pause.circle.fill"
    case .completed:
      "checkmark.circle.fill"
    case .failed:
      "exclamationmark.triangle.fill"
    default:
      coordinator.trajectoryEvents.last?.kind == .stopped
        ? "stop.circle.fill"
        : "circle.fill"
    }
  }

  private var statusColor: Color {
    switch coordinator.phase {
    case .paused:
      ShotPastePalette.warning
    case .completed:
      ShotPastePalette.success
    case .failed:
      ShotPastePalette.danger
    default:
      coordinator.trajectoryEvents.last?.kind == .stopped ? ShotPastePalette.secondaryText : ShotPastePalette.accent
    }
  }

  private func scrollToLatest(_ proxy: ScrollViewProxy) {
    guard !coordinator.trajectoryEvents.isEmpty else { return }
    DispatchQueue.main.async {
      withAnimation(ShotPasteMotion.resolve(.easeOut(duration: 0.16), reduceMotion: reduceMotion)) {
        proxy.scrollTo(coordinator.trajectoryEvents.count - 1, anchor: .bottom)
      }
    }
  }
}

private struct AgentActivityEventRow: View {
  let event: AgentAuditEvent
  var isLast: Bool = false

  private var presentation: AgentActivityEventPresentation {
    AgentActivityEventPresentation(event: event)
  }

  var body: some View {
    HStack(alignment: .top, spacing: 9) {
      VStack(spacing: 0) {
        ZStack {
          Circle()
            .fill(toneColor.opacity(0.15))
            .frame(width: 24, height: 24)
          Image(systemName: presentation.symbolName)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(toneColor)
        }
        if !isLast {
          Rectangle()
            .fill(ShotPastePalette.border)
            .frame(width: 1)
            .frame(maxHeight: .infinity)
            .padding(.top, 2)
        }
      }
      VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .firstTextBaseline) {
          Text(presentation.title)
            .font(ShotPasteTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(ShotPastePalette.text)
          Spacer()
          Text(event.timestamp, style: .time)
            .font(ShotPasteTypography.monoSmall)
            .monospacedDigit()
            .foregroundStyle(ShotPastePalette.secondaryText)
        }
        if let detail = presentation.detail, !detail.isEmpty {
          Text(detail)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .lineLimit(3)
        }
      }
      .padding(.bottom, isLast ? 2 : 10)
    }
    .padding(.horizontal, 8)
    .padding(.top, 4)
  }

  private var toneColor: Color {
    switch presentation.tone {
    case .neutral: ShotPastePalette.secondaryText
    case .active: ShotPastePalette.accent
    case .success: ShotPastePalette.success
    case .warning: ShotPastePalette.warning
    case .failure: ShotPastePalette.danger
    }
  }
}

struct AgentActivityEventPresentation: Equatable {
  enum Tone: Equatable {
    case neutral
    case active
    case success
    case warning
    case failure
  }

  let title: String
  let detail: String?
  let symbolName: String
  let tone: Tone

  init(event: AgentAuditEvent) {
    switch event.kind {
    case .sessionStarted:
      title = L10n.Agent.activityEventStarted
      detail = event.metadata["application"]
      symbolName = "play.fill"
      tone = .active
    case .observation:
      title = L10n.Agent.activityEventObserved
      let accessibilityCount = Int(event.metadata["axElements"] ?? "") ?? 0
      let ocrCount = Int(event.metadata["ocrLines"] ?? "") ?? 0
      detail = L10n.Agent.activityObservationDetail(accessibilityCount, ocrCount)
      symbolName = "eye.fill"
      tone = .neutral
    case .modelDecision:
      title = L10n.Agent.activityEventPlanned
      detail = event.message
      symbolName = "brain.head.profile"
      tone = .active
    case .policyApproval:
      title = L10n.Agent.activityEventApproved
      detail = event.message
      symbolName = "checkmark.shield.fill"
      tone = .success
    case .policyDenial:
      title = L10n.Agent.activityEventDenied
      detail = event.message
      symbolName = "hand.raised.fill"
      tone = .warning
    case .actionResult:
      let succeeded = event.metadata["status"] == "success"
      title = succeeded
        ? L10n.Agent.activityEventActionSucceeded
        : L10n.Agent.activityEventActionFailed
      detail = event.message
      symbolName = succeeded ? "checkmark.circle.fill" : "xmark.circle.fill"
      tone = succeeded ? .success : .failure
    case .userResponse:
      title = L10n.Agent.activityEventUserAnswered
      detail = nil
      symbolName = "person.crop.circle.badge.checkmark"
      tone = .neutral
    case .paused:
      title = L10n.Agent.activityEventPaused
      detail = nil
      symbolName = "pause.fill"
      tone = .warning
    case .resumed:
      title = L10n.Agent.activityEventResumed
      detail = nil
      symbolName = "play.fill"
      tone = .active
    case .completed:
      title = L10n.Agent.activityEventCompleted
      detail = event.message
      symbolName = "checkmark.circle.fill"
      tone = .success
    case .failed:
      title = L10n.Agent.activityEventFailed
      detail = event.message
      symbolName = "exclamationmark.triangle.fill"
      tone = .failure
    case .stopped:
      title = L10n.Agent.activityEventStopped
      detail = nil
      symbolName = "stop.fill"
      tone = .neutral
    }
  }
}

private struct AgentActivityVisualEffect: NSViewRepresentable {
  let appearance: NSAppearance?

  func makeNSView(context _: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = .hudWindow
    view.blendingMode = .behindWindow
    view.state = .active
    view.appearance = appearance
    return view
  }

  func updateNSView(_ view: NSVisualEffectView, context _: Context) {
    view.material = .hudWindow
    view.blendingMode = .behindWindow
    view.state = .active
    view.appearance = appearance
    view.window?.appearance = appearance
  }
}
