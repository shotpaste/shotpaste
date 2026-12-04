//
//  HistoryFloatingContentView.swift
//  ShotPaste
//
//  SwiftUI content for the floating history panel
//

import Combine
import SwiftUI

struct HistoryFloatingContentView: View {
  @ObservedObject var manager: HistoryFloatingManager
  @ObservedObject private var themeManager = ThemeManager.shared
  @ObservedObject private var store = CaptureHistoryStore.shared
  @AppStorage(PreferencesKeys.historyBackgroundStyle) private var backgroundStyle: HistoryBackgroundStyle =
    .defaultStyle
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var colorSchemeContrast
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @FocusState private var isSearchFocused: Bool
  @State private var selectedId: UUID? = nil
  @State private var expandedSelectedIds: Set<UUID> = []
  @State private var expandedLastSelectedId: UUID?
  @State private var isExpandedGridReady = false
  @State private var expandedGridWarmupTask: Task<Void, Never>?
  @State private var isTimeFilterHovering = false
  @State private var isClearSearchHovering = false
  @StateObject private var scrollController = HistoryScrollController()
  @StateObject private var searchViewModel: HistorySearchViewModel

  init(manager: HistoryFloatingManager) {
    self.manager = manager
    _searchViewModel = StateObject(wrappedValue: HistorySearchViewModel(
      searchTextPublisher: manager.$searchText.eraseToAnyPublisher(),
      selectedFilterPublisher: manager.$expandedFilter.eraseToAnyPublisher(),
      selectedTimeFilterPublisher: manager.$expandedTimeFilter.eraseToAnyPublisher()
    ))
  }

  private var expandedRecords: [CaptureHistoryRecord] {
    searchViewModel.filteredRecords
  }

  private var activeRecords: [CaptureHistoryRecord] {
    expandedRecords
  }

  private var activeRecordIDs: [UUID] {
    activeRecords.map(\.id)
  }

  private var expandedRecordIDs: [UUID] {
    expandedRecords.map(\.id)
  }

  private var expandedSelectedRecords: [CaptureHistoryRecord] {
    expandedRecords.filter { expandedSelectedIds.contains($0.id) }
  }

  private var basePanelSize: CGSize {
    HistoryFloatingLayout.basePanelSize
  }

  private var resolvedPanelScale: CGFloat {
    HistoryFloatingLayout.effectiveScale(
      for: manager.panelScale,
      on: ScreenUtility.activeScreen()
    )
  }

  private var scaledPanelSize: CGSize {
    HistoryFloatingLayout.panelSize(
      for: manager.panelScale,
      on: ScreenUtility.activeScreen()
    )
  }

  var body: some View {
    expandedContent
      .frame(width: basePanelSize.width, height: basePanelSize.height)
      .background(HistoryBackdropView(style: backgroundStyle))
      .overlay(panelBorder)
      .scaleEffect(resolvedPanelScale)
      .frame(width: scaledPanelSize.width, height: scaledPanelSize.height)
      .preferredColorScheme(themeManager.systemAppearance)
      .task {
        while !Task.isCancelled {
          await TranscriptionResultsModel.shared.refresh()
          do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
      }
      .onAppear {
        syncSelectionIfNeeded()
        syncExpandedGridPresentation()
      }
      .onDisappear {
        expandedGridWarmupTask?.cancel()
      }
      .onChange(of: activeRecordIDs) { _ in
        syncSelectionIfNeeded()
      }
      .onChange(of: expandedRecordIDs) { _ in
        pruneExpandedSelection()
        prefetchExpandedThumbnailsIfNeeded()
      }
      .onReceive(NotificationCenter.default.publisher(for: .historyCopySelection)) { notification in
        guard notification.object is HistoryFloatingPanel else { return }
        copySelectedRecord()
      }
      .onReceive(NotificationCenter.default.publisher(for: .historyActivateSelection)) { notification in
        guard notification.object is HistoryFloatingPanel else { return }
        openSelectedRecord()
      }
      .onReceive(NotificationCenter.default.publisher(for: .historyDeleteSelection)) { notification in
        guard notification.object is HistoryFloatingPanel else { return }
        deleteSelectedRecords()
      }
      .onReceive(NotificationCenter.default.publisher(for: .historySelectAll)) { notification in
        guard notification.object is HistoryFloatingPanel else { return }
        selectAllExpandedRecords()
      }
      .onReceive(NotificationCenter.default.publisher(for: .historyMoveSelection)) { notification in
        guard notification.object is HistoryFloatingPanel,
              let move = notification.userInfo?["move"] as? HistorySelectionMove else { return }
        moveSelection(move)
      }
  }

  private var panelShape: RoundedRectangle {
    RoundedRectangle(
      cornerRadius: HistoryFloatingLayout.baseCornerRadius,
      style: .continuous
    )
  }

  private var panelBorder: some View {
    ZStack {
      panelShape
        .strokeBorder(
          colorSchemeContrast == .increased
            ? ShotPastePalette.secondaryText
            : ShotPastePalette.border,
          lineWidth: colorSchemeContrast == .increased ? 1.5 : 1
        )
      panelShape
        .inset(by: 0.75)
        .strokeBorder(ShotPastePalette.innerHighlight, lineWidth: 0.75)
    }
  }

  // MARK: - History Grid

  private var expandedContent: some View {
    ZStack(alignment: .bottom) {
      VStack(spacing: 16) {
        expandedHeader

        if expandedRecords.isEmpty {
          expandedEmptyState
        } else if isExpandedGridReady {
          expandedGrid
        } else {
          expandedGridPlaceholder
        }
      }

      if !expandedSelectedRecords.isEmpty {
        expandedSelectionBar
      }
    }
    .animation(
      ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion),
      value: expandedSelectedRecords.isEmpty
    )
    .padding(.horizontal, 20)
    .padding(.top, 18)
    .padding(.bottom, 20)
  }

  private var expandedHeader: some View {
    HStack(alignment: .center, spacing: 10) {
      expandedTypeFilters
        .frame(maxWidth: .infinity, alignment: .leading)
        .layoutPriority(1)

      expandedSearchBar

      expandedTrailingControls
        .fixedSize(horizontal: true, vertical: false)
    }
  }

  private var expandedTypeFilters: some View {
    HStack(spacing: 6) {
      ForEach(Array(captureTypeFilters.enumerated()), id: \.offset) { _, filter in
        selectionPill(
          title: filter.title,
          isSelected: manager.expandedFilter == filter.type,
          count: nil,
          action: {
            withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
              manager.expandedFilter = filter.type
            }
          }
        )
      }
    }
  }

  private var expandedSearchBar: some View {
    HStack(spacing: 7) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(isSearchFocused ? ShotPastePalette.accent : ShotPastePalette.secondaryText)

      TextField(L10n.PreferencesHistory.searchCaptures, text: $manager.searchText)
        .textFieldStyle(.plain)
        .font(ShotPasteTypography.subheadline)
        .focused($isSearchFocused)

      if !manager.searchText.isEmpty {
        Button(action: { manager.searchText = "" }) {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isClearSearchHovering ? ShotPastePalette.text : ShotPastePalette.secondaryText)
        }
        .buttonStyle(.plain)
        .onHover { isClearSearchHovering = $0 }
        .help(L10n.PreferencesHistory.clearSelection)
        .accessibilityLabel(L10n.PreferencesHistory.clearSelection)
      }
    }
    .padding(.horizontal, 12)
    .frame(width: 232, height: 32)
    .background(chromeSurfaceFill, in: Capsule())
    .overlay(
      Capsule()
        .strokeBorder(
          isSearchFocused ? ShotPastePalette.accent : chromeSurfaceBorder,
          lineWidth: isSearchFocused ? 1.5 : 1
        )
    )
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isSearchFocused)
  }

  private var expandedTimeFilterMenu: some View {
    Menu {
      ForEach(HistoryFloatingTimeFilter.allCases) { filter in
        Button {
          manager.expandedTimeFilter = filter
        } label: {
          if manager.expandedTimeFilter == filter {
            Label(filter.title, systemImage: "checkmark")
          } else {
            Text(filter.title)
          }
        }
      }
    } label: {
      HStack(spacing: 5) {
        Image(systemName: "calendar")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(ShotPastePalette.secondaryText)
        Text(manager.expandedTimeFilter.title)
          .font(ShotPasteTypography.caption)
          .fontWeight(.semibold)
          .foregroundStyle(ShotPastePalette.text)
          .lineLimit(1)
        Image(systemName: "chevron.down")
          .font(.system(size: 9, weight: .bold))
          .foregroundStyle(ShotPastePalette.secondaryText)
      }
      .padding(.horizontal, 11)
      .frame(height: 32)
      .background(
        isTimeFilterHovering ? AnyShapeStyle(ShotPastePalette.hover) : chromeSurfaceFill,
        in: Capsule()
      )
      .overlay(
        Capsule()
          .strokeBorder(chromeSurfaceBorder, lineWidth: 1)
      )
    }
    .menuStyle(.borderlessButton)
    .menuIndicator(.hidden)
    .fixedSize()
    .onHover { isTimeFilterHovering = $0 }
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isTimeFilterHovering)
    .help(manager.expandedTimeFilter.title)
    .accessibilityLabel(manager.expandedTimeFilter.title)
  }

  private var expandedTrailingControls: some View {
    HStack(spacing: 8) {
      expandedTimeFilterMenu
      expandedControls
    }
  }

  private var expandedControls: some View {
    HStack(spacing: 6) {
      controlButton(
        systemName: "text.bubble",
        help: L10n.TranscriptionResults.title,
        size: 32,
        action: { TranscriptionResultsWindowController.shared.show() }
      )
      controlButton(
        systemName: manager.keepsOpen ? "pin.fill" : "pin",
        help: manager.keepsOpen
          ? L10n.PreferencesHistory.stopKeepingOpen
          : L10n.PreferencesHistory.keepOpen,
        size: 32,
        isSelected: manager.keepsOpen,
        action: { manager.keepsOpen.toggle() }
      )

      controlButton(
        systemName: "trash",
        help: L10n.PreferencesHistory.clearHistoryButton,
        size: 32,
        isDestructive: true,
        action: clearAllHistory
      )
      .disabled(store.records.isEmpty)

      controlButton(
        systemName: "xmark",
        help: L10n.Common.close,
        size: 32,
        action: manager.hide
      )
    }
  }

  private var expandedSelectionBar: some View {
    HStack(spacing: 10) {
      Label(
        L10n.PreferencesHistory.selectedCaptures(expandedSelectedRecords.count),
        systemImage: "checkmark.circle.fill"
      )
      .font(ShotPasteTypography.subheadline)
      .foregroundStyle(ShotPastePalette.accent)

      Divider()
        .frame(height: 14)

      if expandedSelectedRecords.count < expandedRecords.count {
        selectionControlButton(
          title: L10n.PreferencesHistory.selectAll,
          systemName: "checkmark.circle",
          action: selectAllExpandedRecords
        )
      }

      selectionControlButton(
        title: L10n.PreferencesHistory.clearSelection,
        systemName: "xmark.circle",
        action: clearExpandedSelection
      )

      selectionControlButton(
        title: L10n.Common.deleteAction,
        systemName: "trash",
        isDestructive: true,
        action: deleteSelectedRecords
      )
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 8)
    .background(ShotPastePanelBackground(cornerRadius: 999))
    .shotPasteFloatingShadow(radius: 16, y: 6)
    .fixedSize(horizontal: true, vertical: false)
    .frame(maxWidth: .infinity, alignment: .center)
    .padding(.bottom, 4)
    .transition(
      reduceMotion
        ? .opacity
        : .opacity.combined(with: .move(edge: .bottom))
    )
  }

  private var expandedGrid: some View {
    ScrollViewReader { proxy in
      ScrollView(.vertical, showsIndicators: false) {
        LazyVGrid(columns: expandedColumns, spacing: 12) {
          ForEach(expandedRecords) { record in
            HistoryExpandedCaptureCardView(
              record: record,
              isSelected: expandedSelectedIds.contains(record.id),
              backgroundStyle: backgroundStyle,
              onTap: {
                selectExpandedRecord(record)
              }
            )
            .equatable()
            .id(record.id)
            .contextMenu {
              HistoryContextMenu(record: record)
            }
          }
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, 88)

        HistoryScrollViewReader(controller: scrollController)
          .frame(height: 0)
      }
      .onChange(of: selectedId) { selectedId in
        guard let selectedId else { return }
        withAnimation(ShotPasteMotion.resolve(.easeOut(duration: 0.16), reduceMotion: reduceMotion)) {
          proxy.scrollTo(selectedId, anchor: .center)
        }
      }
      .overlay(
        HistoryFloatingScrollbar(controller: scrollController, scale: resolvedPanelScale)
          .padding(.trailing, 2),
        alignment: .trailing
      )
    }
  }

  private var expandedGridPlaceholder: some View {
    ScrollView(.vertical, showsIndicators: false) {
      LazyVGrid(columns: expandedColumns, spacing: 12) {
        ForEach(0 ..< 8, id: \.self) { _ in
          VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
              .fill(placeholderFill)
              .aspectRatio(16 / 10, contentMode: .fit)

            VStack(alignment: .leading, spacing: 6) {
              RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(placeholderFill)
                .frame(height: 12)

              RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(placeholderFill)
                .frame(width: 92, height: 10)
            }
          }
          .padding(10)
          .background(placeholderCardFill, in: RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: Size.radiusLg, style: .continuous)
              .strokeBorder(placeholderStroke, lineWidth: 1)
          )
        }
      }
      .padding(.horizontal, 6)
      .padding(.top, 4)
      .padding(.bottom, 14)
    }
  }

  private var expandedColumns: [GridItem] {
    Array(
      repeating: GridItem(.flexible(minimum: 0, maximum: .infinity), spacing: 12, alignment: .top),
      count: 4
    )
  }

  private var expandedEmptyState: some View {
    HistoryEmptyStateView(
      filter: manager.expandedFilter,
      hasSearch: !manager.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      onClearSearch: {
        manager.searchText = ""
      }
    )
    .padding(.horizontal, 160)
    .padding(.bottom, 6)
  }

  // MARK: - Styling

  private var captureTypeFilters: [(title: String, type: CaptureHistoryCategory?)] {
    [
      (L10n.PreferencesHistory.defaultFilterScreenshots, .screenshot),
      (L10n.Actions.scrollingCapture, .scrollingScreenshot),
      (L10n.AudioRecording.historyCategory, .recording),
      (L10n.OneShot.clipboard, .clipboard),
    ]
  }

  private var chromeSurfaceFill: AnyShapeStyle {
    AnyShapeStyle(ShotPastePalette.chrome.opacity(backgroundStyle == .solid ? 1 : 0.92))
  }

  private var chromeSurfaceBorder: Color { ShotPastePalette.border }
  private var pillCountBackground: Color { ShotPastePalette.card }
  private var placeholderFill: Color { ShotPastePalette.hover }
  private var placeholderCardFill: Color { ShotPastePalette.card }
  private var placeholderStroke: Color { ShotPastePalette.border }

  // MARK: - Helpers

  private func selectionPill(
    title: String,
    isSelected: Bool,
    count: Int?,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Text(title)
          .font(ShotPasteTypography.subheadline)
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)

        if let count {
          Text("\(count)")
            .font(ShotPasteTypography.badge)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(pillCountBackground.opacity(isSelected ? 0.18 : 1), in: Capsule())
        }
      }
    }
    .buttonStyle(
      ShotPastePillButtonStyle(
        isSelected: isSelected,
        cornerRadius: 999,
        horizontalPadding: 13,
        minHeight: 32
      )
    )
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func controlButton(
    systemName: String,
    help: String,
    size: CGFloat = 32,
    isSelected: Bool = false,
    isDestructive: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 12, weight: .semibold))
    }
    .buttonStyle(
      ShotPasteIconButtonStyle(
        size: size,
        cornerRadius: size / 2,
        isSelected: isSelected,
        isDestructive: isDestructive,
        isActiveTint: isSelected ? ShotPastePalette.accent : nil
      )
    )
    .background(
      Circle()
        .fill(isSelected ? Color.clear : ShotPastePalette.card.opacity(backgroundStyle == .solid ? 1 : 0.85))
    )
    .overlay(
      Circle()
        .strokeBorder(isSelected ? Color.clear : chromeSurfaceBorder, lineWidth: 1)
    )
    .help(help)
    .accessibilityLabel(help)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func selectionControlButton(
    title: String,
    systemName: String,
    isDestructive: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(role: isDestructive ? .destructive : nil, action: action) {
      Label(title, systemImage: systemName)
        .font(ShotPasteTypography.caption)
        .fontWeight(.semibold)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }
    .buttonStyle(
      ShotPastePillButtonStyle(
        isDestructive: isDestructive,
        cornerRadius: 999,
        horizontalPadding: 10,
        minHeight: 26
      )
    )
  }

  private func syncSelectionIfNeeded() {
    guard !activeRecords.isEmpty else {
      selectedId = nil
      return
    }

    guard let selectedId, activeRecords.contains(where: { $0.id == selectedId }) else {
      selectedId = activeRecords.first?.id
      return
    }
  }

  private func selectExpandedRecord(_ record: CaptureHistoryRecord) {
    let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)

    if flags.contains(.shift), let expandedLastSelectedId,
       let startIndex = expandedRecords.firstIndex(where: { $0.id == expandedLastSelectedId }),
       let endIndex = expandedRecords.firstIndex(where: { $0.id == record.id }) {
      let range = min(startIndex, endIndex) ... max(startIndex, endIndex)
      expandedSelectedIds.formUnion(expandedRecords[range].map(\.id))
    } else if flags.contains(.command) {
      if expandedSelectedIds.contains(record.id) {
        expandedSelectedIds.remove(record.id)
      } else {
        expandedSelectedIds.insert(record.id)
      }
      expandedLastSelectedId = record.id
    } else if flags.contains(.shift) {
      expandedSelectedIds.insert(record.id)
      expandedLastSelectedId = record.id
    } else {
      expandedSelectedIds = [record.id]
      expandedLastSelectedId = record.id
    }

    selectedId = record.id
    manager.focusPanel()
  }

  private func selectAllExpandedRecords() {
    expandedSelectedIds = Set(expandedRecords.map(\.id))
    expandedLastSelectedId = expandedRecords.last?.id
  }

  private func moveSelection(_ move: HistorySelectionMove) {
    guard !activeRecords.isEmpty else { return }
    let currentIndex = selectedId.flatMap { id in
      activeRecords.firstIndex(where: { $0.id == id })
    } ?? 0

    guard let newIndex = HistorySelectionNavigation.destinationIndex(
      from: currentIndex,
      move: move,
      itemCount: activeRecords.count,
      columnCount: 4
    ) else { return }
    let record = activeRecords[newIndex]
    selectedId = record.id
    expandedSelectedIds = [record.id]
    expandedLastSelectedId = record.id
  }

  private func clearExpandedSelection() {
    expandedSelectedIds.removeAll()
    expandedLastSelectedId = nil
  }

  private func pruneExpandedSelection() {
    let visibleIds = Set(expandedRecordIDs)
    expandedSelectedIds.formIntersection(visibleIds)

    if let expandedLastSelectedId, !visibleIds.contains(expandedLastSelectedId) {
      self.expandedLastSelectedId = expandedSelectedIds.first
    }
  }

  private func copySelectedRecord() {
    if !expandedSelectedRecords.isEmpty {
      HistoryWindowController.shared.copyToClipboard(expandedSelectedRecords)
      return
    }

    guard let selectedId,
          let record = activeRecords.first(where: { $0.id == selectedId })
    else { return }

    HistoryWindowController.shared.copyToClipboard([record])
  }

  private func openSelectedRecord() {
    if expandedSelectedRecords.count == 1, let record = expandedSelectedRecords.first {
      HistoryWindowController.shared.openItem(record)
      return
    }

    if expandedSelectedRecords.count > 1 {
      return
    }

    guard let selectedId,
          let record = activeRecords.first(where: { $0.id == selectedId })
    else { return }

    HistoryWindowController.shared.openItem(record)
  }

  private func deleteSelectedRecords() {
    let records = expandedSelectedRecords.isEmpty
      ? activeRecords.filter { $0.id == selectedId }
      : expandedSelectedRecords

    HistoryWindowController.shared.deleteRecords(
      records,
      asksConfirmation: true
    ) { result in
      guard result.deletedCount > 0 else { return }
      clearExpandedSelection()
      syncSelectionIfNeeded()
    }
  }

  private func clearAllHistory() {
    HistoryWindowController.shared.clearAllRecords { result in
      guard result.deletedCount > 0 else { return }
      clearExpandedSelection()
      syncSelectionIfNeeded()
    }
  }

  private func prefetchExpandedThumbnailsIfNeeded() {
    guard !expandedRecords.isEmpty else { return }
    HistoryThumbnailGenerator.shared.preloadThumbnails(for: Array(expandedRecords.prefix(10)))
  }

  private func syncExpandedGridPresentation() {
    expandedGridWarmupTask?.cancel()

    prefetchExpandedThumbnailsIfNeeded()

    guard expandedRecords.count > 12, !reduceMotion else {
      isExpandedGridReady = true
      return
    }

    isExpandedGridReady = false
    expandedGridWarmupTask = Task {
      try? await Task.sleep(nanoseconds: 90_000_000)
      guard !Task.isCancelled else { return }
      await MainActor.run {
        isExpandedGridReady = true
      }
    }
  }
}
