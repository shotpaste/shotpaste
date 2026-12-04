//
//  CrashReportAccessoryView.swift
//  ShotPaste
//
//  Draggable file icon for the problem report alert — users can drag-and-drop
//  the diagnostic log bundle directly onto a browser upload field.
//

import AppKit
import UniformTypeIdentifiers

final class CrashReportAccessoryView: NSView, NSDraggingSource {
  private let fileURL: URL
  private let iconView = NSImageView()
  private var trackingArea: NSTrackingArea?
  private var isHovering = false

  // MARK: - Init

  init(fileURL: URL) {
    self.fileURL = fileURL
    super.init(frame: NSRect(x: 0, y: 0, width: 320, height: 74))
    setupUI()
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError()
  }

  override var wantsUpdateLayer: Bool {
    true
  }

  override func updateLayer() {
    super.updateLayer()
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.cornerRadius = Size.radiusMd
      layer?.cornerCurve = .continuous
      layer?.borderWidth = 1
      layer?.borderColor = (isHovering ? ShotPastePalette.nsAccent.withAlphaComponent(0.55) : ShotPastePalette.nsBorder).cgColor
      layer?.backgroundColor = (isHovering ? ShotPastePalette.nsHover : ShotPastePalette.nsCard).cgColor
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    trackingArea = area
  }

  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .openHand)
  }

  override func mouseEntered(with _: NSEvent) {
    isHovering = true
    needsDisplay = true
  }

  override func mouseExited(with _: NSEvent) {
    isHovering = false
    needsDisplay = true
  }

  override func mouseDown(with event: NSEvent) {
    let pasteboardItem = NSPasteboardItem()
    pasteboardItem.setString(fileURL.absoluteString, forType: .fileURL)

    let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
    let iconImage = iconView.image ?? NSImage()
    let iconSize = NSSize(width: 40, height: 40)
    let clickPoint = convert(event.locationInWindow, from: nil)
    let dragFrame = NSRect(
      x: clickPoint.x - iconSize.width / 2,
      y: clickPoint.y - iconSize.height / 2,
      width: iconSize.width,
      height: iconSize.height
    )
    draggingItem.setDraggingFrame(dragFrame, contents: iconImage)

    beginDraggingSession(with: [draggingItem], event: event, source: self)
  }

  func draggingSession(
    _: NSDraggingSession,
    sourceOperationMaskFor _: NSDraggingContext
  ) -> NSDragOperation {
    .copy
  }

  // MARK: - UI

  private func setupUI() {
    wantsLayer = true
    setAccessibilityRole(.group)
    setAccessibilityLabel("\(fileURL.lastPathComponent), \(L10n.CrashReport.accessoryHint)")

    let icon = NSWorkspace.shared.icon(forFile: fileURL.path)
    icon.size = NSSize(width: 40, height: 40)
    iconView.image = icon
    iconView.isEditable = false
    iconView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(iconView)

    let nameLabel = NSTextField(labelWithString: fileURL.lastPathComponent)
    nameLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
    nameLabel.textColor = .labelColor
    nameLabel.lineBreakMode = .byTruncatingMiddle
    nameLabel.maximumNumberOfLines = 1

    let hintLabel = NSTextField(wrappingLabelWithString: L10n.CrashReport.accessoryHint)
    hintLabel.font = .systemFont(ofSize: 11)
    hintLabel.textColor = .secondaryLabelColor
    hintLabel.maximumNumberOfLines = 2

    let textStack = NSStackView(views: [nameLabel, hintLabel])
    textStack.orientation = .vertical
    textStack.alignment = .leading
    textStack.spacing = 3
    textStack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(textStack)

    let gripIcon = NSImageView()
    if let symbol = NSImage(
      systemSymbolName: "line.3.horizontal",
      accessibilityDescription: nil
    )?.withSymbolConfiguration(.init(pointSize: 11, weight: .semibold)) {
      gripIcon.image = symbol
    }
    gripIcon.contentTintColor = .tertiaryLabelColor
    gripIcon.translatesAutoresizingMaskIntoConstraints = false
    addSubview(gripIcon)

    NSLayoutConstraint.activate([
      iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
      iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
      iconView.widthAnchor.constraint(equalToConstant: 40),
      iconView.heightAnchor.constraint(equalToConstant: 40),

      textStack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
      textStack.trailingAnchor.constraint(equalTo: gripIcon.leadingAnchor, constant: -10),
      textStack.centerYAnchor.constraint(equalTo: centerYAnchor),

      gripIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
      gripIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
      gripIcon.widthAnchor.constraint(equalToConstant: 14),
    ])

    needsDisplay = true
  }
}
