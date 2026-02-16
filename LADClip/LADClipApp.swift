//
//  LADClipApp.swift
//  LADClip
//
//  Created by Laurent Dubertrand on 20/12/2025.
//

import SwiftUI
import SwiftData
import AppKit

@main
struct LADClipApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    @StateObject private var clipboardMonitor: ClipboardMonitor
    
    init() {
        let container = sharedModelContainer
        _clipboardMonitor = StateObject(wrappedValue: ClipboardMonitor(container: container))
    }

    var body: some Scene {
        MenuBarExtra("LADClip", systemImage: "clipboard") {
            VStack(alignment: .leading, spacing: 8) {
                ContentView()
                    .environmentObject(clipboardMonitor)
                    .frame(minWidth: 320, minHeight: 420)
                    .onAppear {
                        NSApp.setActivationPolicy(.accessory)
                    }

                Divider()

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Label("Quit LADClip", systemImage: "power")
                }
                .buttonStyle(.borderless)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .modelContainer(sharedModelContainer)
        }
        .modelContainer(sharedModelContainer)
    }
}
