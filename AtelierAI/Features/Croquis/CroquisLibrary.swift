import Foundation
import SwiftUI

@MainActor
final class CroquisLibrary: ObservableObject {
    @Published private(set) var allCroquis: [Croquis] = []
    @Published private(set) var userCroquis: [Croquis] = []

    init() {
        loadBuiltInCroquis()
        loadUserCroquis()
    }

    private func loadBuiltInCroquis() {
        allCroquis = Croquis.builtInCroquis
    }

    private func loadUserCroquis() {
        if let data = UserDefaults.standard.data(forKey: "userCroquis"),
           let croquis = try? JSONDecoder().decode([Croquis].self, from: data) {
            userCroquis = croquis
            allCroquis.append(contentsOf: croquis)
        }
    }

    func addUserCroquis(_ croquis: Croquis) {
        var newCroquis = croquis
        newCroquis = Croquis(
            name: croquis.name,
            category: croquis.category,
            gender: croquis.gender,
            bodyType: croquis.bodyType,
            poseName: croquis.poseName,
            thumbnailName: croquis.thumbnailName,
            model3DName: croquis.model3DName,
            isBuiltIn: false
        )
        userCroquis.append(newCroquis)
        allCroquis.append(newCroquis)
        saveUserCroquis()
    }

    func removeUserCroquis(_ croquis: Croquis) {
        userCroquis.removeAll { $0.id == croquis.id }
        allCroquis.removeAll { $0.id == croquis.id }
        saveUserCroquis()
    }

    private func saveUserCroquis() {
        if let data = try? JSONEncoder().encode(userCroquis) {
            UserDefaults.standard.set(data, forKey: "userCroquis")
        }
    }

    func croquis(for category: CroquisCategory) -> [Croquis] {
        allCroquis.filter { $0.category == category }
    }

    func croquis(for gender: Gender) -> [Croquis] {
        allCroquis.filter { $0.gender == gender }
    }
}