//
//  QuickAccessPinWindowView.swift
//  ShotPaste
//
//  Floating image-first surface for pinned screenshots.
//

import AppKit
import SwiftUI

struct QuickAccessPinWindowView: View {
  @ObservedObject private var themeManager = ThemeManager.shared
  @ObservedObject var state: QuickAccessPinWindowState

  let onClose: () -> Void
  let onZoomSizeChange: (CGSize) -> Void
  let onLockChanged: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isZoomPickerPresented = false
  @State private var isZoomHovering = false
  @State private var isDragHovering = false
  @State private var isDragActive = false

  private let cornerRadius = NSWindow.defaultCornerRadius
  private let dragHandleCornerRadius: CGFloat = 8
  private let controlInset: CGFloat = 12

  var body: some View {
    ZStack {
      screenshotImage
      chromeLayer
    }
    .frame(width: state.displaySize.width, height: state.displaySize.height)
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        .stroke(ShotPastePalette.border, lineWidth: 1)
    )
    .background(Color.clear)
    .preferredColorScheme(themeManager.systemAppearance)
  }

  private var screenshotImage: some View {
    Image(nsImage: state.image)
      .resizable()
      .aspectRatio(contentMode: .fit)
      .frame(width: state.displaySize.width, height: state.displaySize.height)
      .background(Color.black.opacity(0.03))
      .clipped()
      .opacity(state.isLocked && state.isMouseInside ? 0.18 : 1)
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: state.isMouseInside)
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: state.isLocked)
  }

  private var chromeLayer: some View {
    let showsUnlockedChrome = !state.isLocked && (state.isMouseInside || isZoomPickerPresented || isDragActive)
    let lockButtonOpacity: Double = if state.isLocked {
      state.isMouseInside ? 1 : 0.42
    } else {
      showsUnlockedChrome ? 1 : 0
    }

    return ZStack {
      unlockedControls
        .opacity(showsUnlockedChrome ? 1 : 0)
        .allowsHitTesting(!state.isLocked)

      lockButton
        .opacity(lockButtonOpacity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .padding(controlInset)
    }
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: showsUnlockedChrome)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: state.isLocked)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: state.isMouseInside)
  }

  private var unlockedControls: some View {
    ZStack {
      chromeButton(systemName: "xmark", help: L10n.PreferencesQuickAccess.unpinAction, action: onClose)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(controlInset)

      zoomMenu
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, controlInset)

      dragHandle
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, controlInset)
    }
  }

  private var lockButton: some View {
    chromeButton(
      systemName: state.isLocked ? "lock.fill" : "lock.open",
      help: state.isLocked ? L10n.QuickAccess.unlockPinnedWindow : L10n.QuickAccess.lockPinnedWindow,
      isActive: state.isLocked
    ) {
      state.isLocked.toggle()
      onLockChanged()
    }
  }

  private var zoomMenu: some View {
    Button {
      isZoomPickerPresented.toggle()
    } label: {
      HStack(spacing: 4) {
        Text("\(state.zoomPercent)%")
          .font(ShotPasteTypography.monoSmall)
          .monospacedDigit()
        Image(systemName: "chevron.down")
          .font(.system(size: 8.5, weight: .bold))
          .foregroundStyle(ShotPastePalette.secondaryText)
      }
      .foregroundStyle(ShotPastePalette.text)
      .padding(.horizontal, 10)
      .frame(height: 28)
      .background(
        Capsule(style: .continuous)
          .fill(isZoomHovering || isZoomPickerPresented ? ShotPastePalette.hover : ShotPastePalette.chrome)
      )
      .overlay(
        Capsule(style: .continuous)
          .strokeBorder(
            isZoomPickerPresented ? ShotPastePalette.accent : ShotPastePalette.border,
            lineWidth: 1
          )
      )
      .shotPasteFloatingShadow(radius: 6, y: 2)
    }
    .buttonStyle(.plain)
    .fixedSize(horizontal: true, vertical: false)
    .onHover { isZoomHovering = $0 }
    .popover(isPresented: $isZoomPickerPresented, arrowEdge: .top) {
      zoomPicker
        .preferredColorScheme(themeManager.systemAppearance)
    }
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isZoomHovering)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isZoomPickerPresented)
    .help(L10n.QuickAccess.zoomPinnedWindow)
    .accessibilityLabel(L10n.QuickAccess.zoomPinnedWindow)
  }

  private var zoomPicker: some View {
    VStack(spacing: 4) {
      ForEach(state.zoomMenuPercents, id: \.self) { percent in
        PinWindowZoomOptionButton(
          title: "\(percent)%",
          isSelected: percent == state.zoomPercent
        ) {
          onZoomSizeChange(state.setZoomPercent(percent))
          isZoomPickerPresented = false
        }
      }

      Divider()
        .padding(.vertical, 2)

      PinWindowZoomOptionButton(
        title: L10n.QuickAccess.fitPinnedWindow,
        systemImage: "arrow.down.right.and.arrow.up.left",
        isSelected: state.zoomPercent == 100
      ) {
        onZoomSizeChange(state.resetZoom())
        isZoomPickerPresented = false
      }
    }
    .padding(PinWindowZoomPickerMetrics.contentInset)
    .frame(width: PinWindowZoomPickerMetrics.width)
  }

  private var dragHandle: some View {
    QuickAccessPinDragHandleView(
      fileURL: state.url,
      image: state.image,
      thumbnail: state.thumbnail,
      onDragStateChanged: { isDragActive = $0 }
    )
    .frame(width: 72, height: 32)
    .overlay(
      HStack(spacing: 8) {
        dragGrip

        Image(systemName: "doc.fill")
          .font(.system(size: 14, weight: .semibold))
          .frame(width: 14)

        dragGrip
      }
      .foregroundStyle(dragForegroundColor)
      .allowsHitTesting(false)
    )
    .background(dragHandleFill(isActive: isDragHovering || isDragActive))
    .overlay(dragHandleStroke(isActive: isDragHovering || isDragActive))
    .scaleEffect(isDragHovering || isDragActive ? 1.02 : 1)
    .shotPasteFloatingShadow(radius: isDragHovering || isDragActive ? 8 : 5, y: 2)
    .onHover { isDragHovering = $0 }
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isDragHovering)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isDragActive)
    .help(L10n.AnnotateUI.dragToAppHelp)
    .accessibilityLabel(L10n.AnnotateUI.dragToAppHelp)
  }

  private var dragGrip: some View {
    VStack(spacing: 2.5) {
      ForEach(0 ..< 3, id: \.self) { _ in
        HStack(spacing: 2.5) {
          Circle().frame(width: 2, height: 2)
          Circle().frame(width: 2, height: 2)
        }
      }
    }
    .foregroundStyle(ShotPastePalette.secondaryText)
  }

  private func chromeButton(
    systemName: String,
    help: String,
    isActive: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    PinChromeCircleButton(
      systemName: systemName,
      help: help,
      isActive: isActive,
      action: action
    )
  }

  private var dragForegroundColor: Color {
    isDragHovering || isDragActive ? ShotPastePalette.accent : ShotPastePalette.secondaryText
  }

  private func dragHandleFill(isActive: Bool) -> some View {
    RoundedRectangle(cornerRadius: dragHandleCornerRadius, style: .continuous)
      .fill(isActive ? ShotPastePalette.hover : ShotPastePalette.chrome)
  }

  private func dragHandleStroke(isActive: Bool) -> some View {
    RoundedRectangle(cornerRadius: dragHandleCornerRadius, style: .continuous)
      .strokeBorder(isActive ? ShotPastePalette.accent.opacity(0.6) : ShotPastePalette.border, lineWidth: 1)
  }
}

private struct PinChromeCircleButton: View {
  let systemName: String
  let help: String
  var isActive: Bool = false
  let action: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 11.5, weight: .bold))
    }
    .buttonStyle(
      PinChromeCircleButtonStyle(
        isHovering: isHovering,
        isActive: isActive,
        reduceMotion: reduceMotion
      )
    )
    .onHover { isHovering = $0 }
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .help(help)
    .accessibilityLabel(help)
    .accessibilityAddTraits(isActive ? .isSelected : [])
  }
}

private struct PinChromeCircleButtonStyle: ButtonStyle {
  let isHovering: Bool
  let isActive: Bool
  let reduceMotion: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(isActive ? .white : ShotPastePalette.text)
      .frame(width: 28, height: 28)
      .background(
        Circle()
          .fill(backgroundColor(isPressed: configuration.isPressed))
      )
      .overlay(
        Circle()
          .strokeBorder(
            isActive ? Color.white.opacity(0.22) : ShotPastePalette.border,
            lineWidth: 1
          )
      )
      .shotPasteFloatingShadow(radius: 6, y: 2)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.92 : 1.0)
      .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
  }

  private func backgroundColor(isPressed: Bool) -> Color {
    if isActive {
      if isPressed { return ShotPastePalette.actionPressed }
      return isHovering ? ShotPastePalette.actionHover : ShotPastePalette.action
    }
    if isPressed { return ShotPastePalette.pressed }
    return isHovering ? ShotPastePalette.hover : ShotPastePalette.chrome
  }
}

private enum PinWindowZoomPickerMetrics {
  static let width: CGFloat = 122
  static let contentInset: CGFloat = 6
  static let containerCornerRadius: CGFloat = Size.radiusLg
  static var optionCornerRadius: CGFloat {
    max(containerCornerRadius - contentInset, Size.radiusMd)
  }
}

private struct PinWindowZoomOptionButton: View {
  let title: String
  var systemImage: String?
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovering = false
  private let cornerRadius = PinWindowZoomPickerMetrics.optionCornerRadius

  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        if let systemImage {
          Image(systemName: systemImage)
            .font(.system(size: 10, weight: .semibold))
            .frame(width: 12)
        }

        Text(title)
          .font(.system(size: 11, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.75)

        Spacer(minLength: 4)

        if isSelected {
          Image(systemName: "checkmark")
            .font(.system(size: 10, weight: .bold))
        }
      }
      .foregroundStyle(isSelected ? .white : ShotPastePalette.text)
      .padding(.horizontal, 8)
      .frame(height: 25)
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(rowFill)
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(rowStroke, lineWidth: 1)
      )
      .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .animation(.easeInOut(duration: 0.12), value: isHovering)
  }

  private var rowFill: Color {
    if isSelected {
      return ShotPastePalette.action
    }
    return isHovering ? ShotPastePalette.hover : Color.clear
  }

  private var rowStroke: Color {
    isSelected || isHovering ? ShotPastePalette.border : Color.clear
  }
}
