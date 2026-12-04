//
//  HistoryExpandedCaptureCardView.swift
//  ShotPaste
//
//  Rich card for the expanded floating history browser
//

import SwiftUI

struct HistoryExpandedCaptureCardView: View, Equatable {
  let record: CaptureHistoryRecord
  let isSelected: Bool
  let backgroundStyle: HistoryBackgroundStyle
  let onTap: () -> Void

  static func == (lhs: HistoryExpandedCaptureCardView, rhs: HistoryExpandedCaptureCardView) -> Bool {
    lhs.record == rhs.record &&
      lhs.isSelected == rhs.isSelected &&
      lhs.backgroundStyle == rhs.backgroundStyle
  }

  @Environment(\.colorScheme) private var colorScheme
  @ObservedObject private var transcriptionResults = TranscriptionResultsModel.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var thumbnailImage: NSImage?
  @State private var resolvedAudioDuration: TimeInterval?
  @State private var resolvedAudioDurationRecordID: UUID?
  @State private var resolvedAudioProcessingStatus: CaptureHistoryAudioProcessingStatus?
  @State private var isHovering = false
  @State private var fileExists = true
  @State private var isVisible = false

  var body: some View {
    VStack(spacing: 8) {
      preview

      VStack(alignment: .leading, spacing: 5) {
        Text(record.displayTitle)
          .font(ShotPasteTypography.subheadline)
          .foregroundColor(ShotPastePalette.text)
          .lineLimit(1)
          .truncationMode(.middle)

        Text(relativeTimeString(from: record.capturedAt))
          .font(ShotPasteTypography.caption)
          .foregroundColor(ShotPastePalette.secondaryText)

        if let status = resolvedAudioProcessingStatus ?? record.audioProcessingStatus {
          Text(status.displayName)
            .font(ShotPasteTypography.badge)
            .foregroundColor(ShotPastePalette.secondaryText)
            .lineLimit(1)
        }
        if let resultID = transcriptionResults.resultID(for: record) {
          Button {
            TranscriptionResultsWindowController.shared.show(resultID)
          } label: {
            Label(L10n.TranscriptionResults.view, systemImage: "text.bubble")
              .font(ShotPasteTypography.badge)
              .foregroundStyle(ShotPastePalette.accent)
              .padding(.horizontal, 7)
              .padding(.vertical, 3)
              .background(ShotPastePalette.accentSubtle, in: Capsule())
          }
          .buttonStyle(.plain)
          .help(L10n.TranscriptionResults.view)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(10)
    .background(cardBackground, in: RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous)
        .strokeBorder(cardBorderColor, lineWidth: isSelected ? 2 : 1)
    )
    .shadow(color: cardShadowColor, radius: isSelected ? 14 : (isHovering ? 8 : 3), x: 0, y: isSelected ? 6 : (isHovering ? 4 : 2))
    .contentShape(RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous))
    .scaleEffect(isSelected ? 1.01 : (isHovering ? 1.005 : 1))
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion), value: isSelected)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isHovering)
    .onHover { hovering in
      isHovering = hovering
    }
    .onTapGesture {
      onTap()
    }
    .simultaneousGesture(
      TapGesture(count: 2).onEnded {
        openItem()
      }
    )
    .onAppear {
      isVisible = true
      resolvedAudioProcessingStatus = record.audioProcessingStatus
      checkFileExistence()
    }
    .onDisappear {
      isVisible = false
    }
    .onReceive(NotificationCenter.default.publisher(
      for: AudioHistoryProcessingStatusStore.didChangeNotification
    )) { _ in
      resolvedAudioProcessingStatus = record.audioProcessingStatus
    }
    .task(id: thumbnailTaskID, priority: .utility) {
      guard isVisible else { return }
      await loadThumbnail()
    }
    .task(id: audioMetadataTaskID, priority: .utility) {
      await loadAudioMetadataIfNeeded()
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(record.displayTitle)
    .accessibilityValue(accessibilityValue)
    .accessibilityHint(L10n.Common.open)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityAction(.default) {
      onTap()
    }
    .accessibilityAction(named: Text(L10n.Common.open)) {
      openItem()
    }
  }

  private var accessibilityValue: String {
    [
      record.formattedDate,
      displayedDuration,
      fileExists ? record.formattedFileSize : L10n.Common.fileMissing,
    ]
    .compactMap { $0 }
    .joined(separator: ", ")
  }

  private var preview: some View {
    GeometryReader { geometry in
      ZStack(alignment: .bottomTrailing) {
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .fill(previewBackground)

        if record.captureType == .text {
          Text(record.textPreview ?? "")
            .font(.system(size: 12, design: .rounded))
            .foregroundStyle(ShotPastePalette.text.opacity(0.86))
            .lineLimit(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(12)
        } else if record.captureType == .audio {
          VStack(spacing: 6) {
            Image(systemName: record.captureType.systemIconName)
              .font(.system(size: 30, weight: .medium))
            Text(record.fileURL.pathExtension.uppercased())
              .font(ShotPasteTypography.monoSmall)
          }
          .foregroundColor(ShotPastePalette.secondaryText.opacity(0.85))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isVisible, let thumbnailImage {
          Image(nsImage: thumbnailImage)
            .resizable()
            .scaledToFill()
            .frame(width: geometry.size.width, height: geometry.size.height)
        } else {
          Image(systemName: record.captureType.systemIconName)
            .font(.system(size: 28, weight: .medium))
            .foregroundColor(ShotPastePalette.secondaryText.opacity(0.6))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }

        if !fileExists {
          Rectangle()
            .fill(Color.black.opacity(0.48))

          VStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
              .font(.system(size: 16))
            Text(L10n.Common.fileMissing)
              .font(ShotPasteTypography.badge)
          }
          .foregroundColor(.white)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }

        if let duration = displayedDuration, record.captureType != .screenshot {
          Text(duration)
            .font(ShotPasteTypography.badge)
            .monospacedDigit()
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Color.black.opacity(0.72), in: Capsule())
            .foregroundColor(.white)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }

        if isHovering, fileExists {
          HStack(spacing: 5) {
            quickActionButton(
              systemName: "doc.on.doc",
              help: L10n.Common.copy,
              action: copyItem
            )
            quickActionButton(
              systemName: "arrow.up.forward.square",
              help: L10n.Common.open,
              action: openItem
            )
          }
          .padding(7)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
          .transition(.opacity)
        }

        HStack(spacing: 8) {
          typeBadge
        }
        .padding(8)
      }
      .clipShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
          .strokeBorder(previewBorderColor, lineWidth: 1)
      )
    }
    .aspectRatio(16 / 10, contentMode: .fit)
  }

  private func quickActionButton(
    systemName: String,
    help: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundColor(.white)
        .frame(width: 24, height: 24)
        .background(Color.black.opacity(0.68), in: Circle())
        .overlay(
          Circle()
            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
        )
    }
    .buttonStyle(.plain)
    .help(help)
    .accessibilityLabel(help)
  }

  private func copyItem() {
    guard fileExists else { return }
    HistoryWindowController.shared.copyToClipboard([record])
  }

  private var cardBackground: AnyShapeStyle {
    AnyShapeStyle(ShotPastePalette.card.opacity(backgroundStyle == .solid ? 1 : 0.94))
  }

  private var cardBorderColor: Color {
    if isSelected { return ShotPastePalette.accent }
    return isHovering ? ShotPastePalette.secondaryText : ShotPastePalette.border
  }

  private var cardShadowColor: Color {
    if isSelected {
      return Color.black.opacity(colorScheme == .dark ? 0.28 : 0.14)
    }

    return Color.black.opacity(colorScheme == .dark ? 0.18 : 0.08)
  }

  private var previewBackground: Color {
    ShotPastePalette.window
  }

  private var previewBorderColor: Color {
    ShotPastePalette.border
  }

  private var typeBadge: some View {
    Image(systemName: record.captureType.systemIconName)
      .font(.system(size: 10, weight: .semibold))
      .foregroundColor(ShotPastePalette.text)
      .frame(width: 24, height: 24)
      .background(ShotPastePalette.chrome, in: Circle())
      .overlay(
        Circle()
          .stroke(Color.white.opacity(colorScheme == .dark ? 0.1 : 0.55), lineWidth: 1)
      )
  }

  private func relativeTimeString(from date: Date) -> String {
    HistoryFormatterCache.relativeShort.localizedString(for: date, relativeTo: Date())
  }

  @MainActor
  private func loadThumbnail() async {
    guard record.captureType != .audio else {
      thumbnailImage = nil
      return
    }
    let image = await HistoryThumbnailGenerator.shared.loadThumbnailImage(for: record)
    guard !Task.isCancelled else { return }
    thumbnailImage = image
  }

  private var thumbnailTaskID: String {
    let id = record.thumbnailPath ?? record.id.uuidString
    return isVisible ? id : "hidden-\(record.id.uuidString)"
  }

  private var audioMetadataTaskID: String {
    "\(record.id.uuidString)-audio-duration-\(record.duration.map { "\($0)" } ?? "missing")"
  }

  private var displayedDuration: String? {
    if resolvedAudioDurationRecordID == record.id, let duration = resolvedAudioDuration {
      return CaptureHistoryRecord.formattedDuration(for: duration)
    }
    return record.formattedDuration
  }

  @MainActor
  private func loadAudioMetadataIfNeeded() async {
    guard record.captureType == .audio,
          record.duration == nil,
          FileManager.default.fileExists(atPath: record.filePath)
    else { return }

    let duration = await AudioHistoryMetadataLoader.duration(for: record.fileURL)
    guard !Task.isCancelled, let duration else { return }
    resolvedAudioDurationRecordID = record.id
    resolvedAudioDuration = duration
    CaptureHistoryStore.shared.updateDuration(id: record.id, duration: duration)
  }

  private func checkFileExistence() {
    let url = record.fileURL
    let path = record.filePath
    let access = SandboxFileAccessManager.shared.beginAccessingURL(url)
    Task {
      let exists = await Task.detached(priority: .utility) {
        FileManager.default.fileExists(atPath: path)
      }.value
      access.stop()
      fileExists = exists
    }
  }

  private func openItem() {
    guard fileExists else { return }
    HistoryWindowController.shared.openItem(record)
  }
}
