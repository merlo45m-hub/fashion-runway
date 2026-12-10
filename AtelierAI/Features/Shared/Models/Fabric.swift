import Foundation
import SwiftUI

struct FabricSwatch: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var category: FabricCategory
    var patternType: PatternType
    var color: FabricColor
    var thumbnailName: String
    var patternImageName: String?
    var repeatX: Bool
    var repeatY: Bool
    var scale: Double
    var rotation: Double
    var isBuiltIn: Bool

    init(
        name: String,
        category: FabricCategory,
        patternType: PatternType,
        color: FabricColor,
        thumbnailName: String,
        patternImageName: String? = nil,
        repeatX: Bool = true,
        repeatY: Bool = true,
        scale: Double = 1.0,
        rotation: Double = 0.0,
        isBuiltIn: Bool = true
    ) {
        self.id = UUID()
        self.name = name
        self.category = category
        self.patternType = patternType
        self.color = color
        self.thumbnailName = thumbnailName
        self.patternImageName = patternImageName
        self.repeatX = repeatX
        self.repeatY = repeatY
        self.scale = scale
        self.rotation = rotation
        self.isBuiltIn = isBuiltIn
    }
}

enum FabricCategory: String, Codable, CaseIterable, Identifiable {
    case cotton = "Cotton"
    case silk = "Silk"
    case wool = "Wool"
    case linen = "Linen"
    case denim = "Denim"
    case knit = "Knit"
    case lace = "Lace"
    case chiffon = "Chiffon"
    case velvet = "Velvet"
    case leather = "Leather"
    case synthetic = "Synthetic"
    case custom = "Custom"

    var id: String { rawValue }
    var systemImage: String {
        switch self {
        case .cotton: return "leaf"
        case .silk: return "sparkles"
        case .wool: return "cloud"
        case .linen: return "leaf.arrow.circlepath"
        case .denim: return "square.grid.2x2"
        case .knit: return "link"
        case .lace: return "star"
        case .chiffon: return "wind"
        case .velvet: return "diamond"
        case .leather: return "square"
        case .synthetic: return "atom"
        case .custom: return "paintbrush"
        }
    }
}

enum PatternType: String, Codable, CaseIterable, Identifiable {
    case solid = "Solid"
    case stripe = "Stripe"
    case plaid = "Plaid"
    case floral = "Floral"
    case geometric = "Geometric"
    case polkaDot = "Polka Dot"
    case houndstooth = "Houndstooth"
    case herringbone = "Herringbone"
    case paisley = "Paisley"
    case abstract = "Abstract"
    case animal = "Animal Print"
    case custom = "Custom"

    var id: String { rawValue }
}

struct FabricColor: Codable, Hashable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(_ color: Color) {
        let uiColor = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.red = Double(r)
        self.green = Double(g)
        self.blue = Double(b)
        self.alpha = Double(a)
    }

    var color: Color {
        Color(red: red, green: green, blue: blue, opacity: alpha)
    }

    var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

extension FabricSwatch {
    static let builtInSwatches: [FabricSwatch] = [
        FabricSwatch(name: "White Cotton", category: .cotton, patternType: .solid, color: FabricColor(red: 1.0, green: 1.0, blue: 1.0), thumbnailName: "fabric_white_cotton"),
        FabricSwatch(name: "Black Cotton", category: .cotton, patternType: .solid, color: FabricColor(red: 0.1, green: 0.1, blue: 0.1), thumbnailName: "fabric_black_cotton"),
        FabricSwatch(name: "Navy Denim", category: .denim, patternType: .solid, color: FabricColor(red: 0.1, green: 0.2, blue: 0.4), thumbnailName: "fabric_navy_denim"),
        FabricSwatch(name: "Red Silk", category: .silk, patternType: .solid, color: FabricColor(red: 0.8, green: 0.1, blue: 0.2), thumbnailName: "fabric_red_silk"),
        FabricSwatch(name: "Black Silk", category: .silk, patternType: .solid, color: FabricColor(red: 0.1, green: 0.1, blue: 0.1), thumbnailName: "fabric_black_silk"),
        FabricSwatch(name: "White Linen", category: .linen, patternType: .solid, color: FabricColor(red: 0.95, green: 0.95, blue: 0.9), thumbnailName: "fabric_white_linen"),
        FabricSwatch(name: "Stripe Navy White", category: .cotton, patternType: .stripe, color: FabricColor(red: 0.2, green: 0.3, blue: 0.5), thumbnailName: "fabric_stripe_navy"),
        FabricSwatch(name: "Plaid Red Black", category: .wool, patternType: .plaid, color: FabricColor(red: 0.6, green: 0.1, blue: 0.1), thumbnailName: "fabric_plaid_red"),
        FabricSwatch(name: "Floral Blue", category: .chiffon, patternType: .floral, color: FabricColor(red: 0.3, green: 0.5, blue: 0.8), thumbnailName: "fabric_floral_blue"),
        FabricSwatch(name: "Polka Dot Black White", category: .cotton, patternType: .polkaDot, color: FabricColor(red: 0.1, green: 0.1, blue: 0.1), thumbnailName: "fabric_polka_black"),
        FabricSwatch(name: "Houndstooth Grey", category: .wool, patternType: .houndstooth, color: FabricColor(red: 0.4, green: 0.4, blue: 0.4), thumbnailName: "fabric_houndstooth_grey"),
        FabricSwatch(name: "Leather Black", category: .leather, patternType: .solid, color: FabricColor(red: 0.1, green: 0.1, blue: 0.1), thumbnailName: "fabric_leather_black"),
        FabricSwatch(name: "Leather Brown", category: .leather, patternType: .solid, color: FabricColor(red: 0.4, green: 0.25, blue: 0.1), thumbnailName: "fabric_leather_brown"),
        FabricSwatch(name: "Velvet Emerald", category: .velvet, patternType: .solid, color: FabricColor(red: 0.0, green: 0.4, blue: 0.2), thumbnailName: "fabric_velvet_emerald"),
        FabricSwatch(name: "Lace White", category: .lace, patternType: .custom, color: FabricColor(red: 1.0, green: 1.0, blue: 1.0), thumbnailName: "fabric_lace_white"),
    ]
}