//
//  RecordingToolbarIconButton.swift
//  ShotPaste
//
//  Reusable icon button for the recording toolbar with hover, press, and active states
//

import SwiftUI

struct ToolbarIconButton: View {
  let systemName: String
  let action: () -> Void
  let accessibilityLabel: String
  var accessibilityHint: String = ""
  var isSelected: Bool = false
  var isDestructive: Bool = false
  var activeTint: Color? = nil

  var body: some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: ToolbarConstants.iconSize, weight: .medium))
    }
    .buttonStyle(
      ShotPasteIconButtonStyle(
        size: ToolbarConstants.iconButtonSize,
        cornerRadius: ToolbarConstants.buttonCornerRadius,
        isSelected: isSelected,
        isDestructive: isDestructive || systemName == "trash",
        isActiveTint: activeTint
      )
    )
    .help(resolvedTooltip)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityHint(accessibilityHint)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var resolvedTooltip: String {
    if accessibilityHint.isEmpty || accessibilityHint == accessibilityLabel {
      return accessibilityLabel
    }
    return "\(accessibilityLabel) — \(accessibilityHint)"
  }
}

#Preview {
  HStack(spacing: 4) {
    ToolbarIconButton(
      systemName: "xmark",
      action: {},
      accessibilityLabel: L10n.Common.close
    )
    ToolbarIconButton(
      systemName: "gearshape",
      action: {},
      accessibilityLabel: L10n.Common.preferences
    )
  }
  .padding(10)
  .background(ShotPastePanelBackground())
}
