import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class TranscriptionResultsModel: ObservableObject {
  static let shared = TranscriptionResultsModel()
  @Published private(set) var results: [TranscriptionResultSummary] = []
  @Published private(set) var artifacts: [TranscriptionArtifact] = []
  @Published var selectedID: TranscriptionResultID? {
    didSet {
      if oldValue != selectedID { artifacts = []; selectedArtifact = .raw; message = nil }
    }
  }
  @Published var selectedArtifact: TranscriptionArtifactKind = .raw
  @Published var search = ""
  @Published var filter = 0
  @Published var message: String?
  @Published private(set) var actions: Set<TranscriptionResultID> = []
  @Published private var historyLinks: [UUID: TranscriptionResultID] = [:]
  private var tasks: [UUID: Task<Void, Never>] = [:]
  private var startingURLs: Set<URL> = []
  private var pendingMediaURL: URL?
  private var refreshing = false
  private let repository: TranscriptionResultsRepository

  init(repository: TranscriptionResultsRepository = .shared) { self.repository = repository }

  var filteredResults: [TranscriptionResultSummary] {
    results.filter {
      (filter == 0 || (filter == 1 && $0.isAudio) || (filter == 2 && !$0.isAudio))
        && (search.isEmpty || ($0.title + " " + $0.date.formatted(date: .numeric, time: .shortened))
          .localizedStandardContains(search))
    }
  }
  var selected: TranscriptionResultSummary? { results.first { $0.id == selectedID } }
  var artifact: TranscriptionArtifact? { artifacts.first { $0.id == selectedArtifact } }

  func resultID(for record: CaptureHistoryRecord) -> TranscriptionResultID? {
    guard record.captureType == .audio || record.captureType == .video || record.captureType == .file else { return nil }
    if let id = historyLinks[record.id], results.contains(where: { $0.id == id }) { return id }
    return results.first { $0.matches(historyID: record.id, mediaURL: record.fileURL) }?.id
  }

  func focus(_ id: TranscriptionResultID? = nil, mediaURL: URL? = nil) {
    search = ""; filter = 0; message = nil
    pendingMediaURL = mediaURL
    if id != nil || mediaURL != nil { selectedID = id; artifacts = []; selectedArtifact = .raw }
    Task { await refresh() }
  }

  func refresh() async {
    guard !refreshing else { return }
    refreshing = true
    defer { refreshing = false }
    let next = await repository.summaries()
    let links = await repository.historyLinks()
    if links != historyLinks { historyLinks = links }
    if next != results { results = next }
    if let url = pendingMediaURL,
       let match = results.first(where: { $0.mediaURLs.contains(url) }) {
      selectedID = match.id; pendingMediaURL = nil
    }
    if selectedID == nil, pendingMediaURL == nil { selectedID = filteredResults.first?.id }
    await loadSelection()
  }

  func loadSelection() async {
    guard let id = selectedID else { artifacts = []; return }
    let next = await repository.artifacts(for: id)
    guard selectedID == id else { return }
    if next != artifacts { artifacts = next }
  }

  func startVideo(url: URL, configuration: RecordingTranscriptionConfiguration, automaticAI: Bool) {
    guard startingURLs.insert(url).inserted else { return }
    let token = UUID()
    tasks[token] = Task {
      defer { startingURLs.remove(url); tasks[token] = nil }
      do {
        _ = try await VolcengineRecordingTranscriptionService().transcribe(
          recordingURL: url, configuration: configuration, automaticAI: automaticAI)
      } catch is CancellationError { /* Durable cancellation is shown in the list. */ }
      catch { message = (error as? LocalizedError)?.errorDescription ?? L10n.TranscriptionResults.failed }
      await refresh()
    }
  }

  func retry(_ id: TranscriptionResultID, processAI: Bool = false, resubmit: Bool = false) {
    guard actions.insert(id).inserted else { return }
    let token = UUID()
    tasks[token] = Task {
      defer { actions.remove(id); tasks[token] = nil }
      do {
        if resubmit { try await repository.resubmit(id) }
        else { try await repository.retry(id, processAI: processAI) }
      }
      catch { message = (error as? LocalizedError)?.errorDescription ?? L10n.RecordingTranscription.processingFailed }
      await refresh()
    }
  }

  func cancel(_ id: TranscriptionResultID) {
    Task {
      do { try await repository.cancel(id) }
      catch { message = L10n.TranscriptionResults.failed }
      await refresh()
    }
  }

  func copy() {
    guard let artifact else { return }
    NSPasteboard.general.clearContents()
    if NSPasteboard.general.setString(artifact.text, forType: .string) {
      message = L10n.Common.copiedToClipboard
    }
  }

  func save(in window: NSWindow?) {
    guard let artifact, let selected, let window else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.plainText]
    panel.canCreateDirectories = true
    let base = selected.isAudio
      ? "audio-" + selected.date.formatted(.iso8601.year().month().day().dateSeparator(.dash))
      : (selected.mediaURLs.first?.deletingPathExtension().lastPathComponent ?? "transcript")
    panel.nameFieldStringValue = base + "-" + artifact.id.rawValue + ".txt"
    panel.beginSheetModal(for: window) { [weak self] response in
      guard response == .OK, let url = panel.url else { return }
      do {
        try artifact.exportText.write(to: url, atomically: true, encoding: .utf8)
        self?.message = L10n.RecordingTranscription.saved(url.lastPathComponent)
      } catch { self?.message = L10n.RecordingTranscription.saveFailed }
    }
  }
}

@MainActor
final class TranscriptionResultsWindowController: NSWindowController, NSWindowDelegate {
  static let shared = TranscriptionResultsWindowController()
  private var polling: Task<Void, Never>?
  private var appearanceObserver: AnyCancellable?

  private init() {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 660),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    window.title = L10n.TranscriptionResults.title
    window.minSize = NSSize(width: 820, height: 520)
    window.isReleasedWhenClosed = false
    window.setFrameAutosaveName("TranscriptionResults")
    window.appearance = ThemeManager.shared.nsAppearance
    window.backgroundColor = WindowSurfacePalette.backgroundColor(for: ThemeManager.shared.preferredAppearance)
    window.center()
    super.init(window: window)
    window.delegate = self
    window.contentView = NSHostingView(rootView: TranscriptionResultsView(model: .shared,
      onSave: { [weak window] in TranscriptionResultsModel.shared.save(in: window) }))
    appearanceObserver = ThemeManager.shared.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak window] _ in
        window?.appearance = ThemeManager.shared.nsAppearance
        window?.backgroundColor = WindowSurfacePalette.backgroundColor(for: ThemeManager.shared.preferredAppearance)
      }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func show(_ id: TranscriptionResultID? = nil, mediaURL: URL? = nil) {
    TranscriptionResultsModel.shared.focus(id, mediaURL: mediaURL)
    HistoryFloatingManager.shared.hide()
    window?.appearance = ThemeManager.shared.nsAppearance
    window?.backgroundColor = WindowSurfacePalette.backgroundColor(for: ThemeManager.shared.preferredAppearance)
    showWindow(nil)
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    polling?.cancel()
    polling = Task {
      while !Task.isCancelled {
        await TranscriptionResultsModel.shared.refresh()
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
      }
    }
  }

  func windowWillClose(_ notification: Notification) { polling?.cancel(); polling = nil }
}

private struct TranscriptionResultsView: View {
  @ObservedObject var model: TranscriptionResultsModel
  @ObservedObject private var theme = ThemeManager.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @FocusState private var isSearchFocused: Bool
  @State private var pendingResubmission: TranscriptionResultID?
  let onSave: () -> Void

  var body: some View {
    HSplitView {
      sidebar.frame(minWidth: 272, idealWidth: 308, maxWidth: 380)
      detail.frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(ShotPastePalette.window)
    .preferredColorScheme(theme.systemAppearance)
    .onChange(of: model.selectedID) { _ in
      model.selectedArtifact = .raw
      model.message = nil
      Task { await model.loadSelection() }
    }
    .onChange(of: model.filter) { _ in selectVisibleResult() }
    .onChange(of: model.search) { _ in selectVisibleResult() }
    .alert(L10n.CloudTranscription.resubmit, isPresented: Binding(
      get: { pendingResubmission != nil },
      set: { if !$0 { pendingResubmission = nil } }), presenting: pendingResubmission) { id in
      Button(L10n.CloudTranscription.resubmit) { model.retry(id, resubmit: true) }
      Button(L10n.Common.cancel, role: .cancel) {}
    } message: { _ in Text(L10n.CloudTranscription.uncertain) }
    .background(keyboardShortcutHooks)
  }

  private var keyboardShortcutHooks: some View {
    Group {
      Button("") { isSearchFocused = true }
        .keyboardShortcut("f", modifiers: .command)
      Button("") { selectArtifact(index: 0) }
        .keyboardShortcut("1", modifiers: .command)
      Button("") { selectArtifact(index: 1) }
        .keyboardShortcut("2", modifiers: .command)
      Button("") { selectArtifact(index: 2) }
        .keyboardShortcut("3", modifiers: .command)
    }
    .frame(width: 0, height: 0)
    .opacity(0)
    .accessibilityHidden(true)
  }

  private func selectArtifact(index: Int) {
    let cases = TranscriptionArtifactKind.allCases
    guard cases.indices.contains(index), model.selected != nil else { return }
    model.selectedArtifact = cases[index]
  }

  private func selectVisibleResult() {
    if !model.filteredResults.contains(where: { $0.id == model.selectedID }) {
      model.selectedID = model.filteredResults.first?.id
    }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
              .font(.system(size: 12, weight: .semibold))
              .foregroundStyle(isSearchFocused ? ShotPastePalette.accent : ShotPastePalette.secondaryText)

            TextField(L10n.TranscriptionResults.search, text: $model.search)
              .textFieldStyle(.plain)
              .font(ShotPasteTypography.subheadline)
              .focused($isSearchFocused)

            if !model.search.isEmpty {
              Button {
                model.search = ""
              } label: {
                Image(systemName: "xmark.circle.fill")
                  .font(.system(size: 12))
                  .foregroundStyle(ShotPastePalette.secondaryText)
              }
              .buttonStyle(.plain)
              .accessibilityLabel(L10n.PreferencesHistory.clearSelection)
            }
          }
          .padding(.horizontal, 9)
          .frame(height: 30)
          .background(ShotPastePalette.card, in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
              .strokeBorder(
                isSearchFocused ? ShotPastePalette.accent : ShotPastePalette.border,
                lineWidth: isSearchFocused ? 1.5 : 1
              )
          )

          Text("\(model.filteredResults.count)")
            .font(ShotPasteTypography.monoSmall)
            .monospacedDigit()
            .foregroundStyle(ShotPastePalette.secondaryText)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(ShotPastePalette.surfaceSubtle, in: Capsule())
        }

        Picker(L10n.TranscriptionResults.filter, selection: $model.filter) {
          Text(L10n.TranscriptionResults.all).tag(0)
          Text(L10n.TranscriptionResults.audio).tag(1)
          Text(L10n.TranscriptionResults.video).tag(2)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
      }
      .padding(.horizontal, 14)
      .padding(.top, 14)
      .padding(.bottom, 12)

      Divider()

      if model.filteredResults.isEmpty {
        VStack(spacing: 10) {
          Image(systemName: model.results.isEmpty ? "text.bubble" : "magnifyingglass")
            .font(.system(size: 24, weight: .medium))
            .foregroundStyle(ShotPastePalette.secondaryText.opacity(0.75))
          Text(model.results.isEmpty ? L10n.TranscriptionResults.empty : L10n.TranscriptionResults.noMatches)
            .font(ShotPasteTypography.subheadline)
            .foregroundStyle(ShotPastePalette.secondaryText)
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        List(selection: $model.selectedID) {
          ForEach(model.filteredResults) { result in
            let isSelected = model.selectedID == result.id
            HStack(alignment: .top, spacing: 10) {
              ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                  .fill(isSelected ? Color.white.opacity(0.22) : ShotPastePalette.accentSubtle)
                  .frame(width: 28, height: 28)

                if result.isRunning || model.actions.contains(result.id) {
                  ProgressView()
                    .controlSize(.mini)
                } else {
                  Image(systemName: result.isAudio ? "waveform" : "video")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : ShotPastePalette.accent)
                }
              }
              .padding(.top, 1)

              VStack(alignment: .leading, spacing: 4) {
                Text(result.title)
                  .font(ShotPasteTypography.subheadline)
                  .fontWeight(.semibold)
                  .lineLimit(2)

                Text(result.date, format: .dateTime.year().month().day().hour().minute())
                  .font(ShotPasteTypography.caption)
                  .foregroundStyle(isSelected ? Color.white.opacity(0.8) : ShotPastePalette.secondaryText)

                HStack(spacing: 5) {
                  Circle()
                    .fill(statusDotColor(for: result, isSelected: isSelected))
                    .frame(width: 6, height: 6)
                  Text(result.status)
                    .font(ShotPasteTypography.badge)
                    .foregroundStyle(statusTextColor(for: result, isSelected: isSelected))
                    .lineLimit(1)
                }
              }
            }
            .padding(.vertical, 6)
            .tag(result.id)
            .accessibilityElement(children: .combine)
          }
        }
        .listStyle(.sidebar)
      }

      Divider()

      HStack {
        Button {
          HistoryFloatingManager.shared.showClipboardHistory()
        } label: {
          Label(L10n.Actions.openHistory, systemImage: "clock.arrow.circlepath")
            .font(ShotPasteTypography.caption)
            .fontWeight(.medium)
        }
        .buttonStyle(ShotPastePillButtonStyle(cornerRadius: Size.radiusMd, horizontalPadding: 10, minHeight: 28))
        Spacer()
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
    }
    .background(ShotPastePalette.chrome)
  }

  private func statusDotColor(for result: TranscriptionResultSummary, isSelected: Bool) -> Color {
    if isSelected { return Color.white.opacity(0.9) }
    if result.stage == .failed { return ShotPastePalette.warning }
    if result.isRunning { return ShotPastePalette.accent }
    return ShotPastePalette.success
  }

  private func statusTextColor(for result: TranscriptionResultSummary, isSelected: Bool) -> Color {
    if isSelected { return Color.white.opacity(0.86) }
    if result.stage == .failed { return ShotPastePalette.warning }
    return ShotPastePalette.secondaryText
  }

  @ViewBuilder private var detail: some View {
    if let result = model.selected {
      VStack(alignment: .leading, spacing: 16) {
        HStack(alignment: .top, spacing: 12) {
          VStack(alignment: .leading, spacing: 4) {
            Text(result.title)
              .font(ShotPasteTypography.title)
              .foregroundStyle(ShotPastePalette.text)
              .textSelection(.enabled)
            Text(result.date, format: .dateTime.year().month().day().hour().minute())
              .font(ShotPasteTypography.subheadline)
              .foregroundStyle(ShotPastePalette.secondaryText)
          }
          Spacer()
          if let url = result.mediaURLs.first, FileManager.default.fileExists(atPath: url.path) {
            Button {
              NSWorkspace.shared.activateFileViewerSelecting([url])
            } label: {
              Label(L10n.Common.openInFinder, systemImage: "folder")
                .font(ShotPasteTypography.subheadline)
            }
            .buttonStyle(ShotPastePillButtonStyle(cornerRadius: Size.radiusMd, horizontalPadding: 11, minHeight: 30))
          }
        }

        // Grouped status + workflow actions bar
        HStack(spacing: 10) {
          if result.isRunning || model.actions.contains(result.id) {
            ProgressView().controlSize(.small)
            Text(result.status)
              .font(ShotPasteTypography.subheadline)
              .foregroundStyle(ShotPastePalette.text)
          } else {
            StatusBadge(
              label: result.status,
              tint: result.stage == .failed
                ? ShotPastePalette.warning
                : (result.stage == .waitingForModel ? ShotPastePalette.secondaryText : ShotPastePalette.success)
            )
          }
          Spacer()
          if result.isRunning && result.stage != .polishing && result.stage != .organizing {
            Button(L10n.Common.cancel, role: .destructive) { model.cancel(result.id) }
              .buttonStyle(.bordered)
              .controlSize(.small)
          } else if result.stage == .failed || result.stage == .waitingForModel {
            if result.requiresResubmission {
              Button(L10n.CloudTranscription.resubmit) { pendingResubmission = result.id }
                .buttonStyle(.borderedProminent)
                .tint(ShotPastePalette.action)
                .controlSize(.small)
                .disabled(model.actions.contains(result.id))
            } else {
              Button(L10n.CloudTranscription.resume) { model.retry(result.id) }
                .buttonStyle(.borderedProminent)
                .tint(ShotPastePalette.action)
                .controlSize(.small)
                .disabled(model.actions.contains(result.id))
            }
          }
          if model.artifacts.contains(where: { $0.id == .raw }) && !result.isRunning
            && !model.artifacts.contains(where: { $0.id == .polished }) {
            Button(L10n.TranscriptionResults.processAI) { model.retry(result.id, processAI: true) }
              .buttonStyle(.borderedProminent)
              .tint(ShotPastePalette.action)
              .controlSize(.small)
              .disabled(model.actions.contains(result.id))
          }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(ShotPastePalette.card, in: RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous)
            .strokeBorder(ShotPastePalette.border, lineWidth: 1)
        )

        Picker(L10n.TranscriptionResults.artifact, selection: $model.selectedArtifact) {
          ForEach(TranscriptionArtifactKind.allCases) { kind in Text(kind.title).tag(kind) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()

        if let artifact = model.artifact {
          ScrollView {
            Text(artifact.exportText.isEmpty ? L10n.RecordingTranscription.emptyTranscript : artifact.exportText)
              .font(.system(size: 13.5))
              .lineSpacing(5)
              .foregroundStyle(ShotPastePalette.text)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .topLeading)
              .padding(20)
          }
          .background(ShotPastePalette.card, in: RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous)
              .strokeBorder(ShotPastePalette.border, lineWidth: 1)
          )
          .id("\(String(describing: result.id))-\(artifact.id.rawValue)")
        } else {
          VStack(spacing: 12) {
            ZStack {
              Circle()
                .fill(ShotPastePalette.surfaceSubtle)
                .frame(width: 56, height: 56)
              Image(systemName: result.isRunning ? "waveform" : "doc.text")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(ShotPastePalette.secondaryText)
            }
            Text(result.isRunning ? L10n.TranscriptionResults.processingNote : L10n.TranscriptionResults.unavailable)
              .font(ShotPasteTypography.body)
              .foregroundStyle(ShotPastePalette.secondaryText)
              .multilineTextAlignment(.center)
              .frame(maxWidth: 320)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(ShotPastePalette.surfaceSubtle.opacity(0.5), in: RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous)
              .strokeBorder(ShotPastePalette.border, lineWidth: 1)
          )
        }

        Divider()

        HStack(spacing: 10) {
          Text(model.message ?? L10n.TranscriptionResults.savedLocally)
            .font(ShotPasteTypography.caption)
            .foregroundStyle(model.message != nil ? ShotPastePalette.accent : ShotPastePalette.secondaryText)
            .textSelection(.enabled)
            .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: model.message)

          Spacer()

          Button {
            model.copy()
          } label: {
            Label(L10n.Common.copy, systemImage: "doc.on.doc")
          }
          .buttonStyle(.bordered)
          .keyboardShortcut("c", modifiers: [.command, .shift])
          .disabled(model.artifact == nil)

          Button(action: onSave) {
            Label(L10n.RecordingTranscription.saveButton, systemImage: "square.and.arrow.down")
          }
          .buttonStyle(.borderedProminent)
          .tint(ShotPastePalette.action)
          .keyboardShortcut("s")
          .disabled(model.artifact == nil)
        }
      }
      .padding(22)
    } else {
      VStack(spacing: 14) {
        ZStack {
          Circle()
            .fill(ShotPastePalette.surfaceSubtle)
            .frame(width: 68, height: 68)
            .overlay(Circle().strokeBorder(ShotPastePalette.border, lineWidth: 1))
          Image(systemName: "text.bubble")
            .font(.system(size: 28, weight: .medium))
            .foregroundStyle(ShotPastePalette.secondaryText)
        }
        Text(L10n.TranscriptionResults.title)
          .font(ShotPasteTypography.title)
          .foregroundStyle(ShotPastePalette.text)
        Text(model.message ?? L10n.TranscriptionResults.empty)
          .font(ShotPasteTypography.body)
          .foregroundStyle(ShotPastePalette.secondaryText)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 340)
      }
      .padding(36)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}
