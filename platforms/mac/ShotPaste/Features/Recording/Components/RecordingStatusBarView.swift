//
//  RecordingStatusBarView.swift
//  ShotPaste
//
//  Status bar shown during active recording with timer and controls
//

import SwiftUI

// MARK: - Preference Key for annotate button position

private struct AnnotateButtonCenterXKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
    value = nextValue()
  }
}

struct RecordingStatusBarView: View {
  @ObservedObject var recorder: ScreenRecordingManager
  @ObservedObject var audioLevelMeter: RecordingAudioLevelMeter
  @ObservedObject var annotationState: RecordingAnnotationState
  @ObservedObject var state: RecordingToolbarState
  let onDelete: () -> Void
  let onRestart: () -> Void
  let onStop: () -> Void

  /// Reports the center-X of the annotate button in local coordinate space
  var onAnnotateButtonLayout: ((CGFloat) -> Void)?

  @State private var indicatorOpacity: Double = 1.0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Show the audio waveform only when it accurately describes the recording:
  /// microphone is being captured and the output supports audio (GIF has none).
  private var shouldShowWaveform: Bool {
    state.captureMicrophone && state.outputMode != .gif
  }

  var body: some View {
    HStack(spacing: ToolbarConstants.itemSpacing) {
      // Drag grip (drag handled by NSWindow)
      ShotPasteDragGripView()
        .frame(width: 18, height: 24)
        .accessibilityHidden(true)

      RecordingToolbarDivider()

      // Recording indicator (pulsing red dot) + Timer
      HStack(spacing: 8) {
        Circle()
          .fill(recorder.isPaused ? ShotPastePalette.warning : ShotPastePalette.danger)
          .frame(width: 8, height: 8)
          .opacity(recorder.isPaused ? 0.85 : indicatorOpacity)
          .animation(
            reduceMotion || recorder.isPaused ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
            value: indicatorOpacity
          )
          .onAppear { indicatorOpacity = reduceMotion ? 1 : 0.3 }
          .onChange(of: reduceMotion) { isReduced in
            indicatorOpacity = isReduced ? 1 : 0.3
          }
          .accessibilityHidden(true)

        Text(recorder.formattedDuration)
          .font(ShotPasteTypography.mono)
          .monospacedDigit()
          .foregroundStyle(recorder.isPaused ? ShotPastePalette.secondaryText : ShotPastePalette.text)
          .frame(minWidth: 46, alignment: .leading)
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 5)
      .background(
        ShotPastePalette.surfaceSubtle,
        in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
      )
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        recorder.isPaused
          ? L10n.RecordingToolbar.recordingPaused
          : L10n.RecordingToolbar.recordingInProgress
      )
      .accessibilityValue(recorder.formattedDuration)

      RecordingToolbarDivider()

      // Pause/Resume button
      ToolbarIconButton(
        systemName: recorder.isPaused ? "play.fill" : "pause.fill",
        action: { recorder.togglePause() },
        accessibilityLabel: recorder.isPaused
          ? L10n.RecordingToolbar.resumeRecording
          : L10n.RecordingToolbar.pauseRecording,
        isSelected: recorder.isPaused,
        activeTint: recorder.isPaused ? ShotPastePalette.warning : nil
      )

      // Annotate toggle button
      ToolbarIconButton(
        systemName: annotationState.isAnnotationEnabled
          ? "pencil.tip.crop.circle.fill"
          : "pencil.tip.crop.circle",
        action: { annotationState.isAnnotationEnabled.toggle() },
        accessibilityLabel: annotationState.isAnnotationEnabled
          ? L10n.RecordingToolbar.disableAnnotations
          : L10n.RecordingToolbar.enableAnnotations,
        isSelected: annotationState.isAnnotationEnabled
      )
      .background(
        GeometryReader { geo in
          Color.clear.preference(
            key: AnnotateButtonCenterXKey.self,
            value: geo.frame(in: .named("statusBar")).midX
          )
        }
      )

      RecordingToolbarDivider()

      // Restart button
      ToolbarIconButton(
        systemName: "arrow.counterclockwise",
        action: onRestart,
        accessibilityLabel: L10n.RecordingToolbar.restartRecording,
        accessibilityHint: L10n.Recording.restartConfirmationMessage
      )

      // Delete button
      ToolbarIconButton(
        systemName: "trash",
        action: onDelete,
        accessibilityLabel: L10n.RecordingToolbar.deleteRecording,
        accessibilityHint: L10n.Recording.deleteConfirmationMessage,
        isDestructive: true
      )

      RecordingToolbarDivider()

      // Stop button
      Button(action: onStop) {
        HStack(spacing: 5) {
          Image(systemName: "stop.fill")
            .font(.system(size: 10, weight: .bold))
          Text(L10n.RecordingToolbar.stop)
            .font(ShotPasteTypography.selected)
        }
      }
      .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: Size.radiusMd, horizontalPadding: 12, minHeight: 32))
      .fixedSize()
      .accessibilityLabel(L10n.RecordingToolbar.stopRecordingAccessibility(recorder.formattedDuration))
      .accessibilityHint(L10n.RecordingToolbar.stopRecordingHint)
    }
    .coordinateSpace(name: "statusBar")
    .padding(.horizontal, ToolbarConstants.horizontalPadding)
    .padding(.vertical, ToolbarConstants.verticalPadding)
    .background {
      // Hidden entirely (not just faded) when no mic audio is captured so the
      // TimelineView animation stops too.
      if shouldShowWaveform {
        RecordingWaveformView(
          level: audioLevelMeter.level,
          isActive: recorder.isRecording && !recorder.isPaused
        )
        .opacity(recorder.isPaused ? 0.35 : 1.0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
      }
    }
    .onPreferenceChange(AnnotateButtonCenterXKey.self) { centerX in
      onAnnotateButtonLayout?(centerX)
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(L10n.RecordingToolbar.statusBarAccessibility)
  }
}

#Preview {
  RecordingStatusBarView(
    recorder: ScreenRecordingManager.shared,
    audioLevelMeter: ScreenRecordingManager.shared.audioLevelMeter,
    annotationState: RecordingAnnotationState(),
    state: RecordingToolbarState(),
    onDelete: {},
    onRestart: {},
    onStop: {}
  )
  .padding()
}
