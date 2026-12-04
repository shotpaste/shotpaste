//
//  HistoryContextMenu.swift
//  ShotPaste
//
//  Context menu for history items
//

import SwiftUI

struct HistoryContextMenu: View {
  let record: CaptureHistoryRecord
  @ObservedObject private var transcriptionResults = TranscriptionResultsModel.shared

  var body: some View {
    if let id = transcriptionResults.resultID(for: record) {
      Button {
        TranscriptionResultsWindowController.shared.show(id)
      } label: {
        Label(L10n.TranscriptionResults.view, systemImage: "text.bubble")
      }
      Divider()
    }

    Button {
      NSWorkspace.shared.activateFileViewerSelecting([record.fileURL])
    } label: {
      Label(L10n.Common.openInFinder, systemImage: "folder")
    }

    Button {
      HistoryWindowController.shared.copyToClipboard([record])
    } label: {
      Label(L10n.Common.copy, systemImage: "doc.on.doc")
    }

    Button {
      HistoryWindowController.shared.openItem(record)
    } label: {
      Label(L10n.Common.open, systemImage: "arrow.up.forward.square")
    }

    Divider()

    Button(role: .destructive) {
      HistoryWindowController.shared.deleteRecords([record], asksConfirmation: true)
    } label: {
      Label(L10n.Common.deleteAction, systemImage: "trash")
    }
  }
}
