//
//  RecordingAnnotationToolbarView.swift
//  ShotPaste
//
//  Floating toolbar for annotation tools during recording
//  Supports horizontal and vertical layouts with tool selection,
//  color presets, stroke width, and clear-mode config
//

import AppKit
import SwiftUI

// MARK: - Layout Direction

enum AnnotationToolbarDirection {
  case horizontal
  case vertical
}

// MARK: - Toolbar View

struct RecordingAnnotationToolbarView: View {
  @ObservedObject var state: RecordingAnnotationState
  let direction: AnnotationToolbarDirection
  @ObservedObject private var themeManager = ThemeManager.shared
  @State private var isClearModeHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private let colorPresets: [Color] = [.red, .orange, .yellow, .green, .blue, .purple, .white, .black]
  private let widthPresets: [CGFloat] = [2, 4, 8]

  var body: some View {
    contentLayout
      .padding(.horizontal, direction == .horizontal ? 10 : 6)
      .padding(.vertical, direction == .horizontal ? 6 : 10)
      .foregroundStyle(ShotPastePalette.text)
      .tint(ShotPastePalette.action)
      .background(ShotPastePanelBackground(cornerRadius: ToolbarConstants.toolbarCornerRadius))
      .preferredColorScheme(themeManager.systemAppearance)
  }

  // MARK: - Layout

  @ViewBuilder
  private var contentLayout: some View {
    if direction == .horizontal {
      HStack(spacing: ToolbarConstants.itemSpacing) { toolbarContent }
    } else {
      VStack(spacing: ToolbarConstants.itemSpacing) { toolbarContent }
    }
  }

  @ViewBuilder
  private var toolbarContent: some View {
    toolButtons
    divider
    colorPickers
    divider
    widthPickers
    divider
    clearButton
    clearModeButton
  }

  // MARK: - Tool Buttons

  @ViewBuilder
  private var toolButtons: some View {
    let tools = RecordingAnnotationState.availableTools
    ForEach(tools, id: \.self) { tool in
      AnnotationToolbarIconButton(
        systemName: tool.icon,
        isSelected: state.selectedTool == tool,
        accessibilityLabel: tool.displayName,
        action: { state.selectedTool = tool }
      )
      .help(tool.displayName)
    }
  }

  // MARK: - Color Presets

  private var colorPickers: some View {
    ForEach(colorPresets, id: \.self) { color in
      RecordingColorSwatchButton(
        color: color,
        isSelected: colorsMatch(state.strokeColor, color),
        action: { state.strokeColor = color }
      )
    }
  }

  // MARK: - Width Presets

  private var widthPickers: some View {
    ForEach(widthPresets, id: \.self) { width in
      RecordingWidthPresetButton(
        width: width,
        isSelected: abs(state.strokeWidth - width) < 0.5,
        action: { state.strokeWidth = width }
      )
    }
  }

  // MARK: - Clear & Clear Mode

  private var clearButton: some View {
    AnnotationToolbarIconButton(
      systemName: "trash",
      isSelected: false,
      accessibilityLabel: L10n.PreferencesHistory.clearSelection,
      isDestructive: true,
      action: { state.clearAll() }
    )
    .help(L10n.PreferencesHistory.clearSelection)
  }

  private var clearModeButton: some View {
    Menu {
      clearModeMenuContent
    } label: {
      Image(systemName: "timer")
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(ShotPastePalette.text)
        .frame(width: Size.compactButton, height: Size.compactButton)
        .background(
          RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
            .fill(isClearModeHovering ? ShotPastePalette.hover : Color.clear)
        )
    }
    .menuStyle(.borderlessButton)
    .frame(width: Size.compactButton, height: Size.compactButton)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isClearModeHovering)
    .onHover { isClearModeHovering = $0 }
    .help(L10n.RecordingAnnotation.autoClear(state.selectedTool.displayName))
    .accessibilityLabel(L10n.RecordingAnnotation.autoClear(state.selectedTool.displayName))
  }

  @ViewBuilder
  private var clearModeMenuContent: some View {
    let currentTool = state.selectedTool
    let currentMode = state.clearMode(for: currentTool)

    Text(L10n.RecordingAnnotation.autoClear(currentTool.displayName))
      .font(.caption)

    Divider()

    ForEach(RecordingAnnotationState.clearModePresets, id: \.self) { mode in
      Button {
        state.toolClearModes[currentTool] = mode
      } label: {
        HStack {
          Text(mode.displayName)
          if currentMode == mode {
            Image(systemName: "checkmark")
          }
        }
      }
    }
  }

  // MARK: - Divider

  @ViewBuilder
  private var divider: some View {
    if direction == .horizontal {
      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(width: 1, height: 20)
        .padding(.horizontal, 2)
    } else {
      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(width: 20, height: 1)
        .padding(.vertical, 2)
    }
  }

  private func colorsMatch(_ lhs: Color, _ rhs: Color) -> Bool {
    guard let left = NSColor(lhs).usingColorSpace(.sRGB),
          let right = NSColor(rhs).usingColorSpace(.sRGB)
    else { return lhs == rhs }

    return abs(left.redComponent - right.redComponent) <= 0.02
      && abs(left.greenComponent - right.greenComponent) <= 0.02
      && abs(left.blueComponent - right.blueComponent) <= 0.02
      && abs(left.alphaComponent - right.alphaComponent) <= 0.02
  }
}

private struct RecordingColorSwatchButton: View {
  let color: Color
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: action) {
      ZStack {
        if isSelected {
          Circle()
            .strokeBorder(ShotPastePalette.action, lineWidth: 2)
            .frame(width: 20, height: 20)
        }

        Circle()
          .fill(color)
          .frame(width: 15, height: 15)
          .overlay(
            Circle()
              .strokeBorder(
                isSelected ? Color.white.opacity(0.92) : Color.primary.opacity(0.28),
                lineWidth: 1
              )
          )
          .scaleEffect(isHovering && !isSelected && !reduceMotion ? 1.12 : 1.0)
      }
      .frame(width: 22, height: Size.compactButton)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isSelected)
    .onHover { isHovering = $0 }
    .help(L10n.Common.color)
    .accessibilityLabel(L10n.Common.color)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

private struct RecordingWidthPresetButton: View {
  let width: CGFloat
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Circle()
        .fill(isSelected ? Color.white : ShotPastePalette.text)
        .frame(width: dotDiameter, height: dotDiameter)
    }
    .buttonStyle(
      ShotPasteIconButtonStyle(
        size: Size.compactButton,
        cornerRadius: Size.radiusMd,
        isSelected: isSelected
      )
    )
    .help("\(Int(width))pt")
    .accessibilityLabel("\(Int(width))pt")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var dotDiameter: CGFloat {
    switch width {
    case ...2.5: 5
    case ...5: 8
    default: 12
    }
  }
}
