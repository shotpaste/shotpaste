//
//  AudioRecordingControlBarWindow.swift
//  ShotPaste
//
//  Dedicated audio-only floating controls. It never exposes annotation,
//  mouse, keyboard, region, or video-format controls.
//

import AppKit
import SwiftUI

@MainActor
final class AudioRecordingControlBarWindow: NSPanel {
  var onPauseResume: (() -> Void)?
  var onRestart: (() -> Void)?
  var onDelete: (() -> Void)?
  var onStop: (() -> Void)?

  private var hostingView: NSHostingView<AudioRecordingControlBarView>?

  init(coordinator: AudioRecordingCoordinator) {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 440, height: 50),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    isOpaque = false
    backgroundColor = .clear
    sharingType = .none
    animationBehavior = .none
    isReleasedWhenClosed = false
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    hasShadow = true
    hidesOnDeactivate = false
    becomesKeyOnlyIfNeeded = true
    isMovableByWindowBackground = true
    appearance = ThemeManager.shared.nsAppearance

    let view = AudioRecordingControlBarView(
      coordinator: coordinator,
      recorder: ScreenRecordingManager.shared,
      onPauseResume: { [weak self] in self?.onPauseResume?() },
      onRestart: { [weak self] in self?.onRestart?() },
      onDelete: { [weak self] in self?.onDelete?() },
      onStop: { [weak self] in self?.onStop?() }
    )
    let hosting = NSHostingView(rootView: view)
    hostingView = hosting
    contentView = hosting
    resizeToFitContent()
    positionOnActiveScreen()
  }

  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  func showWithoutActivating() {
    appearance = ThemeManager.shared.nsAppearance
    resizeToFitContent()
    positionOnActiveScreen()
    orderFrontRegardless()
  }

  private func resizeToFitContent() {
    guard let hostingView else { return }
    hostingView.layoutSubtreeIfNeeded()
    let fittingSize = hostingView.fittingSize
    if fittingSize.width > 0, fittingSize.height > 0 {
      setContentSize(CGSize(width: ceil(fittingSize.width), height: ceil(fittingSize.height)))
      invalidateShadow()
    }
  }

  private func positionOnActiveScreen() {
    let screen = ScreenUtility.activeScreen()
    let frame = screen.visibleFrame
    setFrameOrigin(
      CGPoint(
        x: frame.midX - self.frame.size.width / 2,
        y: frame.minY + 24
      )
    )
  }
}

struct AudioRecordingControlBarView: View {
  @ObservedObject var coordinator: AudioRecordingCoordinator
  @ObservedObject var recorder: ScreenRecordingManager
  @ObservedObject private var themeManager = ThemeManager.shared

  let onPauseResume: () -> Void
  let onRestart: () -> Void
  let onDelete: () -> Void
  let onStop: () -> Void

  @State private var indicatorOpacity: Double = 1.0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var isPaused: Bool { coordinator.state == .paused }
  private var isActive: Bool { coordinator.state == .recording }
  private var isSaving: Bool { coordinator.state == .saving }

  var body: some View {
    HStack(spacing: 8) {
      ShotPasteDragGripView()
        .frame(width: 16, height: 24)
        .accessibilityHidden(true)

      RecordingToolbarDivider()

      HStack(spacing: 7) {
        Circle()
          .fill(isPaused ? ShotPastePalette.warning : ShotPastePalette.danger)
          .frame(width: 8, height: 8)
          .opacity(isPaused ? 0.85 : indicatorOpacity)
          .animation(
            reduceMotion || isPaused || isSaving ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
            value: indicatorOpacity
          )
          .onAppear { indicatorOpacity = reduceMotion ? 1 : 0.3 }
          .onChange(of: reduceMotion) { isReduced in
            indicatorOpacity = isReduced ? 1 : 0.3
          }
          .accessibilityHidden(true)

        Text(coordinator.formattedElapsed)
          .font(ShotPasteTypography.mono)
          .monospacedDigit()
          .foregroundStyle(isPaused ? ShotPastePalette.secondaryText : ShotPastePalette.text)
          .frame(minWidth: 50, alignment: .leading)
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 5)
      .background(
        ShotPastePalette.surfaceSubtle,
        in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
      )

      HStack(spacing: 4) {
        audioActivity(
          icon: coordinator.configuration.capturesSystemAudio ? "speaker.wave.2.fill" : "speaker.slash.fill",
          active: coordinator.configuration.capturesSystemAudio,
          label: coordinator.configuration.capturesSystemAudio
            ? L10n.AudioRecording.systemActive : L10n.AudioRecording.systemInactive
        )
        audioActivity(
          icon: coordinator.configuration.capturesMicrophone ? "mic.fill" : "mic.slash.fill",
          active: coordinator.configuration.capturesMicrophone,
          label: coordinator.configuration.capturesMicrophone
            ? L10n.AudioRecording.microphoneActive : L10n.AudioRecording.microphoneInactive
        )
      }

      RecordingWaveformView(
        level: recorder.audioLevelMeter.level,
        isActive: isActive && !reduceMotion
      )
      .frame(width: 78, height: 30)
      .background(ShotPastePalette.surfaceSubtle)
      .clipShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(ShotPastePalette.divider, lineWidth: 0.75)
      )

      RecordingToolbarDivider()

      HStack(spacing: 3) {
        Button(action: onPauseResume) {
          Image(systemName: isPaused ? "play.fill" : "pause.fill")
            .font(.system(size: 13.5, weight: .medium))
        }
        .buttonStyle(
          ShotPasteIconButtonStyle(
            size: Size.toolbarButton,
            cornerRadius: Size.radiusMd,
            isSelected: isPaused,
            isActiveTint: isPaused ? ShotPastePalette.warning : nil
          )
        )
        .disabled(isSaving)
        .help(isPaused ? L10n.AudioRecording.resume : L10n.AudioRecording.pause)
        .accessibilityLabel(isPaused ? L10n.AudioRecording.resume : L10n.AudioRecording.pause)

        Button(action: onRestart) {
          Image(systemName: "arrow.counterclockwise")
            .font(.system(size: 13.5, weight: .medium))
        }
        .buttonStyle(ShotPasteIconButtonStyle(size: Size.toolbarButton, cornerRadius: Size.radiusMd))
        .disabled(isSaving)
        .help(L10n.AudioRecording.restart)
        .accessibilityLabel(L10n.AudioRecording.restart)

        Button(action: onDelete) {
          Image(systemName: "trash")
            .font(.system(size: 13.5, weight: .medium))
        }
        .buttonStyle(
          ShotPasteIconButtonStyle(
            size: Size.toolbarButton,
            cornerRadius: Size.radiusMd,
            isDestructive: true
          )
        )
        .disabled(isSaving)
        .help(L10n.AudioRecording.delete)
        .accessibilityLabel(L10n.AudioRecording.delete)
      }

      RecordingToolbarDivider()

      Button(action: onStop) {
        HStack(spacing: 5) {
          if isSaving {
            ProgressView()
              .controlSize(.mini)
              .tint(.white)
          } else {
            Image(systemName: "stop.fill")
              .font(.system(size: 10, weight: .bold))
          }
          Text(isSaving ? L10n.AudioRecording.saving : L10n.AudioRecording.stop)
            .font(ShotPasteTypography.selected)
        }
      }
      .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: Size.radiusMd, horizontalPadding: 12, minHeight: 32))
      .disabled(isSaving)
      .accessibilityLabel(L10n.AudioRecording.stop)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .foregroundStyle(ShotPastePalette.text)
    .tint(ShotPastePalette.action)
    .background(ShotPastePanelBackground(cornerRadius: Size.radiusLg))
    .preferredColorScheme(themeManager.systemAppearance)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(statusLabel)
  }

  private var statusLabel: String {
    switch coordinator.state {
    case .recording: L10n.AudioRecording.recording
    case .paused: L10n.AudioRecording.paused
    case .saving: L10n.AudioRecording.saving
    case .transcribing: L10n.AudioRecording.transcribing
    case .polishing:
      coordinator.isWaitingForModel ? L10n.AudioRecording.modelUnavailable : L10n.AudioRecording.polishing
    case .organizing: L10n.AudioRecording.organizingInterviewQA
    case .completed: L10n.AudioRecording.completed
    default: L10n.AudioRecording.recording
    }
  }

  private func audioActivity(icon: String, active: Bool, label: String) -> some View {
    Image(systemName: icon)
      .font(.system(size: 11.5, weight: .semibold))
      .foregroundStyle(active ? ShotPastePalette.accent : ShotPastePalette.secondaryText.opacity(0.55))
      .frame(width: 24, height: 24)
      .background(
        active ? ShotPastePalette.accentSubtle : ShotPastePalette.surfaceSubtle,
        in: RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
      )
      .help(label)
      .accessibilityLabel(label)
  }
}
