import SwiftUI
import Combine
import SwiftData
import AppKit
import UniformTypeIdentifiers

@MainActor
final class ClipboardMonitor: ObservableObject {
    private var pasteboardChangeCount = NSPasteboard.general.changeCount
    private var clipboardTimer: Timer?
    private var lastAppPasteboardChangeCount: Int? = nil

    private let context: ModelContext

    init(container: ModelContainer) {
        self.context = ModelContext(container)
        startClipboardMonitoring()
    }

    deinit {
        clipboardTimer?.invalidate()
    }

    func markAppPasteboardWrite() {
        // Called when the app writes to the pasteboard, so the next change can be ignored.
        lastAppPasteboardChangeCount = NSPasteboard.general.changeCount
    }

    private func startClipboardMonitoring() {
        clipboardTimer?.invalidate()
        pasteboardChangeCount = NSPasteboard.general.changeCount
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            guard let self else { return }
            let pb = NSPasteboard.general
            let current = pb.changeCount
            guard current != pasteboardChangeCount else { return }
            print("[ClipboardMonitor] Pasteboard changed: current=\(current), previous=\(pasteboardChangeCount), lastAppWrite=\(String(describing: lastAppPasteboardChangeCount))")
            // If the change came from our own copy action, skip capturing once.
            if let last = lastAppPasteboardChangeCount, current == last {
                print("[ClipboardMonitor] Skipping change from app write: \(current)")
                pasteboardChangeCount = current
                lastAppPasteboardChangeCount = nil
                return
            }
            pasteboardChangeCount = current
            captureFromPasteboardIfAvailable()
        }
        if let clipboardTimer {
            RunLoop.main.add(clipboardTimer, forMode: .common)
        }
    }

    func captureFromPasteboardIfAvailable() {
        let pb = NSPasteboard.general
        var capturedText: String?
        var capturedImageData: Data?

        // 1) Prefer image file URLs on the pasteboard (actual image content)
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            if let imageURL = urls.first(where: { url in
                if let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType {
                    return type.conforms(to: .image)
                }
                return UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
            }) {
                if let data = try? Data(contentsOf: imageURL) {
                    capturedImageData = data
                }
            }
        }

        // 2) If no image via URL, try raw image data types directly from the pasteboard
        let imageUTIs: [UTType] = [.png, .tiff, .jpeg, .gif, .bmp, .heic, .heif]
        for uti in imageUTIs {
            let pbType = NSPasteboard.PasteboardType(uti.identifier)
            if let data = pb.data(forType: pbType) {
                capturedImageData = data
                break
            }
        }

        // 3) If still no image, try reading NSImage objects (can be file icons in Finder copies)
        if capturedImageData == nil {
            if let images = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage], let image = images.first {
                if let tiffData = image.tiffRepresentation {
                    capturedImageData = tiffData
                }
            }
        }

        // 3.5) If still no text, try RTF and RTFD and extract plain text
        if capturedImageData == nil && capturedText == nil {
            if let rtfData = pb.data(forType: .rtf),
               let attributed = try? NSAttributedString(
                    data: rtfData,
                    options: [.documentType: NSAttributedString.DocumentType.rtf],
                    documentAttributes: nil
               ) {
                let trimmed = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    capturedText = trimmed
                }
            } else if let rtfdData = pb.data(forType: .rtfd),
                      let attributed = try? NSAttributedString(
                        data: rtfdData,
                        options: [.documentType: NSAttributedString.DocumentType.rtfd],
                        documentAttributes: nil
                      ) {
                let trimmed = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    capturedText = trimmed
                }
            }
        }

        // 4) Only fall back to plain text if no image was captured
        if capturedImageData == nil {
            if let text = pb.string(forType: .string) {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    capturedText = trimmed
                }
            }
        }

        print("[ClipboardMonitor] Capture attempt -> text: \(capturedText != nil), image: \(capturedImageData != nil)")

        guard capturedText != nil || capturedImageData != nil else { return }

        let newItem = Item(timestamp: Date(), text: capturedText, imageData: capturedImageData)
        context.insert(newItem)
        do {
            try context.save()
            print("[ClipboardMonitor] Saved new item at \(newItem.timestamp)")
        } catch {
            print("[ClipboardMonitor] Failed to save item: \(error)")
        }
    }
}

