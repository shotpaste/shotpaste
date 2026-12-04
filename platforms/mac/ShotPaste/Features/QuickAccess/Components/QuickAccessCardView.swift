//
//  QuickAccessCardView.swift
//  ShotPaste
//
//  Single quick access card with swipe-to-dismiss and drag-to-external-app
//  Direction-based gesture handling: swipe toward edge = dismiss, drag away = external app
//

import AppKit
import SwiftUI

/// Displays a single item preview with hover-activated actions and swipe gestures
struct QuickAccessCardView: View {
  let item: QuickAccessItem
  let manager: QuickAccessManager
  var onHover: ((Bool) -> Void)?

  @ObservedObject private var themeManager = ThemeManager.shared
  @ObservedObject private var preferencesManager = PreferencesManager.shared
  @ObservedObject private var actionConfiguration = QuickAccessActionConfigurationStore.shared
  @ObservedObject private var trackpadSwipeModeStore = QuickAccessTrackpadSwipeModeStore.shared
  @ObservedObject private var swipeActionStore = QuickAccessSwipeActionStore.shared
  @State private var isHovering = false
  @State private var isDragging = false
  @State private var isSwiping = false
  @State private var isDismissing = false
  @State private var swipeOffset: CGFloat = 0
  @Environment(\.accessibilityReduceMotion) var reduceMotion

  private let cornerRadius: CGFloat = Size.radiusLg

  /// Scaled card dimensions based on overlay scale setting
  private var scaledWidth: CGFloat {
    QuickAccessLayout.scaledCardWidth(CGFloat(manager.overlayScale))
  }

  private var scaledHeight: CGFloat {
    QuickAccessLayout.scaledCardHeight(CGFloat(manager.overlayScale))
  }

  /// Dismiss direction based on panel position
  /// Right side panel: swipe right to dismiss (+1)
  /// Left side panel: swipe left to dismiss (-1)
  private var dismissDirection: CGFloat {
    manager.position.isLeftSide ? -1 : 1
  }

  var body: some View {
    accessibleCard
      .preferredColorScheme(themeManager.systemAppearance)
  }

  private var cardContent: some View {
    ZStack(alignment: .center) {
      thumbnailLayer

      // Pin indicator (pinned items when pin action is NOT assigned to a slot)
      if item.isPinned, !isPinActionOnCard {
        pinIndicator
      }

      // Duration badge (videos/audio only, hidden while hovered so it never collides with corner actions)
      if let duration = item.formattedDuration, !isHovering {
        durationBadge(duration)
          .transition(.opacity)
      }

      // Processing progress overlay
      if item.processingState != .idle {
        QuickAccessProgressView(state: item.processingState)
          .transition(.opacity)
      }

      if let countdownProgress = manager.countdownProgress(for: item.id),
         manager.autoDismissEnabled,
         item.processingState == .idle,
         !item.isPinned {
        countdownIndicator(progress: countdownProgress)
      }

      // Subtle swipe direction hint pill when actively swiping past initial deadzone
      if isSwiping, abs(swipeOffset) > 18, let swipeAction = activeSwipeAction {
        swipeActionHint(for: swipeAction)
          .transition(.opacity)
      }

      // Hover overlay with staggered buttons (hidden while swiping so it does not
      // visually fight the swipe gesture).
      if isHovering, !isSwiping, canPerformCardActions, hasVisibleOverlayActions {
        hoverOverlay
          .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
      }

      // Corner buttons (only visible on hover and hidden during swipe).
      if isHovering, !isSwiping, canPerformCardActions, !cornerOverlayActions.isEmpty {
        cornerButtons
      }
    }
  }

  private var styledCard: some View {
    cardContent
      .frame(width: scaledWidth, height: scaledHeight)
      .clipShape(cardShape)
      .contentShape(cardShape)
      .background(
        cardShape
          .fill(ShotPastePalette.card)
      )
      // GPU-cached drop shadow (furthest back). Replaces per-frame SwiftUI `.shadow()`
      // blur that lagged when many stacked cards recomposited during capture-area mode.
      .background(QuickAccessCardShadowView(cornerRadius: cornerRadius))
      .overlay(
        cardShape
          .stroke(ShotPastePalette.border, lineWidth: 1)
      )
      .overlay(
        cardShape
          .stroke(
            manager.isKeyboardFocusActive && manager.keyboardFocusedItemID == item.id
              ? ShotPastePalette.accent : Color.clear,
            lineWidth: 3
          )
          .padding(2)
      )
      .opacity(cardOpacity)
      .offset(x: reduceMotion ? 0 : swipeOffset)
      .rotationEffect(.degrees(reduceMotion ? 0 : Double(swipeOffset) * 0.03))
  }

  private var interactiveCard: some View {
    styledCard
      .onHover { hovering in
        withAnimation(ShotPasteMotion.resolve(QuickAccessAnimations.hoverOverlay, reduceMotion: reduceMotion)) {
          isHovering = hovering
        }
        onHover?(hovering)

        // Pause/resume countdown on hover if enabled
        if manager.pauseCountdownOnHover {
          if hovering {
            manager.pauseCountdown(for: item.id)
          } else {
            manager.resumeCountdown(for: item.id)
          }
        }
      }
      .onTapGesture(count: 2) {
        handleDoubleClick()
      }
      .background(
        QuickAccessContextMenuPresenter(entries: quickAccessContextMenuEntries)
          .frame(width: scaledWidth, height: scaledHeight)
      )
      .overlay(dragInteractionBridge.frame(width: scaledWidth, height: scaledHeight))
      .onDisappear {
        isDragging = false
        isHovering = false
      }
      .onAppear {
        isDismissing = false
        swipeOffset = 0
        isSwiping = false
        isDragging = false
        isHovering = false
      }
      .onReceive(manager.$items) { updatedItems in
        guard let currentItem = updatedItems.first(where: { $0.id == item.id }) else { return }
        if !currentItem.isWindowOpen, swipeOffset != 0, !isSwiping, !isDismissing {
          withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
            swipeOffset = 0
          }
        }
      }
  }

  private var accessibleCard: some View {
    interactiveCard
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(item.url.lastPathComponent)
      .accessibilityValue(accessibilityValue)
      .accessibilityHint(saveOrOpenActionTitle)
      .accessibilityAddTraits(
        manager.isKeyboardFocusActive && manager.keyboardFocusedItemID == item.id
          ? .isSelected : []
      )
      .accessibilityAction(.default) {
        handleDoubleClick()
      }
      .accessibilityAction(named: Text(L10n.Common.copy)) {
        performAction(.copy)
      }
      .accessibilityAction(named: Text(saveOrOpenActionTitle)) {
        performAction(.saveOrOpen)
      }
      .accessibilityAction(named: Text(L10n.Common.close)) {
        performAction(.dismiss)
      }
      .accessibilityAction(named: Text(deleteActionTitle)) {
        performAction(.delete)
      }
      .accessibilityAction(named: Text(
        item.isPinned ? L10n.PreferencesQuickAccess.unpinAction : L10n.PreferencesQuickAccess.pinToScreenAction
      )) {
        performAction(.pinToScreen)
      }
  }

  // MARK: - Computed Properties

  private func countdownIndicator(progress: Double) -> some View {
    let delay = Int(manager.autoDismissDelay.rounded())
    let clamped = min(max(progress, 0), 1)
    let progressPercentage = Int(clamped * 100)

    return VStack(spacing: 0) {
      Spacer()
      GeometryReader { proxy in
        ZStack(alignment: .leading) {
          Rectangle()
            .fill(Color.black.opacity(0.35))
          Capsule()
            .fill(Color.white.opacity(0.92))
            .frame(width: max(0, proxy.size.width * clamped))
        }
      }
      .frame(height: 3)
      .accessibilityLabel(L10n.PreferencesQuickAccess.closesAfter(delay))
      .accessibilityValue("\(progressPercentage)%")
    }
    .allowsHitTesting(false)
  }

  private var activeSwipeAction: QuickAccessActionKind? {
    let direction: QuickAccessSwipeDirection = swipeOffset > 0 ? .right : .left
    guard let configured = swipeActionStore.action(for: direction),
          isActionEnabled(configured) else {
      return nil
    }
    return configured
  }

  private func swipeActionHint(for action: QuickAccessActionKind) -> some View {
    let alignment: Alignment = swipeOffset > 0 ? .leading : .trailing
    let pastThreshold = abs(swipeOffset) >= QuickAccessCardDragPolicy.dismissDistanceThreshold
    return HStack(spacing: 5) {
      Image(systemName: actionIcon(for: action))
        .font(.system(size: 11, weight: .semibold))
      Text(actionTitle(for: action))
        .font(ShotPasteTypography.badge)
        .lineLimit(1)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 9)
    .padding(.vertical, 5)
    .background(
      Capsule()
        .fill(
          action == .delete
            ? ShotPastePalette.danger.opacity(pastThreshold ? 0.94 : 0.72)
            : (pastThreshold ? ShotPastePalette.action.opacity(0.94) : Color.black.opacity(0.72))
        )
    )
    .padding(.horizontal, 10)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    .allowsHitTesting(false)
  }

  private var cardOpacity: Double {
    if isDragging {
      return 0.6
    }
    if isDismissing {
      return 0
    }

    if reduceMotion {
      return 1.0
    }
    return 1.0 - Double(abs(swipeOffset)) / 200.0
  }

  private var captureType: CaptureType {
    Self.captureType(for: item.itemType)
  }

  /// Audio cards use the recording/media semantics shared by video cards for
  /// actions and accessibility; they must never be announced as screenshots.
  static func captureType(for itemType: QuickAccessItemType) -> CaptureType {
    switch itemType {
    case .screenshot:
      .screenshot
    case .video, .audio:
      .recording
    }
  }

  private var isTempFile: Bool {
    TempCaptureManager.shared.isTempFile(item.url)
  }

  private var saveOrOpenActionTitle: String {
    isTempFile ? L10n.Common.save : L10n.Common.open
  }

  private var deleteActionTitle: String {
    isTempFile ? L10n.Common.deleteAction : L10n.Common.moveToTrash
  }

  private var canPerformCardActions: Bool {
    item.processingState == .idle
  }

  private var cardShape: RoundedRectangle {
    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
  }

  private var accessibilityValue: String {
    [item.itemType == .audio ? L10n.AudioRecording.recording : captureType.displayName, item.formattedDuration]
      .compactMap { $0 }
      .joined(separator: ", ")
  }

  private var orderedEnabledActions: [QuickAccessActionKind] {
    actionConfiguration.orderedActions(includeDisabled: false)
  }

  private var primaryOverlayActions: [QuickAccessActionKind] {
    QuickAccessActionSlot.centerSlots.compactMap(overlayAction)
  }

  private var cornerOverlayActions: [QuickAccessActionKind] {
    QuickAccessActionSlot.cornerSlots.compactMap(overlayAction)
  }

  private var hasVisibleOverlayActions: Bool {
    !primaryOverlayActions.isEmpty || !cornerOverlayActions.isEmpty
  }

  private func overlayAction(in slot: QuickAccessActionSlot) -> QuickAccessActionKind? {
    guard let action = actionConfiguration.action(in: slot),
          actionConfiguration.isEnabled(action),
          isActionAvailable(action, on: .overlay) else {
      return nil
    }
    return action
  }

  // MARK: - Gestures

  private var dragInteractionBridge: some View {
    QuickAccessDraggableView(
      fileURL: item.url,
      thumbnail: item.thumbnail,
      dismissDirection: dismissDirection,
      dragDropEnabled: manager.dragDropEnabled,
      twoFingerSwipeToDismissEnabled: manager.twoFingerSwipeToDismissEnabled,
      swipeMode: trackpadSwipeModeStore.mode,
      onDragStarted: {
        isDragging = true
      },
      onDragEnded: { success in
        isDragging = false
        if success {
          // Only remove card from UI — don't delete the file.
          // Temp files stay available for the receiving app.
          manager.dismissCard(id: item.id)
        }
      },
      onSwipeChanged: { translation in
        guard !reduceMotion else { return }
        var finalTranslation = translation
        if finalTranslation > 0, swipeActionStore.action(for: .right) == nil {
          finalTranslation = 0
        } else if finalTranslation < 0, swipeActionStore.action(for: .left) == nil {
          finalTranslation = 0
        }

        guard finalTranslation != 0 else {
          swipeOffset = 0
          isSwiping = false
          return
        }

        swipeOffset = finalTranslation
        isSwiping = true
      },
      onSwipeEnded: { translation, velocity in
        isSwiping = false
        var finalTranslation = translation
        var finalVelocity = velocity
        if finalTranslation > 0, swipeActionStore.action(for: .right) == nil {
          finalTranslation = 0
          finalVelocity = 0
        } else if finalTranslation < 0, swipeActionStore.action(for: .left) == nil {
          finalTranslation = 0
          finalVelocity = 0
        }

        handleSwipeEnded(translation: finalTranslation, velocity: finalVelocity)
      },
      swipeSensitivity: CGFloat(manager.swipeSensitivity)
    )
  }

  private func handleSwipeEnded(translation: CGFloat, velocity: CGFloat) {
    let distanceThreshold = QuickAccessCardDragPolicy.dismissDistanceThreshold
    let velocityThreshold = QuickAccessCardDragPolicy.dismissVelocityThreshold

    guard abs(translation) > distanceThreshold || abs(velocity) > velocityThreshold else {
      withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
        swipeOffset = 0
      }
      return
    }

    let direction: QuickAccessSwipeDirection = translation > 0 ? .right : .left
    guard let configuredAction = swipeActionStore.action(for: direction),
          isActionEnabled(configuredAction) else {
      withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
        swipeOffset = 0
      }
      return
    }

    let willHideCard = configuredAction == .dismiss ||
      (manager.hideCardWhenWindowOpen && configuredAction == .pinToScreen)

    if willHideCard {
      let offScreenOffset: CGFloat = translation > 0 ? scaledWidth + 200 : -(scaledWidth + 200)
      withAnimation(ShotPasteMotion.resolve(.easeOut(duration: 0.18), reduceMotion: reduceMotion)) {
        swipeOffset = offScreenOffset
        if configuredAction == .dismiss {
          isDismissing = true
        }
      }

      performAction(configuredAction)
    } else {
      withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.snappySpring, reduceMotion: reduceMotion)) {
        swipeOffset = 0
      }
      performAction(configuredAction)
    }
  }

  // MARK: - Actions

  private func actionTitle(for action: QuickAccessActionKind) -> String {
    switch action {
    case .copy:
      L10n.Common.copy
    case .saveOrOpen:
      saveOrOpenActionTitle
    case .dismiss:
      L10n.Common.close
    case .delete:
      deleteActionTitle
    case .pinToScreen:
      item.isPinned ? L10n.PreferencesQuickAccess.unpinAction : L10n.PreferencesQuickAccess.pinToScreenAction
    }
  }

  private func actionIcon(for action: QuickAccessActionKind) -> String {
    switch action {
    case .saveOrOpen:
      isTempFile ? "square.and.arrow.down" : "folder"
    case .pinToScreen:
      item.isPinned ? "pin.fill" : "pin"
    default:
      action.systemImage
    }
  }

  private func isActionAvailable(
    _ action: QuickAccessActionKind,
    on _: QuickAccessActionSurface
  ) -> Bool {
    switch action {
    case .copy, .dismiss:
      true
    case .pinToScreen:
      true
    case .saveOrOpen:
      true
    case .delete:
      true
    }
  }

  private func isActionEnabled(_ action: QuickAccessActionKind) -> Bool {
    switch action {
    case .pinToScreen:
      item.supportsPinning
    case .copy, .saveOrOpen, .dismiss, .delete:
      true
    }
  }

  private func performAction(_ action: QuickAccessActionKind) {
    guard canPerformCardActions, isActionEnabled(action) else { return }

    switch action {
    case .copy:
      copyItem()
    case .saveOrOpen:
      saveOrOpenItem()
    case .dismiss:
      dismissItem()
    case .delete:
      deleteItem()
    case .pinToScreen:
      guard item.supportsPinning else { return }
      manager.togglePin(id: item.id)
    }
  }

  private func handleDoubleClick() {
    guard canPerformCardActions else { return }
    NSWorkspace.shared.open(item.url)
  }

  private func copyItem() {
    QuickAccessSound.copy.play(reduceMotion: reduceMotion)
    manager.copyToClipboard(id: item.id)
  }

  private func saveOrOpenItem() {
    QuickAccessSound.save.play(reduceMotion: reduceMotion)
    if isTempFile {
      manager.saveItem(id: item.id)
    } else {
      manager.openInFinder(id: item.id)
    }
  }

  private func dismissItem() {
    isDismissing = true
    QuickAccessSound.dismiss.play(reduceMotion: reduceMotion)
    manager.removeItem(id: item.id)
  }

  private func deleteItem() {
    manager.deleteItem(id: item.id)
  }

  // MARK: - Subviews

  private var thumbnailLayer: some View {
    // Clipped scaled-to-fill images can still expose their hidden area to hit
    // testing, so the thumbnail stays decorative and the card owns interaction.
    Image(nsImage: item.thumbnail)
      .resizable()
      .aspectRatio(contentMode: .fill)
      .frame(width: scaledWidth, height: scaledHeight)
      .clipped()
      .blur(radius: isHovering ? 2 : 0)
      .contentShape(Rectangle())
      .allowsHitTesting(false)
  }

  private func durationBadge(_ duration: String) -> some View {
    Text(duration)
      .font(ShotPasteTypography.badge)
      .monospacedDigit()
      .foregroundStyle(.white)
      .padding(.horizontal, 7)
      .padding(.vertical, 3)
      .background(Color.black.opacity(0.72), in: Capsule())
      .padding(7)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
      .allowsHitTesting(false)
  }

  private var isPinActionOnCard: Bool {
    actionConfiguration.assignedSlot(for: .pinToScreen) != nil
      && actionConfiguration.isEnabled(.pinToScreen)
  }

  private var pinIndicator: some View {
    Button {
      manager.togglePin(id: item.id)
    } label: {
      Image(systemName: "pin.fill")
        .font(.system(size: 10, weight: .bold))
        .foregroundColor(.white)
        .frame(width: 22, height: 22)
        .background(Circle().fill(ShotPastePalette.action))
        .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.75))
        .shadow(color: ShotPastePalette.contactShadow, radius: 2, x: 0, y: 1)
    }
    .buttonStyle(.plain)
    .contentShape(Circle())
    .help(item.isPinned ? L10n.PreferencesQuickAccess.unpinAction : L10n.PreferencesQuickAccess.pinToScreenAction)
    .accessibilityLabel(item.isPinned ? L10n.PreferencesQuickAccess.unpinAction : L10n.PreferencesQuickAccess.pinToScreenAction)
    .padding(6)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var hoverOverlay: some View {
    ZStack {
      // Dimming overlay
      RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        .fill(Color.black.opacity(0.42))

      // Action buttons with stagger effect
      VStack(spacing: 8) {
        ForEach(Array(QuickAccessActionSlot.centerSlots.enumerated()), id: \.element) { index, slot in
          if let action = overlayAction(in: slot) {
            staggeredButton(action: action, delay: index)
          } else {
            Color.clear.frame(height: 28)
          }
        }
      }
    }
  }

  private func staggeredButton(action: QuickAccessActionKind, delay: Int) -> some View {
    QuickAccessTextButton(label: actionTitle(for: action), isDestructive: action == .delete) {
      performAction(action)
    }
    .disabled(!isActionEnabled(action))
    .opacity(isActionEnabled(action) ? 1 : 0.6)
    .transition(buttonTransition(delay: delay))
  }

  private func buttonTransition(delay: Int) -> AnyTransition {
    if reduceMotion {
      return .opacity
    }
    let stagger = Double(delay) * QuickAccessAnimations.buttonStaggerDelay
    return .asymmetric(
      insertion: .scale(scale: 0.85)
        .combined(with: .opacity)
        .animation(QuickAccessAnimations.buttonReveal.delay(stagger)),
      removal: .opacity
    )
  }

  private var cornerButtons: some View {
    ZStack {
      if let action = overlayAction(in: .topTrailing) {
        cornerButton(action, delay: 2)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
      }
      if let action = overlayAction(in: .topLeading) {
        cornerButton(action, delay: 3)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      if let action = overlayAction(in: .bottomLeading) {
        cornerButton(action, delay: 4)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      }
      if let action = overlayAction(in: .bottomTrailing) {
        cornerButton(action, delay: 5)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
      }
    }
  }

  private func cornerButton(_ action: QuickAccessActionKind, delay: Int) -> some View {
    QuickAccessIconButton(
      icon: actionIcon(for: action),
      action: { performAction(action) },
      helpText: actionTitle(for: action),
      isDestructive: action == .delete
    )
    .transition(cornerButtonTransition(delay: delay))
    .padding(6)
    .disabled(!isActionEnabled(action))
    .opacity(isActionEnabled(action) ? 1 : 0.6)
  }

  private func cornerButtonTransition(delay: Int) -> AnyTransition {
    if reduceMotion {
      return .opacity
    }
    let stagger = Double(delay) * QuickAccessAnimations.buttonStaggerDelay
    return .asymmetric(
      insertion: .scale(scale: 0.78)
        .combined(with: .opacity)
        .animation(QuickAccessAnimations.buttonReveal.delay(stagger)),
      removal: .opacity
    )
  }

  private var quickAccessContextMenuEntries: [QuickAccessContextMenuEntry] {
    guard canPerformCardActions else { return [] }

    let contextActions = orderedEnabledActions.filter {
      isActionAvailable($0, on: .contextMenu)
    }
    let orderedContextActions = contextActions
    var entries: [QuickAccessContextMenuEntry] = []
    var insertedDestructiveSeparator = false

    for action in orderedContextActions {
      if action.isContextMenuDestructiveGroup, !insertedDestructiveSeparator {
        if !entries.isEmpty {
          entries.append(.separator)
        }
        insertedDestructiveSeparator = true
      }

      entries.append(
        .action(
          title: actionTitle(for: action),
          systemImage: actionIcon(for: action),
          isEnabled: isActionEnabled(action),
          action: { performAction(action) }
        )
      )
    }

    return entries
  }
}

// MARK: - Context Menu

private enum QuickAccessContextMenuEntry {
  case action(
    title: String,
    systemImage: String,
    isEnabled: Bool = true,
    action: () -> Void
  )
  case separator
}

private struct QuickAccessContextMenuPresenter: NSViewRepresentable {
  let entries: [QuickAccessContextMenuEntry]

  func makeCoordinator() -> Coordinator {
    Coordinator(entries: entries)
  }

  func makeNSView(context: Context) -> ContextMenuHostView {
    let view = ContextMenuHostView()
    view.coordinator = context.coordinator
    return view
  }

  func updateNSView(_ nsView: ContextMenuHostView, context: Context) {
    context.coordinator.entries = entries
    nsView.coordinator = context.coordinator
  }

  final class Coordinator: NSObject {
    var entries: [QuickAccessContextMenuEntry]

    init(entries: [QuickAccessContextMenuEntry]) {
      self.entries = entries
    }

    var hasMenuItems: Bool {
      entries.contains { entry in
        if case .action = entry {
          return true
        }
        return false
      }
    }

    func showMenu(for event: NSEvent, in view: NSView) {
      guard hasMenuItems else { return }
      guard let window = view.window else { return }

      let menu = NSMenu()
      menu.autoenablesItems = false

      for entry in entries {
        switch entry {
        case .action(let title, let systemImage, let isEnabled, let action):
          let item = NSMenuItem(title: title, action: #selector(performMenuAction(_:)), keyEquivalent: "")
          item.target = self
          item.isEnabled = isEnabled
          item.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: title)
          item.representedObject = QuickAccessContextMenuAction(action)

          menu.addItem(item)
        case .separator:
          menu.addItem(.separator())
        }
      }

      menu.update()

      let screenPoint = window.convertPoint(toScreen: event.locationInWindow)
      let menuLocation = menuTopLeftLocationWithCursorNearTailItem(
        from: screenPoint,
        menu: menu,
        window: window
      )
      menu.popUp(positioning: nil, at: menuLocation, in: nil)
    }

    @objc private func performMenuAction(_ sender: NSMenuItem) {
      guard let action = sender.representedObject as? QuickAccessContextMenuAction else { return }
      action.perform()
    }

    private func menuTopLeftLocationWithCursorNearTailItem(
      from point: NSPoint,
      menu: NSMenu,
      window: NSWindow
    ) -> NSPoint {
      let targetIndex = menuItemIndexNearCursor(in: menu)
      let targetCenterY = verticalOffsetToItemCenter(at: targetIndex, in: menu)
      let menuSize = menuSize(for: menu)
      let preferredPoint = NSPoint(
        x: point.x - 28,
        y: point.y + targetCenterY
      )
      let screen = window.screen ?? NSScreen.screens.first

      guard let visibleFrame = screen?.visibleFrame else {
        return preferredPoint
      }

      return NSPoint(
        x: min(max(preferredPoint.x, visibleFrame.minX + 8), visibleFrame.maxX - menuSize.width - 8),
        y: min(max(preferredPoint.y, visibleFrame.minY + menuSize.height + 8), visibleFrame.maxY - 8)
      )
    }

    private func menuItemIndexNearCursor(in menu: NSMenu) -> Int {
      let candidateIndex = max(0, menu.items.count - 2)
      if !menu.items[candidateIndex].isSeparatorItem {
        return candidateIndex
      }

      return menu.items.lastIndex { !$0.isSeparatorItem } ?? 0
    }

    private func verticalOffsetToItemCenter(at targetIndex: Int, in menu: NSMenu) -> CGFloat {
      let rowsAbove = menu.items.prefix(targetIndex).reduce(6) { partial, item in
        partial + menuItemHeight(item)
      }
      return rowsAbove + menuItemHeight(menu.items[targetIndex]) / 2
    }

    private func menuItemHeight(_ item: NSMenuItem) -> CGFloat {
      item.isSeparatorItem ? 9 : 22
    }

    private func menuSize(for menu: NSMenu) -> NSSize {
      let measured = menu.size
      guard measured.width > 0, measured.height > 0 else {
        let height = menu.items.reduce(12) { partial, item in
          partial + menuItemHeight(item)
        }
        return NSSize(width: 220, height: height)
      }
      return measured
    }
  }

  final class ContextMenuHostView: NSView {
    weak var coordinator: Coordinator?
    private var eventMonitor: Any?

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      updateEventMonitor()
    }

    deinit {
      if let eventMonitor {
        NSEvent.removeMonitor(eventMonitor)
      }
    }

    private func updateEventMonitor() {
      if let eventMonitor {
        NSEvent.removeMonitor(eventMonitor)
        self.eventMonitor = nil
      }

      guard window != nil else { return }

      eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [
        .rightMouseDown,
        .leftMouseDown,
      ]) { [weak self] event in
        guard let self else { return event }
        return handleMouseDown(event)
      }
    }

    private func handleMouseDown(_ event: NSEvent) -> NSEvent? {
      guard event.window === window else { return event }
      guard isContextClick(event) else { return event }
      guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return event }
      guard coordinator?.hasMenuItems == true else { return event }

      coordinator?.showMenu(for: event, in: self)
      return nil
    }

    private func isContextClick(_ event: NSEvent) -> Bool {
      event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
    }
  }
}

private final class QuickAccessContextMenuAction: NSObject {
  private let action: () -> Void

  init(_ action: @escaping () -> Void) {
    self.action = action
    super.init()
  }

  func perform() {
    action()
  }
}

// MARK: - Conditional View Extension

extension View {
  /// Conditionally applies a transformation to the view
  @ViewBuilder
  func `if`(
    _ condition: Bool,
    transform: (Self) -> some View
  ) -> some View {
    if condition {
      transform(self)
    } else {
      self
    }
  }
}
