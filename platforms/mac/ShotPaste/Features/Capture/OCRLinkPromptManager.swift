//
//  OCRLinkPromptManager.swift
//  ShotPaste
//
//  Floating prompt shown after OCR capture when the recognized text contains
//  web links, offering to open them (CleanShot-style). Unlike AppToastManager
//  the panel accepts mouse input so the links are clickable.
//

import AppKit
import SwiftUI

@MainActor
final class OCRLinkPromptManager {
  static let shared = OCRLinkPromptManager()

  private static let autoDismissDelay: TimeInterval = 10
  fileprivate static let panelWidth: CGFloat = 380
  /// Sits above the bottom-center toast slot so a "Copied to Clipboard"
  /// success toast and this prompt never overlap.
  private static let bottomMargin: CGFloat = 100

  private var panel: NSPanel?
  private var dismissTask: Task<Void, Never>?
  private var activePresentationID = UUID()

  private init() {}

  func show(links: [URL]) {
    guard !links.isEmpty, let screen = targetScreen() else { return }

    dismissTask?.cancel()
    dismissTask = nil
    panel?.orderOut(nil)
    panel = nil

    let presentationID = UUID()
    activePresentationID = presentationID

    let content = OCRLinkPromptView(
      links: links,
      onOpen: { [weak self] url in
        NSWorkspace.shared.open(url)
        DiagnosticLogger.shared.log(.info, .ocr, "OCR link prompt opened link", context: ["host": url.host ?? ""])
        self?.dismiss(presentationID: presentationID)
      },
      onOpenAll: { [weak self] in
        for url in links {
          NSWorkspace.shared.open(url)
        }
        DiagnosticLogger.shared.log(
          .info,
          .ocr,
          "OCR link prompt opened all links",
          context: ["count": "\(links.count)"]
        )
        self?.dismiss(presentationID: presentationID)
      },
      onClose: { [weak self] in
        self?.dismiss(presentationID: presentationID)
      },
      onHoverChange: { [weak self] hovering in
        self?.setHoverPaused(hovering, presentationID: presentationID)
      }
    )

    let hostingView = NSHostingView(rootView: content)
    let fittingSize = hostingView.fittingSize
    let size = CGSize(width: Self.panelWidth, height: max(52, fittingSize.height))

    let visibleFrame = screen.visibleFrame
    let frame = CGRect(
      x: visibleFrame.midX - size.width / 2,
      y: visibleFrame.minY + Self.bottomMargin,
      width: size.width,
      height: size.height
    )

    let newPanel = OCRLinkPromptPanel(
      contentRect: frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    newPanel.onEscapeRequested = { [weak self] in
      self?.dismiss(presentationID: presentationID)
    }
    newPanel.level = .statusBar
    newPanel.isOpaque = false
    newPanel.backgroundColor = .clear
    newPanel.hasShadow = true
    newPanel.isMovable = true
    newPanel.isMovableByWindowBackground = true
    newPanel.becomesKeyOnlyIfNeeded = true
    newPanel.appearance = ThemeManager.shared.nsAppearance
    newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    newPanel.contentView = hostingView
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    newPanel.alphaValue = reduceMotion ? 1 : 0
    newPanel.orderFrontRegardless()
    panel = newPanel

    if !reduceMotion {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.16
        newPanel.animator().alphaValue = 1
      }
    }

    scheduleAutoDismiss(presentationID: presentationID)
    DiagnosticLogger.shared.log(
      .info,
      .ocr,
      "OCR link prompt shown",
      context: ["linkCount": "\(links.count)"]
    )
  }

  private func scheduleAutoDismiss(presentationID: UUID) {
    dismissTask?.cancel()
    dismissTask = Task { [weak self] in
      do {
        try await Task.sleep(nanoseconds: UInt64(Self.autoDismissDelay * 1_000_000_000))
        self?.dismiss(presentationID: presentationID)
      } catch {
        // Cancelled — a newer presentation or hover pause took over.
      }
    }
  }

  private func setHoverPaused(_ paused: Bool, presentationID: UUID) {
    guard presentationID == activePresentationID else { return }
    if paused {
      dismissTask?.cancel()
      dismissTask = nil
    } else {
      scheduleAutoDismiss(presentationID: presentationID)
    }
  }

  private func dismiss(presentationID: UUID) {
    guard presentationID == activePresentationID else { return }
    dismissTask?.cancel()
    dismissTask = nil

    guard let panel else { return }
    self.panel = nil
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      panel.orderOut(nil)
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.16
      panel.animator().alphaValue = 0
    } completionHandler: {
      MainActor.assumeIsolated {
        panel.orderOut(nil)
      }
    }
  }

  private func targetScreen() -> NSScreen? {
    let mouseLocation = NSEvent.mouseLocation
    if let hovered = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) {
      return hovered
    }
    return NSScreen.main ?? NSScreen.screens.first
  }
}

private final class OCRLinkPromptPanel: NSPanel {
  var onEscapeRequested: (() -> Void)?

  override func keyDown(with event: NSEvent) {
    if event.keyCode == 53 {
      onEscapeRequested?()
      return
    }
    super.keyDown(with: event)
  }
}

// MARK: - View

private struct OCRLinkPromptView: View {
  let links: [URL]
  let onOpen: (URL) -> Void
  let onOpenAll: () -> Void
  let onClose: () -> Void
  let onHoverChange: (Bool) -> Void

  @ObservedObject private var themeManager = ThemeManager.shared
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var appeared = false

  var body: some View {
    VStack(alignment: .center, spacing: 6) {
      // Drag Handle Pill
      Capsule()
        .fill(ShotPastePalette.secondaryText.opacity(0.32))
        .frame(width: 28, height: 3.5)

      VStack(alignment: .leading, spacing: 10) {
        // MARK: - Header

        HStack(alignment: .center, spacing: 10) {
          // Icon Badge
          ZStack {
            Circle()
              .fill(ShotPastePalette.accentSubtle)
            Image(systemName: "link")
              .font(.system(size: 13, weight: .bold))
              .foregroundStyle(ShotPastePalette.accent)
          }
          .frame(width: 28, height: 28)

          // Title & optional Subtitle
          VStack(alignment: .leading, spacing: 2) {
            Text(title)
              .font(ShotPasteTypography.headline)
              .foregroundStyle(ShotPastePalette.text)

            if links.count > 1 {
              Text(L10n.PreferencesCapture.ocrLinkDetectionDescription)
                .font(ShotPasteTypography.caption)
                .foregroundStyle(ShotPastePalette.secondaryText)
                .lineLimit(1)
            }
          }

          Spacer(minLength: 6)

          // Open All button if multiple links
          if links.count > 1 {
            Button(action: onOpenAll) {
              HStack(spacing: 4) {
                Text(L10n.OCR.openAllLinks)
                  .font(ShotPasteTypography.caption)
                  .fontWeight(.semibold)
                Image(systemName: "arrow.up.right")
                  .font(.system(size: 9, weight: .bold))
              }
            }
            .buttonStyle(ShotPastePillButtonStyle(isProminent: true, cornerRadius: 999, horizontalPadding: 9, minHeight: 24))
            .help(L10n.OCR.openAllLinks)
          }

          // Close button
          Button(action: onClose) {
            Image(systemName: "xmark")
              .font(.system(size: 10.5, weight: .bold))
          }
          .buttonStyle(ShotPasteIconButtonStyle(size: 24, cornerRadius: 12))
          .accessibilityLabel(L10n.Common.close)
        }

        // MARK: - Link Rows

        if links.count > 4 {
          ScrollView {
            linkList
          }
          .frame(maxHeight: 220)
        } else {
          linkList
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.top, 8)
    .padding(.bottom, 12)
    .frame(width: OCRLinkPromptManager.panelWidth, alignment: .leading)
    .background(ShotPastePanelBackground(cornerRadius: Size.radiusLg))
    .scaleEffect(reduceMotion || appeared ? 1.0 : 0.96)
    .opacity(appeared ? 1.0 : 0.0)
    .preferredColorScheme(themeManager.systemAppearance)
    .onAppear {
      if reduceMotion {
        appeared = true
      } else {
        withAnimation(ShotPasteMotion.snappySpring) {
          appeared = true
        }
      }
    }
    .onHover(perform: onHoverChange)
  }

  private var linkList: some View {
    VStack(spacing: 6) {
      ForEach(links, id: \.absoluteString) { link in
        OCRLinkRowCard(link: link, onOpen: { onOpen(link) })
      }
    }
  }

  private var title: String {
    links.count == 1
      ? L10n.OCR.linkDetectedTitle
      : L10n.OCR.linksDetectedTitle(links.count)
  }
}

private struct OCRLinkRowCard: View {
  let link: URL
  let onOpen: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHoveringRow = false
  @State private var isHoveringCopy = false
  @State private var isHoveringOpen = false
  @State private var isCopied = false

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "globe")
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(isHoveringRow ? ShotPastePalette.accent : ShotPastePalette.secondaryText)

      Text(OCRLinkDetector.displayString(for: link))
        .font(ShotPasteTypography.subheadline)
        .foregroundStyle(ShotPastePalette.text)
        .lineLimit(1)
        .truncationMode(.middle)

      Spacer(minLength: 4)

      HStack(spacing: 4) {
        // Copy Button
        Button {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(link.absoluteString, forType: .string)
          withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
            isCopied = true
          }
          AppToastManager.shared.show(
            message: L10n.OCR.linkCopiedToast,
            style: .success,
            position: .bottomCenter,
            duration: 1.5,
            variant: .compact
          )
          Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
              withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
                isCopied = false
              }
            }
          }
        } label: {
          Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(isCopied ? ShotPastePalette.success : (isHoveringCopy ? ShotPastePalette.text : ShotPastePalette.secondaryText))
            .frame(width: 24, height: 24)
            .background(
              RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHoveringCopy ? ShotPastePalette.hover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
          isHoveringCopy = hovering
        }
        .help(L10n.OCR.copyLink)
        .accessibilityLabel(L10n.OCR.copyLink)

        // Open Button
        Button(action: onOpen) {
          HStack(spacing: 3) {
            Text(L10n.Common.open)
              .font(ShotPasteTypography.caption)
              .fontWeight(.semibold)
            Image(systemName: "arrow.up.right")
              .font(.system(size: 9, weight: .bold))
          }
          .foregroundStyle(isHoveringOpen ? .white : ShotPastePalette.text)
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(isHoveringOpen ? ShotPastePalette.action : ShotPastePalette.hover)
          )
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
          isHoveringOpen = hovering
        }
        .help(L10n.OCR.openLinkAccessibility(link.absoluteString))
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .background(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .fill(isHoveringRow ? ShotPastePalette.hover : ShotPastePalette.card)
    )
    .overlay(
      RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        .strokeBorder(isHoveringRow ? ShotPastePalette.accent.opacity(0.45) : ShotPastePalette.border, lineWidth: 1)
    )
    .contentShape(RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous))
    .onTapGesture {
      onOpen()
    }
    .onHover { hovering in
      withAnimation(ShotPasteMotion.resolve(ShotPasteMotion.quick, reduceMotion: reduceMotion)) {
        isHoveringRow = hovering
      }
    }
  }
}
