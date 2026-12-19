//
//  EditorClipboard.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/26/26.
//

import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
enum EditorClipboard {
    static func copyPNGData(_ pngData: Data, to pasteboard: NSPasteboard = .general) -> Bool {
        let item = NSPasteboardItem()
        guard item.setData(pngData, forType: .png) else { return false }
        item.setDataProvider(TIFFProvider(pngData: pngData), forTypes: [.tiff])

        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    static func copyString(_ string: String, to pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()

        return pasteboard.setString(string, forType: .string)
    }

    static func copyMP4Data(_ mp4Data: Data, to pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()

        let wroteMP4 = pasteboard.setData(mp4Data, forType: NSPasteboard.PasteboardType(UTType.mpeg4Movie.identifier))
        let wroteMovie = pasteboard.setData(mp4Data, forType: NSPasteboard.PasteboardType(UTType.movie.identifier))

        return wroteMP4 || wroteMovie
    }
}

// Publish PNG immediately. Only pay for TIFF if a paste destination requests it.
private final class TIFFProvider: NSObject, NSPasteboardItemDataProvider {
    private let pngData: Data

    init(pngData: Data) {
        self.pngData = pngData
    }

    nonisolated func pasteboard(
        _ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType
    ) {
        if type == .tiff, let tiff = NSBitmapImageRep(data: pngData)?.tiffRepresentation {
            item.setData(tiff, forType: .tiff)
        }
    }
}
