//
//  TranslationViews.swift
//  ShotPaste
//
//  Lightweight One Shot controls and result blocks for the translation mode.
//

import SwiftUI

/// Pure presentation mapping keeps the SwiftUI surface easy to exercise
/// without constructing an overlay window or leaking OCR/translation text.
nonisolated enum TranslationViewPresentation {
  static func progressTitle(for progress: TranslationProgress?) -> String {
    switch progress {
    case .recognizingText: L10n.OneShot.translationRecognizingText
    case .detectingLanguage: L10n.OneShot.translationDetectingLanguage
    case .translatingText: L10n.OneShot.translationTranslatingText
    case .layingOut: L10n.OneShot.translationLayingOut
    case nil: L10n.OneShot.translationInProgress
    }
  }

  static func failureMessage(for failure: TranslationFailure) -> String {
    switch failure {
    case .missingAPIKey: L10n.OneShot.translationMissingAPIKey
    case .invalidConfiguration: L10n.OneShot.translationInvalidConfiguration
    case .recognizedTextSharingDisabled: L10n.OneShot.translationRecognizedTextSharingDisabled
    case .timedOut: L10n.OneShot.translationTimedOut
    case .cancelled: L10n.OneShot.translationCancelled
    case .noText: L10n.OneShot.translationNoText
    case .invalidResponse: L10n.OneShot.translationInvalidResponse
    case .providerStatus(let status): L10n.OneShot.translationProviderStatus(status)
    case .inputTooLarge: L10n.OneShot.translationInputTooLarge
    case .captureFailed: L10n.OneShot.translationCaptureFailed
    case .unavailable: L10n.OneShot.translationUnavailable
    }
  }

  static func showsLowConfidence(
    phase: TranslationSessionPhase,
    lowConfidenceLineCount: Int
  ) -> Bool {
    phase == .showingResult && lowConfidenceLineCount > 0
  }
}

struct OneShotTranslationControls: View {
  @ObservedObject var coordinator: TranslationSessionCoordinator
  @ObservedObject private var themeManager = ThemeManager.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let onTranslateFullScreen: () -> Void
  let onTranslateSelection: () -> Void
  let onCopyResult: () -> Void
  let onOpenSettings: () -> Void

  @State private var showsSourcePicker = false
  @State private var showsTargetPicker = false
  @State private var sourceQuery = ""

  private var isRequestInFlight: Bool {
    coordinator.phase == .translating || coordinator.progress != nil
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) {
          actionButtons
          Divider()
            .frame(height: 18)
          languageSelectors
        }
        VStack(alignment: .leading, spacing: 8) {
          actionButtons
          languageSelectors
        }
      }

      if isRequestInFlight, coordinator.progress != nil {
        HStack(spacing: 7) {
          ProgressView()
            .controlSize(.small)
          Text(progressTitle)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.secondaryText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(ShotPastePalette.surfaceSubtle, in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
        .accessibilityIdentifier("oneshot-translation-progress")
      }

      if TranslationViewPresentation.showsLowConfidence(
        phase: coordinator.phase,
        lowConfidenceLineCount: coordinator.lowConfidenceLineCount
      ) {
        ShotPasteCalloutBanner(tone: .warning, message: L10n.OneShot.translationLowConfidence)
          .frame(maxWidth: 520, alignment: .leading)
          .accessibilityIdentifier("oneshot-translation-low-confidence")
      }

      if case .failed(let failure) = coordinator.phase {
        HStack(alignment: .center, spacing: 8) {
          Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ShotPastePalette.warning)
          Text(message(for: failure))
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.text)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 4)
          if failure.requiresProviderSettings {
            Button(L10n.OneShot.translationOpenSettings, action: onOpenSettings)
              .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: Size.radiusSm, horizontalPadding: 9, minHeight: 24))
              .font(ShotPasteTypography.caption)
          }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(ShotPastePalette.warningSubtle, in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
            .strokeBorder(ShotPastePalette.warning.opacity(0.28), lineWidth: 1)
        )
        .frame(maxWidth: 520, alignment: .leading)
      }
    }
    .padding(10)
    .font(ShotPasteTypography.body)
    .foregroundStyle(ShotPastePalette.text)
    .tint(ShotPastePalette.action)
    .background(ShotPastePanelBackground())
    .shotPasteFloatingShadow(radius: 10, y: 4)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: coordinator.phase)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("oneshot-translation-controls")
  }

  private var actionButtons: some View {
    HStack(spacing: 7) {
      Button(action: onTranslateFullScreen) {
        HStack(spacing: 6) {
          if isRequestInFlight {
            ProgressView()
              .controlSize(.mini)
          } else {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
              .font(.system(size: 11, weight: .semibold))
          }
          Text(L10n.OneShot.translationFullScreen)
            .font(ShotPasteTypography.subheadline)
            .lineLimit(1)
        }
      }
      .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: Size.radiusMd, horizontalPadding: 11, minHeight: 32))
      .disabled(isRequestInFlight)
      .accessibilityIdentifier("oneshot-translation-full-screen")

      Button(action: onTranslateSelection) {
        HStack(spacing: 6) {
          Image(systemName: "selection.pin.in.out")
            .font(.system(size: 11, weight: .semibold))
          Text(L10n.OneShot.translationSelection)
            .font(ShotPasteTypography.subheadline)
            .lineLimit(1)
        }
      }
      .buttonStyle(ShotPastePillButtonStyle(cornerRadius: Size.radiusMd, horizontalPadding: 11, minHeight: 32))
      .disabled(isRequestInFlight)
      .accessibilityIdentifier("oneshot-translation-selection")

      if coordinator.phase == .showingResult {
        Button(action: onCopyResult) {
          HStack(spacing: 5) {
            Image(systemName: "doc.on.doc")
              .font(.system(size: 11, weight: .semibold))
            Text(L10n.OneShot.translationCopyResult)
              .font(ShotPasteTypography.subheadline)
              .lineLimit(1)
          }
        }
        .buttonStyle(ShotPastePillButtonStyle(cornerRadius: Size.radiusMd, horizontalPadding: 10, minHeight: 32))
        .accessibilityIdentifier("oneshot-translation-copy-result")
      }
    }
  }

  private var languageSelectors: some View {
    HStack(spacing: 6) {
      Button {
        showsSourcePicker = true
      } label: {
        HStack(spacing: 5) {
          Text(TranslationLanguageCatalog.displayName(for: coordinator.sourceLanguage))
            .font(ShotPasteTypography.subheadline)
            .lineLimit(1)
          Image(systemName: "chevron.down")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(ShotPastePalette.secondaryText)
        }
      }
      .buttonStyle(ShotPastePillButtonStyle(cornerRadius: Size.radiusMd, horizontalPadding: 10, minHeight: 32))
      .disabled(isRequestInFlight)
      .popover(isPresented: $showsSourcePicker, arrowEdge: .bottom) {
        sourcePicker
          .preferredColorScheme(themeManager.systemAppearance)
      }
      .accessibilityIdentifier("oneshot-translation-source-language")

      Image(systemName: "arrow.right")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(ShotPastePalette.secondaryText)

      Button {
        showsTargetPicker = true
      } label: {
        HStack(spacing: 5) {
          Text(TranslationLanguageCatalog.displayName(for: coordinator.targetLanguage))
            .font(ShotPasteTypography.subheadline)
            .lineLimit(1)
          Image(systemName: "chevron.down")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(ShotPastePalette.secondaryText)
        }
      }
      .buttonStyle(ShotPastePillButtonStyle(cornerRadius: Size.radiusMd, horizontalPadding: 10, minHeight: 32))
      .disabled(isRequestInFlight)
      .popover(isPresented: $showsTargetPicker, arrowEdge: .bottom) {
        targetPicker
          .preferredColorScheme(themeManager.systemAppearance)
      }
      .accessibilityIdentifier("oneshot-translation-target-language")
    }
  }

  private var sourcePicker: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(ShotPastePalette.secondaryText)
        TextField(L10n.OneShot.translationSearchLanguage, text: $sourceQuery)
          .textFieldStyle(.plain)
          .font(ShotPasteTypography.subheadline)
          .accessibilityIdentifier("oneshot-translation-source-search")
        if !sourceQuery.isEmpty {
          Button {
            sourceQuery = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 11))
              .foregroundStyle(ShotPastePalette.secondaryText)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 8)
      .frame(height: 28)
      .background(ShotPastePalette.card, in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(ShotPastePalette.border, lineWidth: 1)
      )

      if filteredSourceOptions.isEmpty {
        Text(L10n.PreferencesHistory.noMatches)
          .font(ShotPasteTypography.caption)
          .foregroundStyle(ShotPastePalette.secondaryText)
          .frame(maxWidth: .infinity, alignment: .center)
          .padding(.vertical, 20)
      } else {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 2) {
            ForEach(filteredSourceOptions) { option in
              TranslationLanguageOptionRow(
                title: TranslationLanguageCatalog.displayName(for: option),
                selected: coordinator.sourceLanguage == option
              ) {
                coordinator.sourceLanguage = option
                showsSourcePicker = false
                sourceQuery = ""
              }
            }
          }
        }
        .frame(maxHeight: 260)
      }
    }
    .padding(10)
    .frame(width: 236)
  }

  private var targetPicker: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 2) {
        ForEach(TranslationLanguageCatalog.targetOptions) { option in
          TranslationLanguageOptionRow(
            title: TranslationLanguageCatalog.displayName(for: option),
            selected: coordinator.targetLanguage == option
          ) {
            coordinator.targetLanguage = option
            showsTargetPicker = false
          }
        }
      }
    }
    .frame(width: 236, height: 260)
    .padding(10)
  }

  private var filteredSourceOptions: [TranslationSourceLanguage] {
    let query = sourceQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return TranslationLanguageCatalog.sourceOptions }
    return TranslationLanguageCatalog.sourceOptions.filter {
      TranslationLanguageCatalog.displayName(for: $0).localizedCaseInsensitiveContains(query)
        || $0.providerValue.localizedCaseInsensitiveContains(query)
    }
  }

  private var progressTitle: String {
    TranslationViewPresentation.progressTitle(for: coordinator.progress)
  }

  private func message(for failure: TranslationFailure) -> String {
    TranslationViewPresentation.failureMessage(for: failure)
  }
}

private struct TranslationLanguageOptionRow: View {
  let title: String
  let selected: Bool
  let action: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      HStack {
        Text(title)
          .font(ShotPasteTypography.body)
        Spacer(minLength: 16)
        if selected {
          Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .semibold))
        }
      }
      .padding(.horizontal, 8)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
      .foregroundStyle(selected ? Color.white : ShotPastePalette.text)
      .background(
        rowBackgroundColor,
        in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
      )
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
  }

  private var rowBackgroundColor: Color {
    if selected { return ShotPastePalette.action }
    return isHovering ? ShotPastePalette.hover : .clear
  }
}

struct TranslationResultBlockView: View {
  let block: TranslationRenderBlock
  let frame: CGRect

  private var textAlignment: TextAlignment {
    switch block.alignment {
    case .leading: .leading
    case .center: .center
    case .trailing: .trailing
    }
  }

  private var alignment: Alignment {
    switch block.alignment {
    case .leading: .leading
    case .center: .center
    case .trailing: .trailing
    }
  }

  private var cornerRadius: CGFloat {
    min(8, max(3, frame.height * 0.16))
  }

  private var blockShape: RoundedRectangle {
    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
  }

  private var foregroundColor: Color {
    block.usesLightBackground ? Color.black : Color.white
  }

  private var backgroundColor: Color {
    block.usesLightBackground ? Color.white.opacity(0.9) : Color.black.opacity(0.84)
  }

  private var borderColor: Color {
    block.usesLightBackground ? Color.black.opacity(0.08) : Color.white.opacity(0.14)
  }

  private var rotationAngle: Angle {
    let degrees = block.direction == .vertical && block.rotationDegrees == 0
      ? 90 : block.rotationDegrees
    return .degrees(degrees)
  }

  var body: some View {
    Text(block.translatedText)
      .font(.system(size: block.fontSize, weight: .semibold))
      .multilineTextAlignment(textAlignment)
      .foregroundStyle(foregroundColor)
      // Keep the complete value available to the local layout while the
      // fixed frame/overlay clip bounds it. The hover help remains the full
      // translation even when a very long value cannot fit visually.
      .lineLimit(nil)
      .minimumScaleFactor(0.54)
      .padding(.horizontal, 4)
      .padding(.vertical, 2)
      .frame(width: max(1, frame.width), height: max(1, frame.height), alignment: alignment)
      .background(blockShape.fill(backgroundColor))
      .overlay(blockShape.strokeBorder(borderColor, lineWidth: 0.75))
      .rotationEffect(rotationAngle)
      .position(x: frame.midX, y: frame.midY)
      .help(block.translatedText)
      .accessibilityLabel(block.translatedText)
      .accessibilityIdentifier("oneshot-translation-result-\(block.id)")
  }
}
