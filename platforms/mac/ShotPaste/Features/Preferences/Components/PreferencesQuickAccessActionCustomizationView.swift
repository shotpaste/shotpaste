//
//  PreferencesQuickAccessActionCustomizationView.swift
//  ShotPaste
//
//  Quick Access card preview and action ordering controls.
//

import SwiftUI
import UniformTypeIdentifiers

struct QuickAccessActionCustomizationView: View {
  @ObservedObject var manager: QuickAccessManager
  @ObservedObject private var actionStore = QuickAccessActionConfigurationStore.shared
  @ObservedObject private var swipeActionStore = QuickAccessSwipeActionStore.shared
  @State private var draggedAction: QuickAccessActionKind? = nil
  @State private var activeDragID: UUID? = nil
  @State private var mouseUpMonitor: Any?

  var body: some View {
    Section(L10n.PreferencesQuickAccess.previewSection) {
      HStack {
        Spacer()
        QuickAccessSettingsPreviewCard(
          scale: CGFloat(manager.overlayScale),
          actionStore: actionStore,
          swipeActionStore: swipeActionStore,
          isReordering: draggedAction != nil
        )
        Spacer()
      }
      .padding(.vertical, 10)
    }

    Section(L10n.PreferencesQuickAccess.quickActionsSection) {
      VStack(alignment: .leading, spacing: 10) {
        Text(L10n.PreferencesQuickAccess.quickActionsDescription)
          .font(.caption)
          .foregroundColor(.secondary)
          .padding(.horizontal, 10)

        VStack(spacing: 0) {
          ForEach(Array(actionStore.actionOrder.enumerated()), id: \.element.id) { index, action in
            QuickAccessActionConfigurationRow(
              action: action,
              assignedSlot: actionStore.assignedSlot(for: action),
              index: index,
              actionStore: actionStore,
              isEnabled: Binding(
                get: { actionStore.isEnabled(action) },
                set: { actionStore.setEnabled(action, enabled: $0) }
              ),
              draggedAction: $draggedAction,
              activeDragID: $activeDragID
            )

            if index < actionStore.actionOrder.count - 1 {
              Divider()
            }
          }
        }
        .onAppear {
          // Authoritative drag-end signal: leftMouseUp always fires on the main thread
          // at the end of every drag, even when performDrop is skipped because SwiftUI
          // replaced a List row's drop delegate mid-reorder.
          mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { event in
            if draggedAction != nil {
              draggedAction = nil
            }
            if activeDragID != nil {
              activeDragID = nil
            }
            return event
          }
        }
        .onDisappear {
          if let monitor = mouseUpMonitor {
            NSEvent.removeMonitor(monitor)
            mouseUpMonitor = nil
          }
        }

        HStack {
          Spacer()
          Button(L10n.PreferencesQuickAccess.resetActions) {
            actionStore.resetToDefaults()
            swipeActionStore.resetToDefaults()
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
      }
      .padding(.vertical, 4)
    }
  }
}

private struct QuickAccessActionConfigurationRow: View {
  let action: QuickAccessActionKind
  let assignedSlot: QuickAccessActionSlot?
  let index: Int
  let actionStore: QuickAccessActionConfigurationStore
  @Binding var isEnabled: Bool
  @Binding var draggedAction: QuickAccessActionKind?
  @Binding var activeDragID: UUID?
  @State private var isHandleHovered = false
  @State private var isRowHovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 8) {
      // Drag handle — reorder only
      ShotPasteDragGripView(isDragging: draggedAction == action)
        .frame(width: 18, height: 22)
        .contentShape(Rectangle().inset(by: -4))
        .onHover { isHandleHovered = $0 }
        .onDrag {
          let dragID = UUID()
          activeDragID = dragID
          draggedAction = action

          let provider = DragTrackingItemProvider()
          if let data = action.rawValue.data(using: .utf8) {
            provider.registerDataRepresentation(
              forTypeIdentifier: UTType.quickAccessReorder.identifier,
              visibility: .ownProcess
            ) { completion in
              completion(data, nil)
              return nil
            }
          }

          provider.onDeinit = { [dragID] in
            Task { @MainActor in
              if activeDragID == dragID {
                activeDragID = nil
                draggedAction = nil
              }
            }
          }
          return provider
        } preview: {
          // No visual ghost — handle-drag is a reorder-only gesture.
          // Returning an empty view keeps the system from spawning a default snapshot.
          Color.clear.frame(width: 1, height: 1)
        }

      // Row body — slot assignment drag
      HStack(spacing: 10) {
        actionLabel

        Spacer()

        placementBadge

        Toggle("", isOn: $isEnabled)
          .labelsHidden()
          .accessibilityLabel(action.settingsTitle)
      }
      .contentShape(Rectangle())
      .onDrag {
        draggedAction = nil
        return QuickAccessActionDragPayload.itemProvider(action: action, source: .actionList)
      } preview: {
        QuickAccessActionDragPreview(action: action)
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .background(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .fill(rowBackgroundColor)
    )
    .opacity(draggedAction == action ? 0.35 : 1.0)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: isRowHovered)
    .onHover { isRowHovered = $0 }
    .onDrop(of: [UTType.quickAccessReorder], delegate: ReorderDropDelegate(
      targetAction: action,
      targetIndex: index,
      actionStore: actionStore,
      draggedAction: $draggedAction
    ))
  }

  private var rowBackgroundColor: Color {
    if draggedAction == action { return ShotPastePalette.selected }
    return isRowHovered ? ShotPastePalette.hover.opacity(0.65) : Color.clear
  }

  private var actionLabel: some View {
    HStack(spacing: 10) {
      Image(systemName: action.systemImage)
        .font(.system(size: 13.5, weight: .semibold))
        .foregroundStyle(assignedSlot != nil ? ShotPastePalette.accent : ShotPastePalette.secondaryText)
        .frame(width: 22, height: 22)
        .background(
          (assignedSlot != nil ? ShotPastePalette.accentSubtle : ShotPastePalette.surfaceSubtle),
          in: RoundedRectangle(cornerRadius: Size.radiusSm, style: .continuous)
        )

      Text(action.settingsTitle)
        .font(ShotPasteTypography.label)
        .foregroundStyle(ShotPastePalette.text)
        .lineLimit(1)
    }
  }

  private var placementBadge: some View {
    let isAssigned = assignedSlot != nil
    return Text(assignedSlot?.settingsTitle ?? L10n.PreferencesQuickAccess.notOnCard)
      .font(ShotPasteTypography.badge)
      .foregroundStyle(isAssigned ? ShotPastePalette.accent : ShotPastePalette.secondaryText)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(
        isAssigned ? ShotPastePalette.accentSubtle : ShotPastePalette.surfaceSubtle,
        in: Capsule()
      )
      .overlay(
        Capsule()
          .strokeBorder(
            isAssigned ? ShotPastePalette.accent.opacity(0.25) : ShotPastePalette.border.opacity(0.7),
            lineWidth: 0.75
          )
      )
  }
}

private struct QuickAccessActionDragPreview: View {
  let action: QuickAccessActionKind

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: action.systemImage)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.secondary)
        .frame(width: 16)

      Text(action.settingsTitle)
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(1)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
    .overlay(
      RoundedRectangle(cornerRadius: 8)
        .stroke(.quaternary, lineWidth: 1)
    )
    .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 4)
    .fixedSize(horizontal: true, vertical: false)
  }
}

private struct ReorderDropDelegate: DropDelegate {
  let targetAction: QuickAccessActionKind
  let targetIndex: Int
  let actionStore: QuickAccessActionConfigurationStore
  @Binding var draggedAction: QuickAccessActionKind?

  func validateDrop(info _: DropInfo) -> Bool {
    draggedAction != nil
  }

  func dropEntered(info _: DropInfo) {
    guard let sourceAction = draggedAction,
          sourceAction != targetAction else { return }

    guard let sourceIndex = actionStore.actionOrder.firstIndex(of: sourceAction) else { return }

    if sourceIndex != targetIndex {
      withAnimation(.default) {
        actionStore.moveAction(
          from: IndexSet(integer: sourceIndex),
          to: targetIndex > sourceIndex ? targetIndex + 1 : targetIndex
        )
      }
    }
  }

  func performDrop(info _: DropInfo) -> Bool {
    // Belt-and-suspenders: also reset here for cases where the monitor fires late.
    Task { @MainActor in
      draggedAction = nil
    }
    return true
  }

  func dropUpdated(info _: DropInfo) -> DropProposal? {
    DropProposal(operation: .move)
  }
}

private final class DragTrackingItemProvider: NSItemProvider {
  var onDeinit: (() -> Void)?
  deinit {
    onDeinit?()
  }
}
