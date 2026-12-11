import Foundation
import SwiftData
import CoreTransferable
import UniformTypeIdentifiers

@Model
class TaskModel: Identifiable {
    @Attribute(.unique) var id: UUID
    var name: String
    var desc: String
    var color: String
    var icon: String?
    var notifyEnabled: Bool = false

    init(name: String, desc: String, color: String, icon: String?, notifyEnabled: Bool = false) {
        self.id = UUID()
        self.name = name
        self.desc = desc
        self.color = color
        self.icon = icon
        self.notifyEnabled = notifyEnabled
    }
}

struct TaskTransfer: Codable, Transferable {
    let id: UUID
    let name: String
    let desc: String
    let color: String
    let icon: String?
    let notifyEnabled: Bool

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}
