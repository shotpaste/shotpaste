//
//  RecordingAnnotationToolbarIconButton.swift
//  ShotPaste
//
//  Reusable icon button for the recording annotation toolbar
//

import SwiftUI

struct AnnotationToolbarIconButton: View {
  let systemName: String
  let isSelected: Bool
  var accessibilityLabel: String = ""
  var isDestructive: Bool = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 13, weight: .medium))
    }
    .buttonStyle(
      ShotPasteIconButtonStyle(
        size: Size.compactButton,
        cornerRadius: Size.radiusMd,
        isSelected: isSelected,
        isDestructive: isDestructive || systemName == "trash"
      )
    )
    .accessibilityLabel(accessibilityLabel.isEmpty ? systemName : accessibilityLabel)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
