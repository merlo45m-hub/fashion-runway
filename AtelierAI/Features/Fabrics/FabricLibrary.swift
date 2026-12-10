import Foundation
import SwiftUI

@MainActor
final class FabricLibrary: ObservableObject {
    @Published private(set) var allSwatches: [FabricSwatch] = []
    @Published private(set) var userSwatches: [FabricSwatch] = []

    init() {
        loadBuiltInSwatches()
        loadUserSwatches()
    }

    private func loadBuiltInSwatches() {
        allSwatches = FabricSwatch.builtInSwatches
    }

    private func loadUserSwatches() {
        if let data = UserDefaults.standard.data(forKey: "userSwatches"),
           let swatches = try? JSONDecoder().decode([FabricSwatch].self, from: data) {
            userSwatches = swatches
            allSwatches.append(contentsOf: swatches)
        }
    }

    func addCustomSwatch(_ swatch: FabricSwatch) {
        userSwatches.append(swatch)
        allSwatches.append(swatch)
        saveUserSwatches()
    }

    func removeUserSwatch(_ swatch: FabricSwatch) {
        userSwatches.removeAll { $0.id == swatch.id }
        allSwatches.removeAll { $0.id == swatch.id }
        saveUserSwatches()
    }

    private func saveUserSwatches() {
        if let data = try? JSONEncoder().encode(userSwatches) {
            UserDefaults.standard.set(data, forKey: "userSwatches")
        }
    }

    func swatches(for category: FabricCategory) -> [FabricSwatch] {
        allSwatches.filter { $0.category == category }
    }

    func swatches(for patternType: PatternType) -> [FabricSwatch] {
        allSwatches.filter { $0.patternType == patternType }
    }

    func solidColors() -> [FabricSwatch] {
        allSwatches.filter { $0.patternType == .solid }
    }
}