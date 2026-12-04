//
//  PreferencesAgentSettingsView.swift
//  ShotPaste
//

import AppKit
import ApplicationServices
import SwiftUI

struct AgentSettingsView: View {
  @ObservedObject private var agentMode = AgentModeController.shared
  @ObservedObject private var screenCaptureManager = ScreenCaptureManager.shared
  @ObservedObject private var navigationState = PreferencesNavigationState.shared

  @AppStorage(PreferencesKeys.agentProviderEndpoint)
  private var endpoint = AgentProviderConfiguration.defaultEndpoint
  @AppStorage(PreferencesKeys.agentProviderModel)
  private var model = AgentProviderConfiguration.defaultModel
  @AppStorage(PreferencesKeys.agentProviderProtocol)
  private var apiProtocolRaw = AgentProviderAPIProtocol.openAICompatible.rawValue
  @AppStorage(PreferencesKeys.agentThinkingEnabled) private var thinkingEnabled = true
  @AppStorage(PreferencesKeys.agentProviderSendsImages) private var sendsImages = true
  @AppStorage(PreferencesKeys.agentScreenshotRetentionEnabled) private var retainsScreenshots = false
  @AppStorage(PreferencesKeys.agentMaxActions) private var maxActions = 30
  @AppStorage(PreferencesKeys.agentTranslationTimeoutSeconds) private var translationTimeoutSeconds = 15
  @AppStorage(PreferencesKeys.agentTranslationPromptMode) private var translationPromptModeRaw = TranslationPromptMode
    .builtin.rawValue
  @AppStorage(PreferencesKeys.agentTranslationPrompt) private var translationPrompt = ""
  @AppStorage(PreferencesKeys.agentTranslationSendsRecognizedText)
  private var sendsRecognizedText = TranslationSettingsMigration.sendRecognizedText()

  @State private var apiKey = ""
  @State private var maskedStoredKey = AgentCredentialStore.shared.maskedStoredAPIKey()
  @State private var keyOperationMessage: String?
  @State private var endpointDraft = ""
  @State private var modelDraft = ""
  @State private var agentShortcut = KeyboardShortcutManager.shared.shortcut(for: .agentMode)
  @State private var shortcutIssue: ShortcutValidationIssue?
  @State private var accessibilityGranted = AXIsProcessTrusted()
  @State private var highlightsTranslation = false
  @State private var connectionTestTask: Task<Void, Never>?
  @State private var connectionTestID: UUID?
  @State private var connectionTestMessage: String?
  @State private var connectionTestSucceeded = false
  @State private var endpointEditing = false
  @State private var modelEditing = false
  @State private var keyEditing = false

  private let credentialStore = AgentCredentialStore.shared
  private let shortcutManager = KeyboardShortcutManager.shared
  private let shortcutValidator = ShortcutValidationService.shared

  var body: some View {
    ScrollViewReader { proxy in
      Form {
        Section(L10n.Agent.providerSection) {
          SettingRow(
            icon: "arrow.left.arrow.right",
            title: L10n.Agent.protocolTitle,
            description: nil
          ) {
            Picker("", selection: protocolBinding) {
              Text(L10n.Agent.protocolOpenAICompatible)
                .tag(AgentProviderAPIProtocol.openAICompatible)
              Text(L10n.Agent.protocolOpenAIResponses)
                .tag(AgentProviderAPIProtocol.openAIResponses)
              Text(L10n.Agent.protocolAnthropicMessages)
                .tag(AgentProviderAPIProtocol.anthropicMessages)
            }
            .labelsHidden()
            .accessibilityIdentifier("agent-provider-protocol")
            .fixedSize()
            .frame(width: 300, alignment: .trailing)
          }

          SettingRow(
            icon: "link",
            title: L10n.Agent.endpointTitle,
            description: L10n.Agent.endpointExample(endpointDomainExample)
          ) {
            InlineEditableSettingField(
              value: endpoint,
              draft: $endpointDraft,
              accessibilityLabel: L10n.Agent.endpointTitle,
              onSave: { endpoint = $0 },
              onEditingChanged: { endpointEditing = $0 }
            )
          }

          SettingRow(
            icon: "cpu",
            title: L10n.Agent.modelTitle,
            description: nil
          ) {
            InlineEditableSettingField(
              value: model,
              draft: $modelDraft,
              accessibilityLabel: L10n.Agent.modelTitle,
              onSave: { model = $0 },
              onEditingChanged: { modelEditing = $0 }
            )
          }

          SettingRow(
            icon: "key.fill",
            title: L10n.Agent.apiKeyTitle,
            description: keyOperationMessage ?? L10n.Agent.apiKeyDescription
          ) {
            InlineEditableSettingField(
              value: maskedStoredKey ?? "",
              draft: $apiKey,
              accessibilityLabel: L10n.Agent.apiKeyTitle,
              isSecure: true,
              onSave: saveAPIKey,
              onEditingChanged: { keyEditing = $0 }
            )
          }

          SettingRow(
            icon: "network",
            title: L10n.Agent.testConnection,
            description: L10n.Agent.connectionTestHint
          ) {
            VStack(alignment: .trailing, spacing: 6) {
              HStack(spacing: 8) {
                if connectionTestID != nil {
                  ProgressView().controlSize(.small)
                }
                Button(connectionTestID == nil ? L10n.Agent.testConnection : L10n.Agent.testingConnection,
                       action: testConnection)
                  .buttonStyle(.bordered)
                  .controlSize(.small)
                  .disabled(connectionTestID != nil || endpointEditing || modelEditing || keyEditing)
                  .accessibilityIdentifier("agent-test-connection")
              }
              if let connectionTestMessage {
                StatusBadge(
                  label: connectionTestMessage,
                  systemImage: connectionTestSucceeded ? "checkmark.circle.fill" : "xmark.octagon.fill",
                  tint: connectionTestSucceeded ? ShotPastePalette.success : ShotPastePalette.danger
                )
                .accessibilityLabel(connectionTestMessage)
                .accessibilityIdentifier("agent-connection-test-result")
              }
            }
            .frame(width: 300, alignment: .trailing)
            .accessibilityElement(children: .contain)
          }

          SettingRow(
            icon: "brain.head.profile",
            title: L10n.Agent.thinkingTitle,
            description: nil
          ) {
            Toggle("", isOn: $thinkingEnabled)
              .labelsHidden()
              .accessibilityLabel(L10n.Agent.thinkingTitle)
          }
        }

        RecordingTranscriptionSettingsSection()

        Section(L10n.Agent.translationSection) {
          SettingRow(
            icon: "text.bubble",
            title: L10n.Agent.translationPromptModeTitle,
            description: L10n.Agent.translationPromptModeDescription
          ) {
            Picker("", selection: translationPromptModeBinding) {
              Text(L10n.Agent.translationPromptBuiltin).tag(TranslationPromptMode.builtin)
              Text(L10n.Agent.translationPromptCustom).tag(TranslationPromptMode.custom)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 260)
            .accessibilityIdentifier("agent-translation-prompt-mode")
          }

          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Text(L10n.Agent.translationPromptTitle)
                .font(ShotPasteTypography.label)
                .foregroundStyle(ShotPastePalette.text)
              Spacer()
              Button(L10n.Agent.translationRestoreBuiltin) {
                translationPromptModeRaw = TranslationPromptMode.builtin.rawValue
                translationPrompt = ""
              }
              .buttonStyle(.bordered)
              .controlSize(.small)
              .disabled(translationPromptMode == .builtin && translationPrompt.isEmpty)
            }

            if translationPromptMode == .builtin {
              Text(TranslationPreferences.builtinUserPrompt)
                .font(ShotPasteTypography.caption)
                .foregroundStyle(ShotPastePalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                  ShotPastePalette.surfaceSubtle,
                  in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                )
            } else {
              TextEditor(text: $translationPrompt)
                .font(ShotPasteTypography.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 96)
                .background(
                  ShotPastePalette.card,
                  in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                )
                .clipShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
                .overlay(
                  RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                    .strokeBorder(ShotPastePalette.border, lineWidth: 1)
                )
                .accessibilityIdentifier("agent-translation-custom-prompt")
              Text(L10n.Agent.translationPromptVariables)
                .font(ShotPasteTypography.caption)
                .foregroundStyle(ShotPastePalette.secondaryText)
            }
          }
          .padding(.vertical, 2)

          SettingRow(
            icon: "clock",
            title: L10n.Agent.translationTimeoutTitle,
            description: L10n.Agent.translationTimeoutDescription(translationTimeoutSeconds)
          ) {
            HStack(spacing: 8) {
              Text("\(translationTimeoutSeconds)s")
                .font(ShotPasteTypography.monoSmall)
                .foregroundStyle(ShotPastePalette.secondaryText)
                .frame(width: 34, alignment: .trailing)
              Stepper("", value: translationTimeoutBinding, in: TranslationPreferences.timeoutRange)
                .labelsHidden()
                .accessibilityIdentifier("agent-translation-timeout")
            }
          }

          SettingRow(
            icon: "text.bubble",
            title: L10n.Agent.translationProviderModeTitle,
            description: L10n.Agent.translationProviderModeDescription
          ) {
            translationAvailabilityBadge
          }
          .accessibilityIdentifier("agent-translation-provider-mode")

          Text(L10n.Agent.translationOCRCoverageDescription)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("agent-translation-ocr-coverage")

          if !sendsRecognizedText {
            ShotPasteCalloutBanner(tone: .warning, message: L10n.Agent.translationSendRecognizedTextDisabled)
          } else if case .unavailable(let failure) = translationAvailability {
            ShotPasteCalloutBanner(tone: .warning, message: translationAvailabilityDescription(for: failure))
          }
        }
        .id("agent-translation")
        .overlay(
          RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous)
            .strokeBorder(highlightsTranslation ? ShotPastePalette.accent : Color.clear, lineWidth: 2)
        )

        Section(L10n.Agent.modeTitle) {
          HStack(spacing: 12) {
            Image(systemName: "cursorarrow.motionlines")
              .font(.system(size: 15, weight: .medium))
              .foregroundStyle(agentMode.isEnabled ? ShotPastePalette.accent : ShotPastePalette.secondaryText)
              .frame(width: 28, height: 28)
              .background(
                agentMode.isEnabled ? ShotPastePalette.accentSubtle : ShotPastePalette.surfaceSubtle,
                in: RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
              )

            VStack(alignment: .leading, spacing: 3) {
              HStack(spacing: 6) {
                Text(L10n.Agent.modeTitle)
                  .font(ShotPasteTypography.label)
                  .foregroundStyle(ShotPastePalette.text)
                StatusBadge(label: L10n.Agent.betaBadge, tint: ShotPastePalette.accent)
              }
              Text(L10n.Agent.modeDescription)
                .font(ShotPasteTypography.caption)
                .foregroundStyle(ShotPastePalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

              if agentMode.isEnabled {
                Text("\(L10n.Agent.modeEnabledStatus) · \(agentMode.statusMessage)")
                  .font(ShotPasteTypography.caption)
                  .foregroundStyle(ShotPastePalette.accent)
              }
            }

            Spacer()
            Toggle("", isOn: modeEnabledBinding)
              .labelsHidden()
              .accessibilityLabel(L10n.Agent.modeTitle)
          }
          .padding(.vertical, 4)

          if agentMode.isEnabled {
            ShortcutRecorderView(
              label: L10n.Agent.shortcutTitle,
              icon: "keyboard",
              description: L10n.Agent.shortcutDescription,
              shortcut: $agentShortcut,
              defaultShortcut: .defaultAgentMode,
              isEnabled: shortcutEnabledBinding,
              validationIssue: shortcutIssue,
              onShortcutChanged: updateShortcut
            )

            SettingRow(
              icon: "number.circle",
              title: L10n.Agent.maxActionsTitle,
              description: nil
            ) {
              HStack(spacing: 8) {
                Text("\(maxActions)")
                  .font(ShotPasteTypography.monoSmall)
                  .foregroundStyle(ShotPastePalette.secondaryText)
                  .frame(width: 30, alignment: .trailing)
                Stepper("", value: $maxActions, in: 1 ... 100)
                  .labelsHidden()
              }
            }

            SettingRow(
              icon: "photo",
              title: L10n.Agent.sendImagesTitle,
              description: L10n.Agent.sendImagesDescription
            ) {
              Toggle("", isOn: $sendsImages)
                .labelsHidden()
                .accessibilityLabel(L10n.Agent.sendImagesTitle)
            }

            SettingRow(
              icon: "externaldrive.badge.timemachine",
              title: L10n.Agent.retainScreenshotsTitle,
              description: L10n.Agent.retainScreenshotsDescription
            ) {
              Toggle("", isOn: $retainsScreenshots)
                .labelsHidden()
                .accessibilityLabel(L10n.Agent.retainScreenshotsTitle)
            }

            SettingRow(
              icon: "lock.shield",
              title: L10n.Agent.permissionTitle,
              description: permissionDescription
            ) {
              Button(L10n.Agent.openPermissions) {
                AppStatusBarController.shared.openPreferencesWindow(tab: .permissions)
              }
              .buttonStyle(.bordered)
              .controlSize(.small)
            }
          }
        }
      }
      .formStyle(.grouped)
      .onAppear {
        TranslationSettingsMigration.applyIfNeeded()
        sendsRecognizedText = TranslationSettingsMigration.sendRecognizedText()
        refreshState()
        revealTranslationIfRequested(using: proxy)
      }
      .onChange(of: navigationState.agentAnchor) { _ in
        revealTranslationIfRequested(using: proxy)
      }
      .onChange(of: endpoint) { _ in resetConnectionTest() }
      .onChange(of: model) { _ in resetConnectionTest() }
      .onChange(of: apiProtocolRaw) { _ in resetConnectionTest() }
      .onChange(of: endpointDraft) { _ in resetConnectionTest() }
      .onChange(of: modelDraft) { _ in resetConnectionTest() }
      .onChange(of: apiKey) { _ in resetConnectionTest() }
      .onDisappear { resetConnectionTest() }
      .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
        refreshState()
      }
    }
  }

  private var modeEnabledBinding: Binding<Bool> {
    Binding(
      get: { agentMode.isEnabled },
      set: { agentMode.setEnabled($0) }
    )
  }

  /// 当前选中的 API 协议；存储层使用 rawValue 字符串。
  private var selectedProtocol: AgentProviderAPIProtocol {
    AgentProviderAPIProtocol(rawValue: apiProtocolRaw) ?? .openAICompatible
  }

  private var protocolBinding: Binding<AgentProviderAPIProtocol> {
    Binding(
      get: { selectedProtocol },
      set: { newProtocol in
        let values = AgentProviderConfiguration.connectionValues(
          switchingFrom: selectedProtocol,
          to: newProtocol,
          endpoint: endpoint,
          model: model
        )
        endpoint = values.endpoint
        model = values.model
        apiProtocolRaw = newProtocol.rawValue
      }
    )
  }

  private var shortcutEnabledBinding: Binding<Bool> {
    Binding(
      get: { shortcutManager.isShortcutEnabled(for: .agentMode) },
      set: { shortcutManager.setShortcutEnabled($0, for: .agentMode) }
    )
  }

  private var endpointConfiguration: AgentProviderConfiguration {
    AgentProviderConfiguration(
      endpoint: endpoint,
      model: model,
      thinkingEnabled: thinkingEnabled,
      sendsImages: sendsImages,
      maxActions: maxActions,
      apiProtocol: selectedProtocol
    )
  }

  private var translationPromptMode: TranslationPromptMode {
    TranslationPromptMode(rawValue: translationPromptModeRaw) ?? .builtin
  }

  private var translationPromptModeBinding: Binding<TranslationPromptMode> {
    Binding(
      get: { translationPromptMode },
      set: { translationPromptModeRaw = $0.rawValue }
    )
  }

  private var translationTimeoutBinding: Binding<Int> {
    Binding(
      get: {
        min(
          max(translationTimeoutSeconds, TranslationPreferences.timeoutRange.lowerBound),
          TranslationPreferences.timeoutRange.upperBound
        )
      },
      set: { value in
        translationTimeoutSeconds = min(
          max(value, TranslationPreferences.timeoutRange.lowerBound),
          TranslationPreferences.timeoutRange.upperBound
        )
      }
    )
  }

  private var translationAvailability: TranslationAvailability {
    let apiKey = try? credentialStore.resolvedAPIKey()
    return TranslationAvailability.evaluate(
      configuration: endpointConfiguration,
      apiKey: apiKey ?? nil,
      sendRecognizedText: sendsRecognizedText
    )
  }

  @ViewBuilder
  private var translationAvailabilityBadge: some View {
    switch translationAvailability {
    case .available:
      StatusBadge(
        label: L10n.Agent.translationProviderReady,
        systemImage: "checkmark.circle.fill",
        tint: ShotPastePalette.success
      )
    case .unavailable(.recognizedTextSharingDisabled):
      StatusBadge(
        label: L10n.Agent.translationSendRecognizedTextDisabled,
        systemImage: "lock.shield.fill",
        tint: ShotPastePalette.warning
      )
    case .unavailable:
      StatusBadge(
        label: L10n.Agent.translationProviderUnavailable,
        systemImage: "exclamationmark.triangle.fill",
        tint: ShotPastePalette.warning
      )
    }
  }

  private func translationAvailabilityDescription(for failure: TranslationFailure) -> String {
    switch failure {
    case .recognizedTextSharingDisabled: L10n.Agent.translationSendRecognizedTextDisabled
    case .missingAPIKey: L10n.OneShot.translationMissingAPIKey
    case .invalidConfiguration: L10n.OneShot.translationInvalidConfiguration
    default: L10n.Agent.translationProviderUnavailable
    }
  }

  private func revealTranslationIfRequested(using proxy: ScrollViewProxy) {
    guard navigationState.agentAnchor == .translation else { return }
    withAnimation(.easeInOut(duration: 0.2)) {
      proxy.scrollTo("agent-translation", anchor: .center)
      highlightsTranslation = true
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
      withAnimation(.easeOut(duration: 0.35)) {
        highlightsTranslation = false
      }
    }
    navigationState.agentAnchor = nil
  }

  private var endpointDomainExample: String {
    switch selectedProtocol {
    case .openAICompatible, .openAIResponses: "https://api.openai.com/v1"
    case .anthropicMessages: "https://api.anthropic.com"
    }
  }

  private var permissionDescription: String {
    let screen = screenCaptureManager.hasPermission ? "Screen ✓" : "Screen —"
    let accessibility = accessibilityGranted ? "Accessibility ✓" : "Accessibility —"
    return "\(L10n.Agent.permissionDescription) · \(screen) · \(accessibility)"
  }

  private func updateShortcut(_ shortcut: ShortcutConfig?) -> Bool {
    switch shortcutValidator.validateGlobalShortcut(shortcut, for: .agentMode) {
    case .accept(let issue):
      shortcutIssue = issue
      agentShortcut = shortcut
      shortcutManager.setAgentModeShortcut(shortcut)
      return true
    case .reject(let issue):
      shortcutIssue = issue
      return false
    }
  }

  private func saveAPIKey(_ value: String) {
    do {
      try credentialStore.saveAPIKey(value)
      resetConnectionTest()
      apiKey = ""
      maskedStoredKey = credentialStore.maskedStoredAPIKey()
      keyOperationMessage = L10n.Agent.keyStored
    } catch {
      keyOperationMessage = error.localizedDescription
    }
  }

  private func resetConnectionTest() {
    connectionTestTask?.cancel()
    connectionTestTask = nil
    connectionTestID = nil
    connectionTestMessage = nil
    connectionTestSucceeded = false
  }

  private func testConnection() {
    resetConnectionTest()
    let id = UUID()
    let configuration = endpointConfiguration
    connectionTestID = id
    connectionTestTask = Task { @MainActor in
      defer {
        if connectionTestID == id {
          connectionTestID = nil
          connectionTestTask = nil
        }
      }
      do {
        try await LLMConnectionTester().test(configuration: configuration,
                                             apiKey: credentialStore.resolvedAPIKey())
        guard !Task.isCancelled, connectionTestID == id else { return }
        connectionTestSucceeded = true
        connectionTestMessage = L10n.Agent.connectionTestSuccess
      } catch is CancellationError {
        return
      } catch {
        guard !Task.isCancelled, connectionTestID == id else { return }
        connectionTestMessage = connectionTestErrorMessage(error)
      }
    }
  }

  private func connectionTestErrorMessage(_ error: Error) -> String {
    switch error as? LLMConnectionTestError {
    case .invalidConfiguration: L10n.Agent.connectionTestInvalidConfiguration
    case .missingKey: L10n.Agent.connectionTestMissingKey
    case .authenticationFailed: L10n.Agent.connectionTestAuthenticationFailed
    case .rateLimited: L10n.Agent.connectionTestRateLimited
    case .timedOut: L10n.Agent.connectionTestTimeout
    case .networkFailed: L10n.Agent.connectionTestNetworkFailed
    case .invalidResponse: L10n.Agent.connectionTestInvalidResponse
    case .providerFailed, nil: L10n.Agent.connectionTestProviderFailed
    }
  }

  private func refreshState() {
    refreshProviderDefaults()
    maskedStoredKey = credentialStore.maskedStoredAPIKey()
    accessibilityGranted = AXIsProcessTrusted()
    Task { await screenCaptureManager.checkPermission() }
  }

  /// @AppStorage 的声明默认值属于 OpenAI。字段从未保存时使用当前协议
  /// 默认值；只有端点和模型同时仍是另一协议的完整默认组合时才修复，
  /// 避免误改恰好与某个默认值相同的自定义单项。
  private func refreshProviderDefaults() {
    let defaults = UserDefaults.standard
    let endpointWasStored = defaults.object(forKey: PreferencesKeys.agentProviderEndpoint) != nil
    let modelWasStored = defaults.object(forKey: PreferencesKeys.agentProviderModel) != nil
    if !endpointWasStored {
      endpoint = AgentProviderConfiguration.defaultEndpoint(for: selectedProtocol)
    }
    if !modelWasStored {
      model = AgentProviderConfiguration.defaultModel(for: selectedProtocol)
    }

    if selectedProtocol != .anthropicMessages,
       AgentProviderConfiguration.legacyOpenAIEndpoints.contains(
         endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
       ),
       model.trimmingCharacters(in: .whitespacesAndNewlines)
       == AgentProviderConfiguration.defaultModel {
      endpoint = AgentProviderConfiguration.defaultEndpoint
    }

    if endpointWasStored, modelWasStored,
       AgentProviderAPIProtocol.allCases.contains(where: { otherProtocol in
         otherProtocol != selectedProtocol
           && endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
           == AgentProviderConfiguration.defaultEndpoint(for: otherProtocol)
           && model.trimmingCharacters(in: .whitespacesAndNewlines)
           == AgentProviderConfiguration.defaultModel(for: otherProtocol)
       }) {
      endpoint = AgentProviderConfiguration.defaultEndpoint(for: selectedProtocol)
      model = AgentProviderConfiguration.defaultModel(for: selectedProtocol)
    }
  }
}

private struct InlineEditableSettingField: View {
  private static let fieldWidth: CGFloat = 300
  private static let fieldHeight: CGFloat = 30
  private static let textAreaWidth: CGFloat = 248
  private static let actionAreaWidth: CGFloat = 52

  let value: String
  @Binding var draft: String
  let accessibilityLabel: String
  var isSecure = false
  let onSave: (String) -> Void
  var onEditingChanged: (Bool) -> Void = { _ in }

  @State private var isEditing = false
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 0) {
      LeftAlignedAppKitField(
        text: Binding(
          get: { isEditing ? draft : value },
          set: { draft = $0 }
        ),
        isSecure: isSecure,
        isEditing: isEditing,
        onSubmit: save,
        onCancel: cancel
      )
      .padding(.leading, 9)
      .frame(
        width: Self.textAreaWidth,
        height: Self.fieldHeight,
        alignment: .leading
      )
      .allowsHitTesting(isEditing)

      if isEditing {
        HStack(spacing: 2) {
          iconButton(
            "checkmark",
            tint: ShotPastePalette.accent,
            help: L10n.Common.save,
            action: save
          )
          .disabled(trimmedDraft.isEmpty)
          iconButton(
            "xmark",
            tint: ShotPastePalette.secondaryText,
            help: L10n.Common.cancel,
            action: cancel
          )
        }
        .frame(width: Self.actionAreaWidth, height: Self.fieldHeight)
      } else {
        HStack {
          Spacer(minLength: 0)
          Image(systemName: "pencil")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(ShotPastePalette.secondaryText)
            .opacity(isHovering ? 0.85 : 0.35)
            .padding(.trailing, 9)
        }
        .frame(width: Self.actionAreaWidth, height: Self.fieldHeight)
      }
    }
    .frame(width: Self.fieldWidth, height: Self.fieldHeight)
    .background(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .fill(isEditing ? ShotPastePalette.card : (isHovering ? ShotPastePalette.hover.opacity(0.65) : ShotPastePalette.card))
    )
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .strokeBorder(
          isEditing ? ShotPastePalette.action : (isHovering ? ShotPastePalette.secondaryText.opacity(0.5) : ShotPastePalette.border),
          lineWidth: isEditing ? 1.5 : 1
        )
    )
    .clipped()
    .contentShape(Rectangle())
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isEditing)
    .onHover { isHovering = $0 }
    .onTapGesture {
      guard !isEditing else { return }
      beginEditing()
    }
    .onAppear(perform: synchronizeDisplayValue)
    .onChange(of: value) { _ in
      guard !isEditing else { return }
      synchronizeDisplayValue()
    }
    .onChange(of: isEditing) { onEditingChanged($0) }
    .onDisappear { onEditingChanged(false) }
    .accessibilityLabel(accessibilityLabel)
  }

  private var trimmedDraft: String {
    draft.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func beginEditing() {
    draft = isSecure ? "" : value
    isEditing = true
  }

  private func save() {
    guard !trimmedDraft.isEmpty else { return }
    onSave(trimmedDraft)
    isEditing = false
  }

  private func cancel() {
    synchronizeDisplayValue()
    isEditing = false
  }

  private func synchronizeDisplayValue() {
    draft = value
  }

  private func iconButton(
    _ systemName: String,
    tint: Color,
    help: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 11, weight: .semibold))
    }
    .buttonStyle(ShotPasteIconButtonStyle(size: 22, cornerRadius: Size.radiusSm, isActiveTint: tint))
    .help(help)
    .accessibilityLabel(help)
  }
}

struct LeftAlignedAppKitField: NSViewRepresentable {
  @Binding var text: String
  let isSecure: Bool
  let isEditing: Bool
  let onSubmit: () -> Void
  var onCancel: () -> Void = {}

  func makeCoordinator() -> Coordinator {
    Coordinator(parent: self)
  }

  func makeNSView(context: Context) -> NSTextField {
    let textField: NSTextField = isSecure ? NSSecureTextField() : NSTextField()
    textField.delegate = context.coordinator
    textField.isBordered = false
    textField.drawsBackground = false
    textField.focusRingType = .none
    textField.alignment = .left
    textField.usesSingleLineMode = true
    textField.lineBreakMode = .byTruncatingTail
    textField.font = .systemFont(ofSize: NSFont.systemFontSize)
    textField.textColor = .labelColor
    textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return textField
  }

  func updateNSView(_ textField: NSTextField, context: Context) {
    context.coordinator.parent = self
    Self.update(textField, text: text, isEditing: isEditing)
  }

  static func update(_ textField: NSTextField, text: String, isEditing: Bool) {
    // End the shared field editor before replacing its value. Otherwise AppKit
    // can restore the previous editor contents when the field loses focus.
    if !isEditing, textField.currentEditor() != nil {
      textField.window?.makeFirstResponder(nil)
    }
    if textField.stringValue != text {
      textField.stringValue = text
    }
    textField.alignment = .left
    textField.isEditable = isEditing
    textField.isSelectable = isEditing

    if isEditing, textField.window?.firstResponder !== textField.currentEditor() {
      DispatchQueue.main.async {
        guard textField.isEditable else { return }
        textField.window?.makeFirstResponder(textField)
      }
    }
  }

  final class Coordinator: NSObject, NSTextFieldDelegate {
    var parent: LeftAlignedAppKitField

    init(parent: LeftAlignedAppKitField) {
      self.parent = parent
    }

    func controlTextDidChange(_ notification: Notification) {
      guard let textField = notification.object as? NSTextField else { return }
      parent.text = textField.stringValue
    }

    func control(
      _: NSControl,
      textView _: NSTextView,
      doCommandBy commandSelector: Selector
    ) -> Bool {
      if commandSelector == #selector(NSResponder.insertNewline(_:)) {
        parent.onSubmit()
        return true
      }
      if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
        parent.onCancel()
        return true
      }
      return false
    }
  }
}
