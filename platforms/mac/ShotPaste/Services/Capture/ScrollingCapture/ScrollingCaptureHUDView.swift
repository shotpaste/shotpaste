//
//  ScrollingCaptureHUDView.swift
//  ShotPaste
//
//  SwiftUI content for the scrolling capture control HUD.
//

import SwiftUI

struct ScrollingCaptureHUDView: View {
  @ObservedObject var model: ScrollingCaptureSessionModel
  let onStart: () -> Void
  let onDone: () -> Void
  let onCancel: () -> Void
  @ObservedObject private var themeManager = ThemeManager.shared

  var body: some View {
    actionButtons
      .fixedSize(horizontal: true, vertical: false)
      .padding(6)
      .foregroundStyle(ShotPastePalette.text)
      .tint(ShotPastePalette.action)
      .background(ShotPastePanelBackground(cornerRadius: Size.radiusLg))
      .preferredColorScheme(themeManager.systemAppearance)
  }

  private var actionButtons: some View {
    HStack(spacing: 6) {
      if model.phase == .ready {
        Button(action: onStart) {
          Label(L10n.ScrollingCapture.startCapture, systemImage: "arrow.up.and.down")
            .font(ShotPasteTypography.selected)
        }
        .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: Size.radiusMd, horizontalPadding: 12, minHeight: 32))
        .disabled(!model.canStartCapture)

        iconButton(systemImage: "xmark", help: L10n.Common.cancel, isDestructive: true, action: onCancel)
      } else {
        iconButton(systemImage: "xmark", help: L10n.Common.cancel, isDestructive: true, action: onCancel)
          .disabled(!model.canCancelSession)

        iconButton(systemImage: "checkmark", help: L10n.Common.done, isProminent: true, action: onDone)
          .disabled(!model.canFinishCapture)
      }
    }
  }

  private func iconButton(
    systemImage: String,
    help: String,
    isProminent: Bool = false,
    isDestructive: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 13.5, weight: .semibold))
    }
    .buttonStyle(
      ShotPasteIconButtonStyle(
        size: 32,
        cornerRadius: Size.radiusMd,
        isProminent: isProminent,
        isDestructive: isDestructive
      )
    )
    .help(help)
    .accessibilityLabel(help)
  }
}

struct ScrollingCaptureAutoScrollView: View {
  @ObservedObject var model: ScrollingCaptureSessionModel
  let onToggleAutoScroll: () -> Void
  @ObservedObject private var themeManager = ThemeManager.shared
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: onToggleAutoScroll) {
      Label(
        model.isAutoScrolling ? L10n.ScrollingCapture.stopAutoScroll : L10n.ScrollingCapture.autoScroll,
        systemImage: model.isAutoScrolling ? "stop.circle.fill" : "play.circle.fill"
      )
      .font(ShotPasteTypography.subheadline)
      .lineLimit(1)
      .fixedSize(horizontal: true, vertical: false)
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 12)
    .padding(.vertical, 7)
    .foregroundStyle(model.isAutoScrolling ? Color.white : ShotPastePalette.text)
    .background {
      if model.isAutoScrolling {
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .fill(ShotPastePalette.action)
      } else {
        ShotPastePanelBackground(cornerRadius: Size.radiusMd)
          .overlay(
            RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
              .fill(isHovering ? ShotPastePalette.hover.opacity(0.6) : Color.clear)
          )
      }
    }
    .preferredColorScheme(themeManager.systemAppearance)
    .opacity(model.canToggleAutoScroll ? 1 : 0.55)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: model.isAutoScrolling)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .onHover { isHovering = $0 }
    .disabled(!model.canToggleAutoScroll)
    .help(model.isAutoScrolling ? L10n.ScrollingCapture.stopAutoScroll : L10n.ScrollingCapture.autoScroll)
  }
}
