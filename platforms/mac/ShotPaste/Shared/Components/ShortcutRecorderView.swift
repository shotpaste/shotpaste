//
//  ShortcutRecorderView.swift
//  ShotPaste
//
//  SwiftUI view for recording custom keyboard shortcuts
//

import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A view that allows users to record custom keyboard shortcuts
struct ShortcutRecorderView: View {
  let label: String
  let icon: String
  let description: String
  @Binding var shortcut: ShortcutConfig?
  let defaultShortcut: ShortcutConfig?
  let isEnabled: Binding<Bool>?
  let validationIssue: ShortcutValidationIssue?
  let onShortcutChanged: (ShortcutConfig?) -> Bool

  @State private var isRecording = false
  @State private var eventMonitor: Any?
  @State private var didSuspendGlobalShortcuts = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(
    label: String,
    icon: String = "command",
    description: String = "",
    shortcut: Binding<ShortcutConfig?>,
    defaultShortcut: ShortcutConfig? = nil,
    isEnabled: Binding<Bool>? = nil,
    validationIssue: ShortcutValidationIssue? = nil,
    onShortcutChanged: @escaping (ShortcutConfig?) -> Bool
  ) {
    self.label = label
    self.icon = icon
    self.description = description
    _shortcut = shortcut
    self.defaultShortcut = defaultShortcut
    self.isEnabled = isEnabled
    self.validationIssue = validationIssue
    self.onShortcutChanged = onShortcutChanged
  }

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.system(size: 16, weight: .regular))
        .foregroundStyle(ShotPastePalette.secondaryText)
        .frame(width: 28, height: 28)

      VStack(alignment: .leading, spacing: 2) {
        Text(label)
          .font(ShotPasteTypography.body)
          .foregroundStyle(ShotPastePalette.text)
        if !description.isEmpty {
          Text(description)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      Spacer(minLength: 8)

      Button {
        startRecording()
      } label: {
        if isRecording {
          HStack(spacing: 6) {
            Circle()
              .fill(ShotPastePalette.action)
              .frame(width: 6, height: 6)
            Text(L10n.ShortcutRecorder.pressKeys)
              .font(ShotPasteTypography.subheadline)
              .foregroundStyle(ShotPastePalette.accent)
          }
          .frame(minWidth: 108, minHeight: 24)
        } else if let shortcut {
          KeyCapGroupView(parts: shortcut.displayParts)
        } else {
          EmptyShortcutCTAView(title: L10n.PreferencesShortcuts.setShortcut)
        }
      }
      .buttonStyle(ShortcutKeycapButtonStyle(isRecording: isRecording))
      .shortcutValidationHighlight(issue: validationIssue)
      .disabled(!isInteractionEnabled)
      .help(isInteractionEnabled ? L10n.ShortcutRecorder.clickToRecord : L10n.ShortcutRecorder.turnOnToEdit)
      .accessibilityLabel(label)
      .accessibilityValue(
        isRecording
          ? L10n.ShortcutRecorder.pressKeys
          : (shortcut?.displayParts.joined(separator: " ") ?? L10n.PreferencesShortcuts.setShortcut)
      )

      ShortcutResetButton(
        isDisabled: !isInteractionEnabled || isRecording || shortcut == defaultShortcut,
        action: resetToDefault
      )

      if let toggleBinding {
        Toggle("", isOn: toggleBinding)
          .labelsHidden()
          .toggleStyle(.switch)
          .controlSize(.small)
          .accessibilityLabel(label)
          .accessibilityValue(toggleBinding.wrappedValue ? L10n.Common.on : L10n.Common.off)
      }
    }
    .padding(.vertical, 4)
    .opacity(rowOpacity)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: rowOpacity)
    .onChange(of: isInteractionEnabled) { newValue in
      if !newValue {
        stopRecording()
      }
    }
    .onDisappear {
      stopRecording()
    }
  }

  private var toggleBinding: Binding<Bool>? {
    guard let isEnabled else { return nil }
    return Binding(
      get: { isEnabled.wrappedValue },
      set: { isEnabled.wrappedValue = $0 }
    )
  }

  private var rowOpacity: Double {
    guard let isEnabled else { return 1 }
    return isEnabled.wrappedValue ? 1 : 0.58
  }

  private var isInteractionEnabled: Bool {
    isEnabled?.wrappedValue ?? true
  }

  private func resetToDefault() {
    if onShortcutChanged(defaultShortcut) {
      shortcut = defaultShortcut
    }
  }

  private func startRecording() {
    guard !isRecording, isInteractionEnabled else { return }
    isRecording = true
    KeyboardShortcutManager.shared.beginTemporaryShortcutSuppression()
    didSuspendGlobalShortcuts = true

    // Add local event monitor for key events
    eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      // Escape cancels recording
      if event.keyCode == UInt16(kVK_Escape) {
        stopRecording()
        return nil
      }

      // Backspace/Delete clears only the shortcut value. The row toggle is independent.
      if isClearShortcutEvent(event) {
        _ = onShortcutChanged(nil)
        stopRecording()
        return nil
      }

      // Try to create shortcut from event
      if let newShortcut = ShortcutConfig(from: event) {
        _ = onShortcutChanged(newShortcut)
        stopRecording()
        return nil
      }

      // Invalid shortcut (no modifier), keep recording
      return nil
    }
  }

  private func isClearShortcutEvent(_ event: NSEvent) -> Bool {
    switch Int(event.keyCode) {
    case kVK_Delete, kVK_ForwardDelete:
      event.modifierFlags
        .intersection([.command, .control, .option, .shift])
        .isEmpty
    default:
      false
    }
  }

  private func stopRecording() {
    isRecording = false
    if let monitor = eventMonitor {
      NSEvent.removeMonitor(monitor)
      eventMonitor = nil
    }
    if didSuspendGlobalShortcuts {
      KeyboardShortcutManager.shared.endTemporaryShortcutSuppression()
      didSuspendGlobalShortcuts = false
    }
  }
}

struct EmptyShortcutCTAView: View {
  let title: String
  var minWidth: CGFloat = 104

  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: "plus.circle")
        .font(.system(size: 11, weight: .semibold))
      Text(title)
        .font(ShotPasteTypography.subheadline)
    }
    .foregroundStyle(ShotPastePalette.accent)
    .frame(minWidth: minWidth, minHeight: 22)
  }
}

struct ShortcutResetButton: View {
  let isDisabled: Bool
  let action: () -> Void
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: action) {
      Image(systemName: "arrow.counterclockwise")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(isDisabled ? ShotPastePalette.secondaryText.opacity(0.4) : ShotPastePalette.secondaryText)
        .frame(width: 24, height: 24)
        .background(
          RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
            .fill(isHovering && !isDisabled ? ShotPastePalette.hover : Color.clear)
        )
    }
    .buttonStyle(.plain)
    .disabled(isDisabled)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .onHover { isHovering = $0 }
    .help(L10n.Common.resetToDefault)
    .accessibilityLabel(L10n.Common.resetToDefault)
  }
}

/// Interactive pill button style for keycap-based shortcut recorder
struct ShortcutKeycapButtonStyle: ButtonStyle {
  let isRecording: Bool
  var horizontalPadding: CGFloat = 7
  var verticalPadding: CGFloat = 4

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .padding(.horizontal, horizontalPadding)
      .padding(.vertical, verticalPadding)
      .background(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .fill(backgroundColor(isPressed: configuration.isPressed))
      )
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(borderColor, lineWidth: isRecording ? 1.5 : 1)
      )
      .contentShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
      .scaleEffect(configuration.isPressed && isEnabled && !reduceMotion ? 0.97 : 1.0)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isRecording)
      .onHover { isHovering = $0 }
  }

  private func backgroundColor(isPressed: Bool) -> Color {
    if isRecording { return ShotPastePalette.accentSubtle }
    if isPressed && isEnabled { return ShotPastePalette.pressed }
    if isHovering && isEnabled { return ShotPastePalette.hover }
    return Color.clear
  }

  private var borderColor: Color {
    if isRecording { return ShotPastePalette.accent }
    if isHovering && isEnabled { return ShotPastePalette.border }
    return Color.clear
  }
}

// MARK: - Validation Highlight + Popover

/// Lightweight coordinator ensuring only one validation popover is visible at a time.
@MainActor
enum ShortcutValidationPopoverCoordinator {
  private static var activeDismiss: (() -> Void)?
  private static var activeID: String?

  static func show(id: String, dismiss: @escaping () -> Void) {
    if activeID != id {
      activeDismiss?()
    }
    activeID = id
    activeDismiss = dismiss
  }

  static func clear(id: String) {
    guard activeID == id else { return }
    activeID = nil
    activeDismiss = nil
  }
}

/// Popover content for validation messages — styled with ShotPaste tokens.
private struct ShortcutValidationPopoverContent: View {
  let issue: ShortcutValidationIssue

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: iconName)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(accentColor)

      Text(issue.message)
        .font(ShotPasteTypography.subheadline)
        .foregroundStyle(ShotPastePalette.text)
        .lineLimit(3)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .frame(minWidth: 168, maxWidth: 280, alignment: .leading)
  }

  private var accentColor: Color {
    issue.severity == .error ? ShotPastePalette.danger : ShotPastePalette.warning
  }

  private var iconName: String {
    issue.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill"
  }
}

/// ViewModifier: red/amber pill highlight on keycap + macOS popover tooltip.
struct ShortcutValidationHighlightModifier: ViewModifier {
  let issue: ShortcutValidationIssue?

  @State private var showPopover = false
  @State private var dismissTask: DispatchWorkItem?
  @State private var instanceID = UUID().uuidString
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .background(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .fill(pillFill)
          .animation(ShotPasteMotion.resolve(ShotPasteMotion.standard, reduceMotion: reduceMotion), value: issue)
      )
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(pillBorder, lineWidth: 1)
          .animation(ShotPasteMotion.resolve(ShotPasteMotion.standard, reduceMotion: reduceMotion), value: issue)
      )
      .popover(
        isPresented: $showPopover,
        attachmentAnchor: .rect(.bounds),
        arrowEdge: .bottom
      ) {
        if let issue {
          ShortcutValidationPopoverContent(issue: issue)
        }
      }
      .onChange(of: issue) { newIssue in
        dismissTask?.cancel()
        if newIssue != nil {
          ShortcutValidationPopoverCoordinator.show(id: instanceID) { [self] in
            dismissTask?.cancel()
            showPopover = false
          }
          withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
            showPopover = true
          }
          let task = DispatchWorkItem { [self] in
            showPopover = false
            ShortcutValidationPopoverCoordinator.clear(id: instanceID)
          }
          dismissTask = task
          DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: task)
        } else {
          showPopover = false
          ShortcutValidationPopoverCoordinator.clear(id: instanceID)
        }
      }
      .onChange(of: showPopover) { isShowing in
        if !isShowing {
          ShortcutValidationPopoverCoordinator.clear(id: instanceID)
        }
      }
  }

  private var pillFill: Color {
    guard let issue else { return .clear }
    return issue.severity == .error
      ? ShotPastePalette.dangerSubtle
      : ShotPastePalette.warningSubtle
  }

  private var pillBorder: Color {
    guard let issue else { return .clear }
    return issue.severity == .error
      ? ShotPastePalette.danger.opacity(0.4)
      : ShotPastePalette.warning.opacity(0.4)
  }
}

extension View {
  func shortcutValidationHighlight(issue: ShortcutValidationIssue?) -> some View {
    modifier(ShortcutValidationHighlightModifier(issue: issue))
  }
}
