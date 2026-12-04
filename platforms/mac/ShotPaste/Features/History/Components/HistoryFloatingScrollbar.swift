//
//  HistoryFloatingScrollbar.swift
//  ShotPaste
//
//  Custom vertical scrollbar overlay for the expanded floating history grid.
//  Auto-hides when idle; thin, elegant thumb with transparent track.
//

import SwiftUI

struct HistoryFloatingScrollbar: View {
  @ObservedObject var controller: HistoryScrollController
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var scale: CGFloat = 1.0

  @State private var isHovering = false
  @State private var isDragging = false
  @State private var dragStartOffset: CGFloat = 0
  @State private var isScrolling = false
  @State private var scrollHideTask: Task<Void, Never>?

  private let trackWidth: CGFloat = 14
  private let restingThumbWidth: CGFloat = 4
  private let activeThumbWidth: CGFloat = 6.5
  private let thumbMinHeight: CGFloat = 40
  private let hideDelay: UInt64 = 900_000_000

  private var isVisible: Bool {
    controller.isScrollable && (isHovering || isDragging || isScrolling)
  }

  private var currentThumbWidth: CGFloat {
    (isHovering || isDragging) ? activeThumbWidth : restingThumbWidth
  }

  private var thumbHeight: CGFloat {
    guard controller.visibleHeight > 0, controller.contentHeight > 0 else {
      return thumbMinHeight
    }
    let ratio = controller.visibleHeight / controller.contentHeight
    return max(controller.visibleHeight * ratio, thumbMinHeight)
  }

  private var thumbOffset: CGFloat {
    guard controller.maxOffset > 0 else { return 0 }
    let trackHeight = max(controller.visibleHeight - thumbHeight, 1)
    let progress = min(max(controller.offset / controller.maxOffset, 0), 1)
    return progress * trackHeight
  }

  private var thumbColor: Color {
    let baseOpacity: CGFloat = isDragging
      ? (colorScheme == .dark ? 0.56 : 0.44)
      : (isHovering ? (colorScheme == .dark ? 0.42 : 0.34) : (colorScheme == .dark ? 0.30 : 0.24))
    return colorScheme == .dark
      ? Color.white.opacity(baseOpacity)
      : Color.black.opacity(baseOpacity)
  }

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .topTrailing) {
        // Keep the hover/click track hit-testable whenever scrollable so hovering the
        // right edge wakes the auto-hidden thumb smoothly.
        Rectangle()
          .fill(Color.clear)
          .frame(width: trackWidth)
          .contentShape(Rectangle())
          .onHover { hovering in
            isHovering = hovering
            if !hovering {
              startScrollHideTimer()
            }
          }
          .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
              .onEnded { value in
                guard abs(value.translation.height) < 4 else { return }
                let trackHeight = max(geometry.size.height - thumbHeight, 1)
                let clampedY = min(max(value.location.y - thumbHeight / 2, 0), trackHeight)
                let targetOffset = (clampedY / trackHeight) * controller.maxOffset
                controller.scrollTo(offset: targetOffset)
              }
          )

        // Thumb
        Capsule()
          .fill(thumbColor)
          .frame(width: currentThumbWidth, height: thumbHeight)
          .padding(.trailing, 3)
          .offset(y: thumbOffset)
          .opacity(isVisible ? 1 : 0)
          .allowsHitTesting(isVisible)
          .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
              .onChanged { value in
                if !isDragging {
                  isDragging = true
                  dragStartOffset = controller.offset
                }

                let deltaY = value.translation.height / max(scale, 0.01)
                let trackHeight = controller.visibleHeight - thumbHeight
                guard trackHeight > 0 else { return }
                let scrollRatio = deltaY / trackHeight
                let targetOffset = dragStartOffset + (scrollRatio * controller.maxOffset)
                controller.scrollTo(offset: targetOffset)
              }
              .onEnded { _ in
                isDragging = false
                startScrollHideTimer()
              }
          )
      }
      .frame(width: trackWidth, height: geometry.size.height)
    }
    .frame(width: trackWidth)
    .allowsHitTesting(controller.isScrollable)
    .animation(ShotPasteMotion.resolve(.easeInOut(duration: 0.2), reduceMotion: reduceMotion), value: isVisible)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: currentThumbWidth)
    .animation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion), value: thumbColor)
    .onChange(of: controller.offset) { _ in
      isScrolling = true
      startScrollHideTimer()
    }
    .onDisappear {
      scrollHideTask?.cancel()
      scrollHideTask = nil
    }
  }

  private func startScrollHideTimer() {
    scrollHideTask?.cancel()
    scrollHideTask = Task {
      try? await Task.sleep(nanoseconds: hideDelay)
      guard !Task.isCancelled else { return }
      await MainActor.run {
        if !isHovering, !isDragging {
          isScrolling = false
        }
      }
    }
  }
}
