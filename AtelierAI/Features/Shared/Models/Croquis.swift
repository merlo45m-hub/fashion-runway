import Foundation
import SwiftUI

struct Croquis: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var category: CroquisCategory
    var gender: Gender
    var bodyType: BodyType
    var poseName: String
    var thumbnailName: String
    var model3DName: String?
    var isBuiltIn: Bool

    init(
        name: String,
        category: CroquisCategory,
        gender: Gender,
        bodyType: BodyType,
        poseName: String,
        thumbnailName: String,
        model3DName: String? = nil,
        isBuiltIn: Bool = true
    ) {
        self.id = UUID()
        self.name = name
        self.category = category
        self.gender = gender
        self.bodyType = bodyType
        self.poseName = poseName
        self.thumbnailName = thumbnailName
        self.model3DName = model3DName
        self.isBuiltIn = isBuiltIn
    }
}

enum CroquisCategory: String, Codable, CaseIterable, Identifiable {
    case standard = "Standard"
    case plusSize = "Plus Size"
    case petite = "Petite"
    case tall = "Tall"
    case maternity = "Maternity"
    case child = "Child"
    case male = "Male"
    case unisex = "Unisex"

    var id: String { rawValue }
    var systemImage: String {
        switch self {
        case .standard: return "figure.stand"
        case .plusSize: return "figure.stand.line.dotted.figure.stand"
        case .petite: return "figure.stand"
        case .tall: return "figure.stand"
        case .maternity: return "figure.stand.line.dotted.figure.stand"
        case .child: return "figure.stand"
        case .male: return "figure.stand"
        case .unisex: return "figure.stand"
        }
    }
}

enum Gender: String, Codable, CaseIterable, Identifiable {
    case female = "Female"
    case male = "Male"
    case unisex = "Unisex"
    case child = "Child"

    var id: String { rawValue }
}

enum BodyType: String, Codable, CaseIterable, Identifiable {
    case hourglass = "Hourglass"
    case rectangle = "Rectangle"
    case pear = "Pear"
    case apple = "Apple"
    case invertedTriangle = "Inverted Triangle"
    case athletic = "Athletic"
    case standard = "Standard"

    var id: String { rawValue }
}

extension Croquis {
    static let builtInCroquis: [Croquis] = [
        Croquis(
            name: "Female Standard Front",
            category: .standard,
            gender: .female,
            bodyType: .standard,
            poseName: "Front View",
            thumbnailName: "croquis_female_front",
            model3DName: "croquis_female_front.usdz"
        ),
        Croquis(
            name: "Female Standard Side",
            category: .standard,
            gender: .female,
            bodyType: .standard,
            poseName: "Side View",
            thumbnailName: "croquis_female_side",
            model3DName: "croquis_female_side.usdz"
        ),
        Croquis(
            name: "Female Standard Back",
            category: .standard,
            gender: .female,
            bodyType: .standard,
            poseName: "Back View",
            thumbnailName: "croquis_female_back",
            model3DName: "croquis_female_back.usdz"
        ),
        Croquis(
            name: "Female Plus Size Front",
            category: .plusSize,
            gender: .female,
            bodyType: .standard,
            poseName: "Front View",
            thumbnailName: "croquis_plus_front",
            model3DName: "croquis_plus_front.usdz"
        ),
        Croquis(
            name: "Male Standard Front",
            category: .male,
            gender: .male,
            bodyType: .standard,
            poseName: "Front View",
            thumbnailName: "croquis_male_front",
            model3DName: "croquis_male_front.usdz"
        ),
        Croquis(
            name: "Child Standard Front",
            category: .child,
            gender: .child,
            bodyType: .standard,
            poseName: "Front View",
            thumbnailName: "croquis_child_front",
            model3DName: "croquis_child_front.usdz"
        ),
    ]
}