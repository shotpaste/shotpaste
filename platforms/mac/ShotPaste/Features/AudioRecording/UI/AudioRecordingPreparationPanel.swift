//
//  AudioRecordingPreparationPanel.swift
//  ShotPaste
//
//  Non-activating preparation panel for audio capture. It intentionally has
//  no video, region, cursor, or output-format controls.
//

import AppKit
import AVFoundation
import SwiftUI

@MainActor
final class AudioRecordingPreparationPanel: NSPanel {
  private static let defaultPanelSize = NSSize(width: 430, height: 446)
  private static let preparingPanelSize = NSSize(width: 340, height: 136)

  var onStart: ((AudioRecordingConfiguration) -> Void)?
  var onCancel: (() -> Void)?

  private var hostingView: NSHostingView<AudioRecordingPreparationView>?

  init(configuration: AudioRecordingConfiguration) {
    super.init(
      contentRect: NSRect(origin: .zero, size: Self.defaultPanelSize),
      styleMask: [.titled, .closable, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    title = L10n.AudioRecording.preparationTitle
    isReleasedWhenClosed = false
    isFloatingPanel = true
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    hidesOnDeactivate = false
    becomesKeyOnlyIfNeeded = true
    hasShadow = true
    appearance = ThemeManager.shared.nsAppearance
    backgroundColor = ShotPastePalette.nsWindow
    setConfiguration(configuration)
    center()
  }

  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  func setConfiguration(_ configuration: AudioRecordingConfiguration) {
    appearance = ThemeManager.shared.nsAppearance
    backgroundColor = ShotPastePalette.nsWindow
    let view = AudioRecordingPreparationView(
      configuration: configuration,
      onStart: { [weak self] configuration in
        self?.onStart?(configuration)
      },
      onCancel: { [weak self] in
        self?.onCancel?()
      }
    )
    let host = NSHostingView(rootView: view)
    hostingView = host
    contentView = host
    setContentSize(Self.defaultPanelSize)
    center()
  }

  func showPreparingWithoutActivating() {
    appearance = ThemeManager.shared.nsAppearance
    backgroundColor = ShotPastePalette.nsWindow
    let host = NSHostingView(rootView: AudioRecordingPreparingView(onCancel: { [weak self] in
      self?.onCancel?()
    }))
    contentView = host
    setContentSize(Self.preparingPanelSize)
    center()
    orderFrontRegardless()
    makeKey()
  }

  override func performClose(_ sender: Any?) {
    onCancel?()
  }

  func showWithoutActivating() {
    appearance = ThemeManager.shared.nsAppearance
    orderFrontRegardless()
    makeKey()
  }
}

private struct AudioRecordingPreparingView: View {
  @ObservedObject private var themeManager = ThemeManager.shared
  let onCancel: () -> Void

  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 10) {
        ProgressView()
          .controlSize(.small)
        Text(L10n.AudioRecording.preparing)
          .font(ShotPasteTypography.headline)
          .foregroundStyle(ShotPastePalette.text)
      }

      Button(L10n.Common.cancel, action: onCancel)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .keyboardShortcut(.cancelAction)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(20)
    .background(ShotPastePalette.window)
    .tint(ShotPastePalette.action)
    .preferredColorScheme(themeManager.systemAppearance)
  }
}

struct AudioRecordingPreparationView: View {
  @State private var configuration: AudioRecordingConfiguration
  @State private var microphoneDevices: [AVCaptureDevice] = []
  @ObservedObject private var themeManager = ThemeManager.shared

  let onStart: (AudioRecordingConfiguration) -> Void
  let onCancel: () -> Void

  init(
    configuration: AudioRecordingConfiguration,
    onStart: @escaping (AudioRecordingConfiguration) -> Void,
    onCancel: @escaping () -> Void
  ) {
    _configuration = State(initialValue: configuration)
    self.onStart = onStart
    self.onCancel = onCancel
  }

  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section {
          Toggle(L10n.AudioRecording.systemAudio, isOn: $configuration.capturesSystemAudio)
          Toggle(L10n.AudioRecording.microphone, isOn: $configuration.capturesMicrophone)

          if configuration.capturesMicrophone {
            Picker(L10n.AudioRecording.microphoneDevice, selection: microphoneSelection) {
              Text(L10n.Common.automatic).tag(Optional<String>.none)
              ForEach(microphoneDevices, id: \.uniqueID) { device in
                Text(device.localizedName).tag(Optional(device.uniqueID))
              }
            }
          }

          if !configuration.hasAudioSource {
            ShotPasteCalloutBanner(tone: .warning, message: L10n.RecordingTranscription.requiresAudio)
          }
        }

        Section {
          Picker(L10n.AudioRecording.primaryLanguage, selection: $configuration.primaryLanguage) {
            ForEach(AudioRecordingLanguage.allCases, id: \.rawValue) { language in
              Text(languageLabel(language)).tag(language)
            }
          }

          Picker(L10n.AudioRecording.template, selection: $configuration.template) {
            Text(L10n.AudioRecording.templateInterviewQA)
              .tag(AudioOrganizationTemplate.interviewQA)
            Text(L10n.AudioRecording.templateGeneralNotes)
              .tag(AudioOrganizationTemplate.generalNotes)
            Text(L10n.AudioRecording.templateTranscriptOnly)
              .tag(AudioOrganizationTemplate.transcriptOnly)
          }

          Toggle(
            L10n.AudioRecording.automaticTranscription,
            isOn: automaticTranscriptionBinding
          )
          .disabled(RecordingTranscriptionConfiguration.current() == nil)
          if RecordingTranscriptionConfiguration.current() == nil {
            ShotPasteCalloutBanner(tone: .info, message: L10n.CloudTranscription.invalidConfiguration)
          }
          Toggle(L10n.AudioRecording.automaticAI, isOn: automaticAIBinding)
            .disabled(!configuration.automaticTranscription)
        }
      }
      .formStyle(.grouped)
      .scrollContentBackground(.hidden)

      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(height: 1)

      HStack(spacing: 10) {
        Text(L10n.AudioRecording.privacyDisclosure)
          .font(ShotPasteTypography.footnote)
          .foregroundStyle(ShotPastePalette.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 8)
        Button(L10n.Common.cancel, action: onCancel)
          .buttonStyle(.bordered)
          .controlSize(.small)
          .keyboardShortcut(.cancelAction)
        Button(L10n.AudioRecording.startButton) {
          var selected = configuration
          selected.automaticTranscription = selected.automaticTranscription && RecordingTranscriptionConfiguration.current() != nil
          selected = selected.normalized
          AudioRecordingPreferences.save(selected)
          onStart(selected)
        }
        .disabled(!configuration.hasAudioSource)
        .keyboardShortcut(.defaultAction)
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .background(ShotPastePalette.chrome)
    }
    .font(ShotPasteTypography.body)
    .foregroundStyle(ShotPastePalette.text)
    .tint(ShotPastePalette.action)
    .background(ShotPastePalette.window)
    .frame(minWidth: 430, minHeight: 446)
    .preferredColorScheme(themeManager.systemAppearance)
    .onAppear {
      microphoneDevices = RecordingMicrophoneDeviceProvider.captureDevices()
    }
  }

  private var microphoneSelection: Binding<String?> {
    Binding(
      get: { configuration.microphoneDeviceID },
      set: { configuration.microphoneDeviceID = $0 }
    )
  }

  private var automaticAIBinding: Binding<Bool> {
    Binding(
      get: { configuration.automaticAI && configuration.automaticTranscription },
      set: { configuration.automaticAI = $0 && configuration.automaticTranscription }
    )
  }

  private var automaticTranscriptionBinding: Binding<Bool> {
    Binding(
      get: { configuration.automaticTranscription && RecordingTranscriptionConfiguration.current() != nil },
      set: {
        configuration.automaticTranscription = $0 && RecordingTranscriptionConfiguration.current() != nil
        if !$0 { configuration.automaticAI = false }
      }
    )
  }

  private func languageLabel(_ language: AudioRecordingLanguage) -> String {
    switch language {
    case .auto: L10n.CloudTranscription.automatic
    case .en: "English"
    case .zhHans: "简体中文"
    case .zhHant: "繁體中文"
    case .ja: "日本語"
    case .ko: "한국어"
    case .de: "Deutsch"
    case .es: "Español"
    case .fr: "Français"
    case .ru: "Русский"
    case .vi: "Tiếng Việt"
    }
  }
}
