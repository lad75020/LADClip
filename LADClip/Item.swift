//
//  Item.swift
//  LADClip
//
//  Created by Laurent Dubertrand on 20/12/2025.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    var text: String?
    var imageData: Data?

    init(timestamp: Date, text: String? = nil, imageData: Data? = nil) {
        self.timestamp = timestamp
        self.text = text
        self.imageData = imageData
    }
}
