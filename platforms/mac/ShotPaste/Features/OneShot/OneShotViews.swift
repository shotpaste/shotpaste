//
//  OneShotViews.swift
//  ShotPaste
//
//  Shared macOS controls rendered over the frozen One Shot selection surface.
//

import AppKit
import AVFoundation
import SwiftUI

enum OneShotLayout {
  static let switcherHeight: CGFloat = 56
  static let switcherPreferredWidth: CGFloat = 650
  static let switcherScreenInset: CGFloat = 12
  static let switcherTopGap: CGFloat = 12
  static let modeToolbarGap: CGFloat = 12
  static let recordingPanelSize = CGSize(width: 416, height: 386)
  static let magnifierSize = CGSize(width: 196, height: 192)

  static func scrollingControlsCenter(
    selection: CGRect,
    controlsSize: CGSize,
    containerSize: CGSize,
    controlInsets: InlineAreaControlInsets,
    switcherRect: CGRect = .null
  ) -> CGPoint {
    let minX = controlInsets.leading + modeToolbarGap + controlsSize.width / 2
    let maxX = containerSize.width - controlInsets.trailing - modeToolbarGap - controlsSize.width / 2
    let minY = controlInsets.top + modeToolbarGap + controlsSize.height / 2
    let maxY = containerSize.height - controlInsets.bottom - modeToolbarGap - controlsSize.height / 2
    let x = minX <= maxX ? min(max(selection.midX, minX), maxX) : containerSize.width / 2

    func isAvailable(_ y: CGFloat) -> Bool {
      guard y >= minY, y <= maxY else { return false }
      let frame = CGRect(
        x: x - controlsSize.width / 2,
        y: y - controlsSize.height / 2,
        width: controlsSize.width,
        height: controlsSize.height
      )
      return switcherRect.isNull
        || !frame.intersects(switcherRect.insetBy(dx: -modeToolbarGap, dy: -modeToolbarGap))
    }

    let belowY = selection.maxY + modeToolbarGap + controlsSize.height / 2
    let aboveY = selection.minY - modeToolbarGap - controlsSize.height / 2
    for y in [belowY, aboveY] where isAvailable(y) {
      return CGPoint(x: x, y: y)
    }

    // A large selection leaves no room outside it. Keep the start action near
    // its lower edge instead of placing it underneath the top mode switcher.
    let insideY = selection.maxY - modeToolbarGap - controlsSize.height / 2
    let fallbackY = minY <= maxY ? min(max(insideY, minY), maxY) : containerSize.height / 2
    if isAvailable(fallbackY) || switcherRect.isNull {
      return CGPoint(x: x, y: fallbackY)
    }
    let belowSwitcherY = switcherRect.maxY + modeToolbarGap + controlsSize.height / 2
    return CGPoint(x: x, y: isAvailable(belowSwitcherY) ? belowSwitcherY : fallbackY)
  }
}

struct OneShotTopSwitcher: View {
  @ObservedObject var state: OneShotSessionState
  let width: CGFloat
  let horizontalRange: ClosedRange<CGFloat>
  let onSelect: (OneShotTab) -> Void

  @State private var dragStartX: CGFloat?
  @State private var hoveredTab: OneShotTab?
  @Namespace private var activeTabNamespace
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 4) {
      dragHandle

      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(width: 1, height: 22)
        .padding(.trailing, 2)

      ForEach(OneShotTab.allCases) { tab in
        let isActive = tab == state.activeTab
        let isHovered = hoveredTab == tab && !isActive && state.phase != .committed

        Button {
          withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
            onSelect(tab)
          }
        } label: {
          Label(tab.title, systemImage: tab.iconName)
            .labelStyle(.titleAndIcon)
            .font(isActive ? ShotPasteTypography.selected : ShotPasteTypography.label)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .foregroundStyle(isActive ? Color.white : ShotPastePalette.text)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background {
              if isActive {
                RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                  .fill(ShotPastePalette.action)
                  .overlay(
                    RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                      .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                  )
                  .shadow(color: ShotPastePalette.action.opacity(0.28), radius: 4, y: 1)
                  .matchedGeometryEffect(id: "oneshot-active-tab", in: activeTabNamespace)
              } else if isHovered {
                RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                  .fill(ShotPastePalette.hover)
              }
            }
            .contentShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
        }
        .buttonStyle(.plain)
        .opacity(tabOpacity(tab))
        .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovered)
        .onHover { hovering in
          hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
        }
        .help(tabHelp(tab))
        .accessibilityIdentifier("oneshot-tab-\(tab.rawValue)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
      }
    }
    .padding(.horizontal, 7)
    .padding(.vertical, 6)
    .frame(width: width, height: OneShotLayout.switcherHeight)
    .background(OneShotHUDBackground(cornerRadius: Size.radiusLg))
    .shotPasteFloatingShadow(radius: 14, y: 5)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("oneshot-top-switcher")
  }

  private var dragHandle: some View {
    ShotPasteDragGripView(isDragging: dragStartX != nil)
      .frame(width: 28, height: 42)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
          .onChanged { value in
            if dragStartX == nil {
              dragStartX = state.switcherX
            }
            state.moveSwitcher(
              to: (dragStartX ?? state.switcherX) + value.translation.width,
              within: horizontalRange
            )
          }
          .onEnded { _ in
            dragStartX = nil
          }
      )
      .help(L10n.OneShot.dragSwitcherHint)
      .accessibilityLabel(L10n.OneShot.dragSwitcherHint)
      .accessibilityIdentifier("oneshot-switcher-drag-handle")
  }

  private func tabOpacity(_ tab: OneShotTab) -> Double {
    guard state.phase == .committed, tab != state.activeTab else { return 1 }
    return 0.4
  }

  private func tabHelp(_ tab: OneShotTab) -> String {
    if state.phase == .committed, tab != state.activeTab {
      return L10n.OneShot.modeLockedHint
    }
    return tab.title
  }
}

struct OneShotScrollingControls: View {
  @ObservedObject var state: OneShotSessionState
  let onStart: () -> Void
  let onContentSizeChange: (CGSize) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: 8) {
      if state.showsScrollingHelp {
        HStack(alignment: .top, spacing: 8) {
          Image(systemName: "info.circle.fill")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ShotPastePalette.accent)
            .padding(.top, 1)

          Text(L10n.OneShot.scrollingHelpMessage)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.text)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 340, alignment: .leading)
        .background(OneShotLightPanelBackground(cornerRadius: Size.radiusLg))
        .shotPasteFloatingShadow(radius: 10, y: 4)
        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottom)))
        .accessibilityIdentifier("oneshot-scrolling-help-message")
      }

      HStack(spacing: 8) {
        Button(action: onStart) {
          Label(L10n.ScrollingCapture.startCapture, systemImage: "arrow.up.and.down")
            .font(ShotPasteTypography.selected)
        }
        .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: Size.radiusMd, horizontalPadding: 14, minHeight: 34))
        .accessibilityIdentifier("oneshot-scrolling-start")

        Button {
          withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
            state.toggleScrollingHelp()
          }
        } label: {
          Label(L10n.OneShot.help, systemImage: state.showsScrollingHelp ? "questionmark.circle.fill" : "questionmark.circle")
            .font(ShotPasteTypography.label)
        }
        .buttonStyle(
          ShotPastePillButtonStyle(
            isSelected: state.showsScrollingHelp,
            cornerRadius: Size.radiusMd,
            horizontalPadding: 11,
            minHeight: 34
          )
        )
        .accessibilityIdentifier("oneshot-scrolling-help")
      }
      .padding(7)
      .foregroundStyle(ShotPastePalette.text)
      .tint(ShotPastePalette.action)
      .background(OneShotLightPanelBackground(cornerRadius: Size.radiusLg))
      .shotPasteFloatingShadow(radius: 12, y: 4)
    }
    .background {
      GeometryReader { geometry in
        Color.clear
          .onAppear { onContentSizeChange(geometry.size) }
          .onChange(of: geometry.size) { onContentSizeChange($0) }
      }
    }
  }
}

struct OneShotRecordingControls: View {
  @ObservedObject var state: OneShotSessionState
  let onStart: () -> Void
  @State private var showMicrophonePermissionAlert = false

  var body: some View {
    VStack(spacing: 13) {
      Button(action: onStart) {
        Label(L10n.OneShot.startRecording, systemImage: "record.circle.fill")
          .font(ShotPasteTypography.headline)
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: Size.radiusMd, horizontalPadding: 16, minHeight: 38))
      .accessibilityIdentifier("oneshot-recording-start")

      Picker(L10n.RecordingToolbar.formatSection, selection: outputModeBinding) {
        Text(verbatim: "MP4").tag(RecordingOutputMode.video)
        Text(verbatim: "GIF").tag(RecordingOutputMode.gif)
      }
      .labelsHidden()
      .pickerStyle(.segmented)
      .accessibilityIdentifier("oneshot-recording-format")

      HStack(spacing: 8) {
        optionToggle(
          title: L10n.RecordingToolbar.showCursor,
          icon: "cursorarrow",
          isOn: cursorBinding,
          identifier: "oneshot-recording-cursor"
        )
        optionToggle(
          title: L10n.RecordingToolbar.systemAudio,
          icon: "speaker.wave.2",
          isOn: systemAudioBinding,
          identifier: "oneshot-recording-system-audio"
        )
        optionToggle(
          title: L10n.RecordingToolbar.microphoneInput,
          icon: "mic",
          isOn: microphoneBinding,
          identifier: "oneshot-recording-microphone"
        )
      }

      VStack(alignment: .leading, spacing: 9) {
        Toggle(L10n.RecordingTranscription.enableVideo, isOn: transcriptionBinding)
          .disabled(!canTranscribe)
          .accessibilityIdentifier("oneshot-recording-transcription")
        Toggle(L10n.CloudTranscription.processAfterTranscription, isOn: transcriptAIBinding)
          .disabled(!canTranscribe || !state.recordingOptions.shouldTranscribe)
          .accessibilityIdentifier("oneshot-recording-transcription-ai")
        Picker(L10n.RecordingTranscription.sourceLanguageTitle, selection: transcriptionLanguageBinding) {
          Text(L10n.CloudTranscription.automatic).tag(AudioRecordingLanguage.auto)
          ForEach(AudioRecordingLanguage.allCases.filter { $0 != .auto }, id: \.rawValue) { language in
            Text(Locale.current.localizedString(forIdentifier: language.rawValue) ?? language.rawValue).tag(language)
          }
        }
        .disabled(!canTranscribe || !state.recordingOptions.shouldTranscribe)
        .accessibilityIdentifier("oneshot-recording-transcription-language")

        if let message = transcriptionUnavailableMessage {
          Text(message)
            .font(ShotPasteTypography.footnote)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("oneshot-recording-transcription-unavailable")
        }
      }
      .toggleStyle(.switch)
      .controlSize(.small)
      .padding(11)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        ShotPastePalette.surfaceSubtle,
        in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(ShotPastePalette.divider, lineWidth: 0.75)
      )
    }
    .padding(16)
    .frame(
      width: OneShotLayout.recordingPanelSize.width, height: OneShotLayout.recordingPanelSize.height
    )
    .font(ShotPasteTypography.body)
    .foregroundStyle(ShotPastePalette.text)
    .tint(ShotPastePalette.action)
    .background(OneShotLightPanelBackground(cornerRadius: Size.radiusLg))
    .shotPasteFloatingShadow(radius: 16, y: 6)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("oneshot-recording-settings")
    .alert(L10n.Microphone.accessRequiredTitle, isPresented: $showMicrophonePermissionAlert) {
      Button(L10n.Common.openSystemSettings) {
        openMicrophoneSettings()
      }
      Button(L10n.Common.cancel, role: .cancel) {}
    } message: {
      Text(L10n.Microphone.preferencesMessage)
    }
  }

  private var canTranscribe: Bool {
    state.recordingOptions.supportsTranscription && RecordingTranscriptionConfiguration.current() != nil
  }

  private var transcriptionUnavailableMessage: String? {
    if !state.recordingOptions.supportsTranscription { return L10n.RecordingTranscription.requiresAudio }
    if RecordingTranscriptionConfiguration.current() == nil { return L10n.CloudTranscription.invalidConfiguration }
    return nil
  }

  private var transcriptionBinding: Binding<Bool> {
    Binding(
      get: { canTranscribe && state.recordingOptions.shouldTranscribe },
      set: { optionBinding(\.automaticTranscription, reason: .recordingTranscription).wrappedValue = $0 && canTranscribe }
    )
  }

  private var transcriptAIBinding: Binding<Bool> {
    Binding(
      get: { canTranscribe && state.recordingOptions.shouldProcessTranscriptWithAI },
      set: { optionBinding(\.automaticAI, reason: .recordingTranscription).wrappedValue = $0 && canTranscribe && state.recordingOptions.shouldTranscribe }
    )
  }

  private var transcriptionLanguageBinding: Binding<AudioRecordingLanguage> {
    Binding(
      get: { state.recordingOptions.transcriptionLanguage },
      set: { language in
        guard language != state.recordingOptions.transcriptionLanguage else { return }
        var options = state.recordingOptions
        options.transcriptionLanguage = language
        state.updateRecordingOptions(options, reason: .recordingTranscription)
      }
    )
  }

  private var outputModeBinding: Binding<RecordingOutputMode> {
    Binding(
      get: { state.recordingOptions.outputMode },
      set: { newValue in
        guard newValue != state.recordingOptions.outputMode else { return }
        var options = state.recordingOptions
        options.outputMode = newValue
        state.updateRecordingOptions(options, reason: .recordingOutputMode)
      }
    )
  }

  private var cursorBinding: Binding<Bool> {
    optionBinding(\.showsCursor, reason: .recordingCursor)
  }

  private var systemAudioBinding: Binding<Bool> {
    optionBinding(\.capturesSystemAudio, reason: .recordingSystemAudio)
  }

  private var microphoneBinding: Binding<Bool> {
    Binding(
      get: { state.recordingOptions.capturesMicrophone },
      set: { updateMicrophone($0) }
    )
  }

  private func updateMicrophone(_ enabled: Bool) {
    guard enabled != state.recordingOptions.capturesMicrophone else { return }
    setMicrophoneOption(enabled)
    guard enabled else { return }

    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .notDetermined:
      Task { @MainActor in
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        if !granted {
          setMicrophoneOption(false)
          showMicrophonePermissionAlert = true
        }
      }
    case .authorized:
      break
    case .denied, .restricted:
      setMicrophoneOption(false)
      showMicrophonePermissionAlert = true
    @unknown default:
      break
    }
  }

  private func setMicrophoneOption(_ enabled: Bool) {
    var options = state.recordingOptions
    options.capturesMicrophone = enabled
    state.updateRecordingOptions(options, reason: .recordingMicrophone)
  }

  private func openMicrophoneSettings() {
    guard
      let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
      )
    else { return }
    NSWorkspace.shared.open(url)
  }

  private func optionBinding(
    _ keyPath: WritableKeyPath<OneShotRecordingOptions, Bool>,
    reason: OneShotCommitReason
  ) -> Binding<Bool> {
    Binding(
      get: { state.recordingOptions[keyPath: keyPath] },
      set: { newValue in
        guard newValue != state.recordingOptions[keyPath: keyPath] else { return }
        var options = state.recordingOptions
        options[keyPath: keyPath] = newValue
        state.updateRecordingOptions(options, reason: reason)
      }
    )
  }

  private func optionToggle(
    title: String,
    icon: String,
    isOn: Binding<Bool>,
    identifier: String
  ) -> some View {
    OneShotRecordingOptionTile(
      title: title,
      icon: icon,
      isOn: isOn,
      identifier: identifier
    )
  }
}

private struct OneShotRecordingOptionTile: View {
  let title: String
  let icon: String
  @Binding var isOn: Bool
  let identifier: String

  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button {
      withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
        isOn.toggle()
      }
    } label: {
      VStack(spacing: 5) {
        Image(systemName: icon)
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(isOn ? ShotPastePalette.accent : ShotPastePalette.secondaryText)
        Text(title)
          .font(ShotPasteTypography.footnote.weight(isOn ? .semibold : .medium))
          .foregroundStyle(isOn ? ShotPastePalette.text : ShotPastePalette.secondaryText)
          .lineLimit(1)
          .minimumScaleFactor(0.82)
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 9)
      .padding(.horizontal, 6)
      .background(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .fill(backgroundColor)
      )
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(isOn ? ShotPastePalette.accent.opacity(0.6) : ShotPastePalette.border, lineWidth: isOn ? 1.25 : 1)
      )
    }
    .buttonStyle(.plain)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isOn)
    .onHover { isHovering = $0 }
    .accessibilityAddTraits(isOn ? .isSelected : [])
    .accessibilityIdentifier(identifier)
  }

  private var backgroundColor: Color {
    if isOn { return ShotPastePalette.selected }
    return isHovering ? ShotPastePalette.hover : ShotPastePalette.card
  }
}

struct OneShotMagnifierSample {
  let image: NSImage
  let globalPoint: CGPoint
  let hex: String
  let rgb: String

  func value(for format: OneShotColorFormat) -> String {
    format == .hex ? hex : rgb
  }
}

enum OneShotMagnifierSampler {
  static func sample(
    image: CGImage,
    localPoint: CGPoint,
    displaySize: CGSize,
    globalPoint: CGPoint,
    sampleRadius: Int = 7
  ) -> OneShotMagnifierSample? {
    guard displaySize.width > 0, displaySize.height > 0,
          image.width > 0, image.height > 0
    else { return nil }

    let x = min(
      max(Int(localPoint.x / displaySize.width * CGFloat(image.width)), 0), image.width - 1
    )
    let y = min(
      max(Int(localPoint.y / displaySize.height * CGFloat(image.height)), 0), image.height - 1
    )
    let minX = max(0, x - sampleRadius)
    let minY = max(0, y - sampleRadius)
    let maxX = min(image.width, x + sampleRadius + 1)
    let maxY = min(image.height, y + sampleRadius + 1)
    guard
      let crop = image.cropping(
        to: CGRect(
          x: minX,
          y: minY,
          width: maxX - minX,
          height: maxY - minY
        )
      ), let color = color(atX: x, y: y, in: image)
    else { return nil }

    return OneShotMagnifierSample(
      image: NSImage(cgImage: crop, size: NSSize(width: crop.width, height: crop.height)),
      globalPoint: globalPoint,
      hex: String(format: "#%02X%02X%02X", color.red, color.green, color.blue),
      rgb: String(format: "RGB(%d, %d, %d)", color.red, color.green, color.blue)
    )
  }

  private static func color(atX x: Int, y: Int, in image: CGImage) -> (
    red: UInt8, green: UInt8, blue: UInt8
  )? {
    guard let pixel = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else {
      return nil
    }
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard
      let context = CGContext(
        data: nil,
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bytesPerRow: 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          | CGBitmapInfo.byteOrder32Big.rawValue
      )
    else { return nil }
    context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
    return (data[0], data[1], data[2])
  }
}

struct OneShotMagnifierView: View {
  let sample: OneShotMagnifierSample
  let format: OneShotColorFormat

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        Image(nsImage: sample.image)
          .interpolation(.none)
          .resizable()
          .scaledToFill()
          .frame(width: OneShotLayout.magnifierSize.width, height: 112)
          .clipped()

        // Crosshair hairlines
        Rectangle()
          .fill(Color.white.opacity(0.45))
          .frame(width: OneShotLayout.magnifierSize.width, height: 1)
        Rectangle()
          .fill(Color.white.opacity(0.45))
          .frame(width: 1, height: 112)

        // Double-contrast center pixel reticle
        Rectangle()
          .stroke(Color.black.opacity(0.85), lineWidth: 2.5)
          .frame(width: 13, height: 13)
        Rectangle()
          .stroke(Color.white, lineWidth: 1.25)
          .frame(width: 12, height: 12)
      }

      Rectangle()
        .fill(ShotPastePalette.divider)
        .frame(height: 1)

      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Circle()
            .fill(sampledSwatchColor)
            .frame(width: 11, height: 11)
            .overlay(Circle().strokeBorder(ShotPastePalette.border, lineWidth: 1))

          Text(verbatim: sample.value(for: format))
            .font(ShotPasteTypography.monoSmall)
            .foregroundStyle(ShotPastePalette.text)
            .lineLimit(1)
            .minimumScaleFactor(0.82)

          Spacer(minLength: 2)

          Text(L10n.OneShot.coordinates(Int(sample.globalPoint.x), Int(sample.globalPoint.y)))
            .font(ShotPasteTypography.monoSmall)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .lineLimit(1)
        }

        VStack(alignment: .leading, spacing: 2) {
          Text(L10n.OneShot.copyColorHint)
          Text(L10n.OneShot.switchColorHint)
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(ShotPastePalette.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.82)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      .background(ShotPastePalette.chrome)
    }
    .frame(width: OneShotLayout.magnifierSize.width, height: OneShotLayout.magnifierSize.height)
    .clipShape(RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous)
        .strokeBorder(ShotPastePalette.border, lineWidth: 1)
    )
    .shotPasteFloatingShadow(radius: 10, y: 4)
    .allowsHitTesting(false)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("oneshot-magnifier")
  }

  private var sampledSwatchColor: Color {
    let hex = sample.hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard hex.count == 6, let value = UInt32(hex, radix: 16) else {
      return ShotPastePalette.accent
    }
    return Color(
      red: Double((value >> 16) & 0xFF) / 255.0,
      green: Double((value >> 8) & 0xFF) / 255.0,
      blue: Double(value & 0xFF) / 255.0
    )
  }
}

private struct OneShotHUDBackground: View {
  let cornerRadius: CGFloat

  var body: some View {
    ShotPastePanelBackground(cornerRadius: cornerRadius)
  }
}

private struct OneShotLightPanelBackground: View {
  let cornerRadius: CGFloat

  var body: some View {
    ShotPastePanelBackground(cornerRadius: cornerRadius)
  }
}

struct OneShotSizeLabelBackground: View {
  var body: some View {
    ShotPastePanelBackground(cornerRadius: Size.radiusMd)
      .shotPasteFloatingShadow(radius: 5, y: 2)
  }
}

struct OneShotVisualEffect: NSViewRepresentable {
  let material: NSVisualEffectView.Material
  let blendingMode: NSVisualEffectView.BlendingMode

  func makeNSView(context _: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = material
    view.blendingMode = blendingMode
    view.state = .active
    return view
  }

  func updateNSView(_ view: NSVisualEffectView, context _: Context) {
    view.material = material
    view.blendingMode = blendingMode
    view.state = .active
  }
}

private extension OneShotTab {
  var title: String {
    switch self {
    case .screenshot: L10n.CaptureKind.screenshot
    case .scrolling: L10n.Actions.scrollingCapture
    case .recording: L10n.CaptureKind.recording
    case .translation: L10n.OneShot.translationTab
    case .clipboard: L10n.OneShot.clipboard
    }
  }

  var iconName: String {
    switch self {
    case .screenshot: "camera"
    case .scrolling: "arrow.up.and.down"
    case .recording: "record.circle"
    case .translation: "character.bubble"
    case .clipboard: "clipboard"
    }
  }
}
