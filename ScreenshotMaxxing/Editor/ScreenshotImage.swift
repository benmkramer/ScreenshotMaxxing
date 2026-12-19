//
//  ScreenshotImage.swift
//  ScreenshotMaxxing
//

import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The preview and Copy & Trash use the same snapshot, even if the file changes while editing.
nonisolated struct ScreenshotImage: Sendable {
    let pixels: CGImage
    private let originalPNG: Data?

    init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let pixels = CGImageSourceCreateImageAtIndex(source, 0, options),
            CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else {
            throw ImageRendererError.unreadableImage(url)
        }

        self.pixels = pixels
        originalPNG =
            CGImageSourceGetType(source) as String? == UTType.png.identifier
                && CGImageSourceGetCount(source) == 1 ? data : nil
    }

    func clipboardPNG(annotations: [Annotation]) async throws -> Data {
        if annotations.isEmpty, let originalPNG {
            return originalPNG
        }

        return try await Task.detached(priority: .userInitiated) {
            try ImageRenderer().renderPNG(sourceImage: CIImage(cgImage: pixels), annotations: annotations)
        }.value
    }
}
