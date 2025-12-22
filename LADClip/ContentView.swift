//
//  ContentView.swift
//  LADClip
//
//  Created by Laurent Dubertrand on 20/12/2025.
//

import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var items: [Item]
    
    @State private var pasteboardChangeCount = NSPasteboard.general.changeCount
    @State private var clipboardTimer: Timer?
    @State private var lastAppPasteboardChangeCount: Int? = nil

    var body: some View {
        NavigationSplitView {
            List {
                ForEach(items, id: \Item.persistentModelID) { item in
                    NavigationLink {
                        VStack(alignment: .leading, spacing: 12) {
                            if let text = item.text, !text.isEmpty {
                                ScrollView {
                                    Text(text)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            if let data = item.imageData, let nsImage = NSImage(data: data) {
                                ScrollView([.vertical, .horizontal]) {
                                    Image(nsImage: nsImage)
                                        .resizable()
                                        .scaledToFit()
                                }
                                .frame(maxHeight: 400)
                            }
                            Text(item.timestamp, format: Date.FormatStyle(date: .numeric, time: .standard))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            if let data = item.imageData, let nsImage = NSImage(data: data) {
                                Image(nsImage: nsImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 40, height: 40)
                                    .clipped()
                                    .cornerRadius(6)
                            } else {
                                Image(systemName: "doc.text")
                                    .frame(width: 40, height: 40)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                if let text = item.text, !text.isEmpty {
                                    Text(text)
                                        .lineLimit(1)
                                } else if item.imageData != nil {
                                    Text("Image")
                                } else {
                                    Text("Empty")
                                }
                                Text(item.timestamp, format: Date.FormatStyle(date: .numeric, time: .standard))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 8) {
                                Button {
                                    copyItemToPasteboard(item)
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                .buttonStyle(.borderless)
                                .help("Copy back")

                                Button(role: .destructive) {
                                    deleteItem(item)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help("Delete")
                            }
                        }
                    }
                }
                .onDelete(perform: deleteItems)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            Text("Select an item")
        }
        .onAppear { startClipboardMonitoring() }
        .onDisappear { stopClipboardMonitoring() }
    }

    private func addItem() {
        captureFromPasteboardIfAvailable()
    }

    private func deleteItems(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                modelContext.delete(items[index])
            }
        }
    }
    
    private func startClipboardMonitoring() {
        stopClipboardMonitoring()
        pasteboardChangeCount = NSPasteboard.general.changeCount
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { _ in
            let pb = NSPasteboard.general
            let current = pb.changeCount
            guard current != pasteboardChangeCount else { return }
            // If the change came from our own copy action, skip capturing once.
            if let last = lastAppPasteboardChangeCount, current == last {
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

    private func stopClipboardMonitoring() {
        clipboardTimer?.invalidate()
        clipboardTimer = nil
    }

    private func addItemFromPasteboard() {
        captureFromPasteboardIfAvailable()
    }

    private func captureFromPasteboardIfAvailable() {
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
        if capturedImageData == nil {
            let imageUTIs: [UTType] = [.png, .tiff, .jpeg, .gif, .bmp, .heic, .heif]
            for uti in imageUTIs {
                let pbType = NSPasteboard.PasteboardType(uti.identifier)
                if let data = pb.data(forType: pbType) {
                    capturedImageData = data
                    break
                }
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

        // 4) Only fall back to plain text if no image was captured
        if capturedImageData == nil {
            if let text = pb.string(forType: .string) {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    capturedText = trimmed
                }
            }
        }

        guard capturedText != nil || capturedImageData != nil else { return }

        withAnimation {
            let newItem = Item(timestamp: Date(), text: capturedText, imageData: capturedImageData)
            modelContext.insert(newItem)
        }
    }

    private func copyItemToPasteboard(_ item: Item) {
        let pb = NSPasteboard.general
        pb.clearContents()
        var writers: [NSPasteboardWriting] = []
        if let text = item.text, !text.isEmpty {
            writers.append(text as NSString)
        }
        if let data = item.imageData, let image = NSImage(data: data) {
            writers.append(image)
        }
        if writers.isEmpty { return }
        pb.writeObjects(writers)
        lastAppPasteboardChangeCount = pb.changeCount
    }

    private func deleteItem(_ item: Item) {
        withAnimation {
            modelContext.delete(item)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Item.self, inMemory: true)
}

