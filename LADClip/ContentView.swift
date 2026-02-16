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
import Combine

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Item.timestamp, order: .reverse) private var items: [Item]
    @EnvironmentObject private var clipboardMonitor: ClipboardMonitor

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
    }

    private func addItem() {
        clipboardMonitor.captureFromPasteboardIfAvailable()
    }

    private func deleteItems(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                modelContext.delete(items[index])
            }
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
        clipboardMonitor.markAppPasteboardWrite()
    }

    private func deleteItem(_ item: Item) {
        withAnimation {
            modelContext.delete(item)
        }
    }
}

#Preview {
    // In-memory model container for previews
    let schema = Schema([Item.self])
    let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: schema, configurations: [configuration])

    // Provide a ClipboardMonitor so @EnvironmentObject is satisfied
    let monitor = ClipboardMonitor(container: container)
    return ContentView()
        .environmentObject(monitor)
        .modelContainer(container)
}

