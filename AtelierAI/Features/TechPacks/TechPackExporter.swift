import Foundation
import SwiftUI
import PDFKit
import UIKit
import UniformTypeIdentifiers

// MARK: - ExportStroke (for PDF rendering)

struct ExportStroke: Codable {
    var points: [ExportStrokePoint] = []
    var color: UIColor
    var size: CGFloat
    var opacity: CGFloat
    var tool: String
    var isComplete: Bool = false
    var createdAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case points, color, size, opacity, tool, isComplete, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        points = try container.decode([ExportStrokePoint].self, forKey: .points)
        let colorData = try container.decode(Data.self, forKey: .color)
        color = try NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: colorData) ?? .black
        size = try container.decode(CGFloat.self, forKey: .size)
        opacity = try container.decode(CGFloat.self, forKey: .opacity)
        tool = try container.decode(String.self, forKey: .tool)
        isComplete = try container.decode(Bool.self, forKey: .isComplete)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(points, forKey: .points)
        let colorData = try NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: true)
        try container.encode(colorData, forKey: .color)
        try container.encode(size, forKey: .size)
        try container.encode(opacity, forKey: .opacity)
        try container.encode(tool, forKey: .tool)
        try container.encode(isComplete, forKey: .isComplete)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

struct ExportStrokePoint: Codable {
    let location: CGPoint
    let pressure: CGFloat
    let azimuth: CGFloat
    let altitude: CGFloat
    let timestamp: TimeInterval
    var size: CGFloat = 1.0
    var opacity: CGFloat = 1.0

    enum CodingKeys: String, CodingKey {
        case location, pressure, azimuth, altitude, timestamp, size, opacity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        location = try container.decode(CGPoint.self, forKey: .location)
        pressure = try container.decode(CGFloat.self, forKey: .pressure)
        azimuth = try container.decode(CGFloat.self, forKey: .azimuth)
        altitude = try container.decode(CGFloat.self, forKey: .altitude)
        timestamp = try container.decode(TimeInterval.self, forKey: .timestamp)
        size = try container.decode(CGFloat.self, forKey: .size)
        opacity = try container.decode(CGFloat.self, forKey: .opacity)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(location, forKey: .location)
        try container.encode(pressure, forKey: .pressure)
        try container.encode(azimuth, forKey: .azimuth)
        try container.encode(altitude, forKey: .altitude)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encode(size, forKey: .size)
        try container.encode(opacity, forKey: .opacity)
    }
}

struct TechPackExporter {
    static func export(_ project: DesignProject, includeRenderings: Bool = true) -> Data? {
        let pdfMetaData = [
            kCGPDFContextCreator: "AtelierAI",
            kCGPDFContextAuthor: "Fashion Designer",
            kCGPDFContextTitle: "Tech Pack: \(project.name)",
        ]

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = pdfMetaData as [String: Any]

        let pageWidth = 612.0  // 8.5 inches at 72 DPI
        let pageHeight = 792.0 // 11 inches at 72 DPI
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight), format: format)

        return renderer.pdfData { context in
            var yPosition: CGFloat = 40
            let margin: CGFloat = 40
            let contentWidth = pageWidth - 2 * margin

            // Cover Page
            drawCoverPage(context: context, project: project, pageWidth: pageWidth, pageHeight: pageHeight, margin: margin, yPosition: &yPosition)

            // Design Overview
            context.beginPage()
            yPosition = 40
            drawDesignOverview(context: context, project: project, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)

            // Technical Drawings
            if includeRenderings {
                context.beginPage()
                yPosition = 40
                drawTechnicalDrawings(context: context, project: project, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)
            }

            // Fabric & Material Specifications
            context.beginPage()
            yPosition = 40
            drawFabricSpecs(context: context, project: project, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)

            // Construction Details
            context.beginPage()
            yPosition = 40
            drawConstructionDetails(context: context, project: project, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)

            // Measurements
            context.beginPage()
            yPosition = 40
            drawMeasurements(context: context, project: project, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)

            // Bill of Materials
            context.beginPage()
            yPosition = 40
            drawBillOfMaterials(context: context, project: project, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)
        }
    }

    private static func drawCoverPage(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        pageWidth: CGFloat,
        pageHeight: CGFloat,
        margin: CGFloat,
        yPosition: inout CGFloat
    ) {
        let titleFont = UIFont.systemFont(ofSize: 36, weight: .bold)
        let subtitleFont = UIFont.systemFont(ofSize: 18, weight: .medium)
        let bodyFont = UIFont.systemFont(ofSize: 14)
        let textColor = UIColor.label

        // Title
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: textColor
        ]
        let titleString = NSAttributedString(string: "TECH PACK", attributes: titleAttrs)
        titleString.draw(at: CGPoint(x: margin, y: yPosition))
        yPosition += 50

        // Project Name
        let nameAttrs: [NSAttributedString.Key: Any] = [
            .font: subtitleFont,
            .foregroundColor: textColor
        ]
        let nameString = NSAttributedString(string: project.name, attributes: nameAttrs)
        nameString.draw(at: CGPoint(x: margin, y: yPosition))
        yPosition += 40

        // Divider
        context.cgContext.setStrokeColor(UIColor.separator.cgColor)
        context.cgContext.setLineWidth(1)
        context.cgContext.move(to: CGPoint(x: margin, y: yPosition))
        context.cgContext.addLine(to: CGPoint(x: pageWidth - margin, y: yPosition))
        context.cgContext.strokePath()
        yPosition += 30

        // Details
        let details = [
            ("Date", DateFormatter.techPackDate.string(from: project.createdAt)),
            ("Canvas Size", "\(Int(project.canvasWidth)) × \(Int(project.canvasHeight)) px"),
            ("Layers", "\(project.layers.count)"),
            ("Version", "1.0"),
        ]

        for (label, value) in details {
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let valueAttrs: [NSAttributedString.Key: Any] = [
                .font: bodyFont,
                .foregroundColor: textColor
            ]

            let labelString = NSAttributedString(string: "\(label): ", attributes: labelAttrs)
            let valueString = NSAttributedString(string: value, attributes: valueAttrs)

            let combined = NSMutableAttributedString()
            combined.append(labelString)
            combined.append(valueString)
            combined.draw(at: CGPoint(x: margin, y: yPosition))
            yPosition += 24
        }

        // Thumbnail
        if let thumbnailData = project.thumbnailData,
           let image = UIImage(data: thumbnailData) {
            yPosition += 40
            let thumbSize = CGSize(width: 300, height: 400)
            let thumbRect = CGRect(
                x: (pageWidth - thumbSize.width) / 2,
                y: yPosition,
                width: thumbSize.width,
                height: thumbSize.height
            )
            image.draw(in: thumbRect)
        }
    }

    private static func drawDesignOverview(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        drawSectionHeader("DESIGN OVERVIEW", context: context, margin: margin, yPosition: &yPosition)

        let bodyFont = UIFont.systemFont(ofSize: 12)
        let textColor = UIColor.label

        if !project.description.isEmpty {
            let descAttrs: [NSAttributedString.Key: Any] = [
                .font: bodyFont,
                .foregroundColor: textColor
            ]
            let descString = NSAttributedString(string: project.description, attributes: descAttrs)
            let rect = CGRect(x: margin, y: yPosition, width: contentWidth, height: 100)
            descString.draw(in: rect)
            yPosition += 120
        }

        // Layer breakdown
        drawLayerTable(context: context, project: project, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)
    }

    private static func drawLayerTable(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        let headerFont = UIFont.systemFont(ofSize: 10, weight: .semibold)
        let cellFont = UIFont.systemFont(ofSize: 9)
        let headerColor = UIColor.secondaryLabel
        let textColor = UIColor.label

        let columns = [
            ("Layer", 0.3),
            ("Visible", 0.1),
            ("Opacity", 0.1),
            ("Blend Mode", 0.2),
            ("Strokes", 0.15),
        ]

        let colWidths = columns.map { contentWidth * $0.1 }
        var xPos = margin

        // Header
        context.cgContext.setFillColor(UIColor.systemGray5.cgColor)
        context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 24))

        for (index, (title, _)) in columns.enumerated() {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: headerFont,
                .foregroundColor: headerColor
            ]
            let string = NSAttributedString(string: title, attributes: attrs)
            string.draw(at: CGPoint(x: xPos + 4, y: yPosition + 4))
            xPos += colWidths[index]
        }
        yPosition += 24

        // Rows
        for (rowIndex, layer) in project.layers.enumerated() {
            if rowIndex % 2 == 0 {
                context.cgContext.setFillColor(UIColor.systemGray6.cgColor)
                context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 20))
            }

            xPos = margin
            let strokes = layer.strokes.count

            let values = [
                layer.name,
                layer.isVisible ? "Yes" : "No",
                "\(Int(layer.opacity * 100))%",
                layer.blendMode.rawValue.capitalized,
                "\(strokes)"
            ]

            for (index, value) in values.enumerated() {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: cellFont,
                    .foregroundColor: textColor
                ]
                let string = NSAttributedString(string: value, attributes: attrs)
                string.draw(at: CGPoint(x: xPos + 4, y: yPosition + 2))
                xPos += colWidths[index]
            }
            yPosition += 20
        }

        yPosition += 20
    }

    private static func drawTechnicalDrawings(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        drawSectionHeader("TECHNICAL DRAWINGS", context: context, margin: margin, yPosition: &yPosition)

        let drawingWidth = contentWidth * 0.9
        let drawingHeight = drawingWidth * 1.33

        // Combined rendering of all visible layers
        if let combinedImage = renderCombinedLayers(project) {
            let aspect = combinedImage.size.width / combinedImage.size.height
            let fittedHeight = drawingWidth / aspect
            let drawRect = CGRect(
                x: margin + (contentWidth - drawingWidth) / 2,
                y: yPosition,
                width: drawingWidth,
                height: min(fittedHeight, drawingHeight)
            )
            combinedImage.draw(in: drawRect)
            yPosition += drawRect.height + 20
        }

        // Individual layer views
        let visibleLayers = project.layers.filter { $0.isVisible }
        if visibleLayers.count > 1 {
            let thumbWidth = (contentWidth - 30) / 4
            let thumbHeight = thumbWidth * 1.33

            for (index, layer) in visibleLayers.enumerated() {
                if index % 4 == 0 && index > 0 {
                    yPosition += thumbHeight + 10
                }

                let col = index % 4
                let x = margin + CGFloat(col) * (thumbWidth + 10)

                // Render layer from stroke data
                if let image = renderLayer(layer, canvasSize: CGSize(width: project.canvasWidth, height: project.canvasHeight)),
                   !layer.strokes.isEmpty {
                    let rect = CGRect(x: x, y: yPosition, width: thumbWidth, height: thumbHeight)
                    image.draw(in: rect)

                    // Label
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 8),
                        .foregroundColor: UIColor.secondaryLabel
                    ]
                    let string = NSAttributedString(string: layer.name, attributes: attrs)
                    string.draw(at: CGPoint(x: x, y: yPosition + thumbHeight + 2))
                }
            }
            yPosition += thumbHeight + 30
        }
    }

    private static func drawFabricSpecs(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        drawSectionHeader("FABRIC & MATERIAL SPECIFICATIONS", context: context, margin: margin, yPosition: &yPosition)

        // Placeholder for fabric assignments per layer/region
        let bodyFont = UIFont.systemFont(ofSize: 11)
        let textColor = UIColor.label

        let note = "Fabric assignments are defined per design region. Attach fabric swatches to layers in the AtelierAI app for automatic inclusion."
        let attrs: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: UIColor.secondaryLabel
        ]
        let string = NSAttributedString(string: note, attributes: attrs)
        let rect = CGRect(x: margin, y: yPosition, width: contentWidth, height: 60)
        string.draw(in: rect)
        yPosition += 80

        // Fabric table template
        drawFabricTableTemplate(context: context, margin: margin, contentWidth: contentWidth, yPosition: &yPosition)
    }

    private static func drawFabricTableTemplate(
        context: UIGraphicsPDFRendererContext,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        let headerFont = UIFont.systemFont(ofSize: 10, weight: .semibold)
        let cellFont = UIFont.systemFont(ofSize: 9)
        let headerColor = UIColor.secondaryLabel
        let textColor = UIColor.label

        let columns = [
            ("Region / Layer", 0.3),
            ("Fabric Name", 0.2),
            ("Composition", 0.15),
            ("Weight (gsm)", 0.1),
            ("Color", 0.1),
            ("Supplier", 0.15),
        ]

        let colWidths = columns.map { contentWidth * $0.1 }
        var xPos = margin

        // Header
        context.cgContext.setFillColor(UIColor.systemGray5.cgColor)
        context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 24))

        for (index, (title, _)) in columns.enumerated() {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: headerFont,
                .foregroundColor: headerColor
            ]
            let string = NSAttributedString(string: title, attributes: attrs)
            string.draw(at: CGPoint(x: xPos + 4, y: yPosition + 4))
            xPos += colWidths[index]
        }
        yPosition += 24

        // Empty rows for manual entry
        for row in 0..<6 {
            if row % 2 == 0 {
                context.cgContext.setFillColor(UIColor.systemGray6.cgColor)
                context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 28))
            }

            xPos = margin
            for (index, _) in columns.enumerated() {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: cellFont,
                    .foregroundColor: textColor
                ]
                let string = NSAttributedString(string: "", attributes: attrs)
                string.draw(at: CGPoint(x: xPos + 4, y: yPosition + 6))
                xPos += colWidths[index]
            }
            yPosition += 28
        }

        yPosition += 20
    }

    private static func drawConstructionDetails(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        drawSectionHeader("CONSTRUCTION DETAILS", context: context, margin: margin, yPosition: &yPosition)

        let details = [
            ("Seam Type", "Specify per seam"),
            ("Stitch Type", "Specify per seam"),
            ("Stitch Length", "mm"),
            ("Thread Type", ""),
            ("Thread Color", ""),
            ("Seam Allowance", "cm"),
            ("Hem Type", ""),
            ("Hem Width", "cm"),
            ("Lining", "Yes / No"),
            ("Interfacing", "Specify areas"),
            ("Closure Type", "Zipper / Buttons / Snaps / Hooks"),
            ("Closure Specs", ""),
            ("Labels", "Main / Care / Size / Brand"),
            ("Packaging", ""),
        ]

        let labelFont = UIFont.systemFont(ofSize: 11, weight: .medium)
        let valueFont = UIFont.systemFont(ofSize: 11)
        let labelColor = UIColor.secondaryLabel
        let textColor = UIColor.label

        for (label, placeholder) in details {
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: labelFont,
                .foregroundColor: labelColor
            ]
            let valueAttrs: [NSAttributedString.Key: Any] = [
                .font: valueFont,
                .foregroundColor: textColor
            ]

            let labelString = NSAttributedString(string: "\(label): ", attributes: labelAttrs)
            let valueString = NSAttributedString(string: placeholder, attributes: valueAttrs)

            let combined = NSMutableAttributedString()
            combined.append(labelString)
            combined.append(valueString)

            let rect = CGRect(x: margin, y: yPosition, width: contentWidth, height: 24)
            combined.draw(in: rect)

            // Underline for fill-in
            context.cgContext.setStrokeColor(UIColor.separator.cgColor)
            context.cgContext.setLineWidth(0.5)
            let underlineX = margin + labelString.size().width
            let underlineWidth = contentWidth - labelString.size().width - 20
            context.cgContext.move(to: CGPoint(x: underlineX, y: yPosition + 20))
            context.cgContext.addLine(to: CGPoint(x: underlineX + underlineWidth, y: yPosition + 20))
            context.cgContext.strokePath()

            yPosition += 28
        }
    }

    private static func drawMeasurements(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        drawSectionHeader("MEASUREMENTS SPECIFICATION", context: context, margin: margin, yPosition: &yPosition)

        let measurements = [
            ("POM Code", "Description", "Sample Size", "Tolerance"),
            ("1", "Full Length (HPS to Hem)", "", "±0.5 cm"),
            ("2", "Chest Width (1\" below armhole)", "", "±0.5 cm"),
            ("3", "Waist Width", "", "±0.5 cm"),
            ("4", "Hip Width", "", "±0.5 cm"),
            ("5", "Shoulder Width", "", "±0.3 cm"),
            ("6", "Sleeve Length (CBN to cuff)", "", "±0.5 cm"),
            ("7", "Sleeve Opening", "", "±0.3 cm"),
            ("8", "Armhole Depth", "", "±0.3 cm"),
            ("9", "Neck Width", "", "±0.3 cm"),
            ("10", "Neck Drop (Front)", "", "±0.3 cm"),
            ("11", "Neck Drop (Back)", "", "±0.3 cm"),
            ("12", "Across Shoulder", "", "±0.3 cm"),
            ("13", "Bicep Width", "", "±0.3 cm"),
            ("14", "Elbow Width", "", "±0.3 cm"),
            ("15", "Wrist Width", "", "±0.3 cm"),
        ]

        let headerFont = UIFont.systemFont(ofSize: 9, weight: .semibold)
        let cellFont = UIFont.systemFont(ofSize: 9)
        let headerColor = UIColor.secondaryLabel
        let textColor = UIColor.label

        let colWidths = [contentWidth * 0.1, contentWidth * 0.4, contentWidth * 0.2, contentWidth * 0.2]

        // Header
        context.cgContext.setFillColor(UIColor.systemGray5.cgColor)
        context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 24))

        var xPos = margin
        let headers = measurements[0]
        for (index, title) in [headers.0, headers.1, headers.2, headers.3].enumerated() {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: headerFont,
                .foregroundColor: headerColor
            ]
            let string = NSAttributedString(string: title, attributes: attrs)
            string.draw(at: CGPoint(x: xPos + 4, y: yPosition + 4))
            xPos += colWidths[index]
        }
        yPosition += 24

        // Rows
        for (rowIndex, row) in measurements.dropFirst().enumerated() {
            if rowIndex % 2 == 0 {
                context.cgContext.setFillColor(UIColor.systemGray6.cgColor)
                context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 22))
            }

            xPos = margin
            let values = [row.0, row.1, row.2, row.3]

            for (index, value) in values.enumerated() {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: cellFont,
                    .foregroundColor: textColor
                ]
                let string = NSAttributedString(string: value, attributes: attrs)
                string.draw(at: CGPoint(x: xPos + 4, y: yPosition + 4))
                xPos += colWidths[index]
            }
            yPosition += 22
        }
    }

    private static func drawBillOfMaterials(
        context: UIGraphicsPDFRendererContext,
        project: DesignProject,
        margin: CGFloat,
        contentWidth: CGFloat,
        yPosition: inout CGFloat
    ) {
        drawSectionHeader("BILL OF MATERIALS (BOM)", context: context, margin: margin, yPosition: &yPosition)

        let bomItems = [
            ("Item", "Description", "Material / Fabric", "Qty", "Unit", "Supplier", "Cost", "Total"),
            ("1", "Main Fabric", "", "", "m", "", "", ""),
            ("2", "Lining Fabric", "", "", "m", "", "", ""),
            ("3", "Interfacing", "", "", "m", "", "", ""),
            ("4", "Thread", "", "", "cones", "", "", ""),
            ("5", "Zipper", "", "", "pcs", "", "", ""),
            ("6", "Buttons", "", "", "pcs", "", "", ""),
            ("7", "Labels (Main)", "", "", "pcs", "", "", ""),
            ("8", "Labels (Care)", "", "", "pcs", "", "", ""),
            ("9", "Labels (Size)", "", "", "pcs", "", "", ""),
            ("10", "Packaging", "", "", "pcs", "", "", ""),
        ]

        let headerFont = UIFont.systemFont(ofSize: 8, weight: .semibold)
        let cellFont = UIFont.systemFont(ofSize: 8)
        let headerColor = UIColor.secondaryLabel
        let textColor = UIColor.label

        let colWidths = [
            contentWidth * 0.05,  // Item
            contentWidth * 0.20,  // Description
            contentWidth * 0.20,  // Material
            contentWidth * 0.08,  // Qty
            contentWidth * 0.08,  // Unit
            contentWidth * 0.15,  // Supplier
            contentWidth * 0.12,  // Cost
            contentWidth * 0.12,  // Total
        ]

        // Header
        context.cgContext.setFillColor(UIColor.systemGray5.cgColor)
        context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 22))

        var xPos = margin
        let headers: [String] = [bomItems[0].0, bomItems[0].1, bomItems[0].2, bomItems[0].3, bomItems[0].4, bomItems[0].5, bomItems[0].6, bomItems[0].7]
        for (index, title) in headers.enumerated() {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: headerFont,
                .foregroundColor: headerColor
            ]
            let string = NSAttributedString(string: title, attributes: attrs)
            string.draw(at: CGPoint(x: xPos + 2, y: yPosition + 3))
            xPos += colWidths[index]
        }
        yPosition += 22

        // Rows
        for (rowIndex, row) in bomItems.dropFirst().enumerated() {
            if rowIndex % 2 == 0 {
                context.cgContext.setFillColor(UIColor.systemGray6.cgColor)
                context.cgContext.fill(CGRect(x: margin, y: yPosition, width: contentWidth, height: 22))
            }

            xPos = margin
            let values = [row.0, row.1, row.2, row.3, row.4, row.5, row.6, row.7]

            for (index, value) in values.enumerated() {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: cellFont,
                    .foregroundColor: textColor
                ]
                let string = NSAttributedString(string: value, attributes: attrs)
                string.draw(at: CGPoint(x: xPos + 2, y: yPosition + 3))
                xPos += colWidths[index]
            }
            yPosition += 22
        }
    }

    private static func drawSectionHeader(
        _ title: String,
        context: UIGraphicsPDFRendererContext,
        margin: CGFloat,
        yPosition: inout CGFloat
    ) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 18, weight: .bold),
            .foregroundColor: UIColor.label
        ]
        let string = NSAttributedString(string: title, attributes: attrs)
        string.draw(at: CGPoint(x: margin, y: yPosition))
        yPosition += 30

        // Divider line
        context.cgContext.setStrokeColor(UIColor.label.cgColor)
        context.cgContext.setLineWidth(1.5)
        context.cgContext.move(to: CGPoint(x: margin, y: yPosition))
        context.cgContext.addLine(to: CGPoint(x: margin + 200, y: yPosition))
        context.cgContext.strokePath()
        yPosition += 20
    }

    private static func renderCombinedLayers(_ project: DesignProject) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: project.canvasWidth, height: project.canvasHeight))

        return renderer.image { context in
            UIColor.systemBackground.setFill()
            context.fill(CGRect(origin: .zero, size: CGSize(width: project.canvasWidth, height: project.canvasHeight)))

            for layer in project.layers where layer.isVisible {
                if let image = renderLayer(layer, canvasSize: CGSize(width: project.canvasWidth, height: project.canvasHeight)) {
                    image.draw(
                        in: CGRect(origin: .zero, size: CGSize(width: project.canvasWidth, height: project.canvasHeight)),
                        blendMode: layer.blendMode.cgBlendMode,
                        alpha: CGFloat(layer.opacity)
                    )
                }
            }
        }
    }

    private static func renderLayer(_ layer: CanvasLayer, canvasSize: CGSize) -> UIImage? {
        guard !layer.strokes.isEmpty else { return nil }

        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { context in
            let cgContext = context.cgContext
            cgContext.setFillColor(UIColor.clear.cgColor)
            cgContext.fill(CGRect(origin: .zero, size: canvasSize))

            for strokeData in layer.strokes {
                if let stroke = decodeStroke(strokeData) {
                    drawStroke(stroke, in: cgContext)
                }
            }
        }
    }

    private static func decodeStroke(_ data: Data) -> ExportStroke? {
        return try? JSONDecoder().decode(ExportStroke.self, from: data)
    }

    private static func drawStroke(_ stroke: ExportStroke, in context: CGContext) {
        guard stroke.points.count > 1 else { return }

        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        stroke.color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        context.setStrokeColor(UIColor(red: red, green: green, blue: blue, alpha: alpha * stroke.opacity).cgColor)
        context.setLineWidth(stroke.size)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        let path = CGMutablePath()
        path.move(to: stroke.points[0].location)

        for i in 1..<stroke.points.count {
            let midPoint = CGPoint(
                x: (stroke.points[i-1].location.x + stroke.points[i].location.x) / 2,
                y: (stroke.points[i-1].location.y + stroke.points[i].location.y) / 2
            )
            path.addQuadCurve(to: midPoint, control: stroke.points[i-1].location)
        }

        if stroke.points.count > 2 {
            let lastMidPoint = CGPoint(
                x: (stroke.points[stroke.points.count-2].location.x + stroke.points[stroke.points.count-1].location.x) / 2,
                y: (stroke.points[stroke.points.count-2].location.y + stroke.points[stroke.points.count-1].location.y) / 2
            )
            path.addLine(to: lastMidPoint)
            path.addLine(to: stroke.points.last!.location)
        }

        context.addPath(path)
        context.strokePath()
    }
}

extension DateFormatter {
    static let techPackDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

// MARK: - CSV/Excel Export

extension TechPackExporter {
    enum ExportFormat {
        case pdf
        case csv
        case excel
        case u3m
        case gltf
    }

    static func export(_ project: DesignProject, format: ExportFormat) -> Data? {
        switch format {
        case .pdf:
            return export(project, includeRenderings: true)
        case .csv:
            return exportToCSV(project)
        case .excel:
            return exportToExcel(project)
        case .u3m:
            return exportToU3M(project)
        case .gltf:
            return exportToGLTF(project)
        }
    }

    static func exportToCSV(_ project: DesignProject) -> Data? {
        var csv = ""

        // Project Info
        csv += "Project,\(project.name)\n"
        csv += "Description,\"\(project.description.replacingOccurrences(of: "\"", with: "\"\""))\"\n"
        csv += "Canvas Width,\(project.canvasWidth)\n"
        csv += "Canvas Height,\(project.canvasHeight)\n"
        csv += "Created,\(DateFormatter.techPackDate.string(from: project.createdAt))\n"
        csv += "Updated,\(DateFormatter.techPackDate.string(from: project.updatedAt))\n"
        csv += "Layers,\(project.layers.count)\n\n"

        // Layers
        csv += "LAYER DATA\n"
        csv += "Layer ID,Name,Visible,Opacity,Blend Mode,ExportStroke Count\n"
        for layer in project.layers {
            csv += "\(layer.id),\"\(layer.name)\",\(layer.isVisible),\(layer.opacity),\(layer.blendMode.rawValue),\(layer.strokes.count)\n"
        }
        csv += "\n"

        // Measurements (template)
        csv += "MEASUREMENTS\n"
        csv += "POM Code,Description,Sample Size,Tolerance\n"
        let measurements = [
            ("1", "Full Length (HPS to Hem)", "", "±0.5 cm"),
            ("2", "Chest Width (1\" below armhole)", "", "±0.5 cm"),
            ("3", "Waist Width", "", "±0.5 cm"),
            ("4", "Hip Width", "", "±0.5 cm"),
            ("5", "Shoulder Width", "", "±0.3 cm"),
            ("6", "Sleeve Length (CBN to cuff)", "", "±0.5 cm"),
            ("7", "Sleeve Opening", "", "±0.3 cm"),
            ("8", "Armhole Depth", "", "±0.3 cm"),
            ("9", "Neck Width", "", "±0.3 cm"),
            ("10", "Neck Drop (Front)", "", "±0.3 cm"),
            ("11", "Neck Drop (Back)", "", "±0.3 cm"),
            ("12", "Across Shoulder", "", "±0.3 cm"),
            ("13", "Bicep Width", "", "±0.3 cm"),
            ("14", "Elbow Width", "", "±0.3 cm"),
            ("15", "Wrist Width", "", "±0.3 cm"),
        ]
        for m in measurements {
            csv += "\(m.0),\"\(m.1)\",\"\(m.2)\",\"\(m.3)\"\n"
        }
        csv += "\n"

        // BOM
        csv += "BILL OF MATERIALS\n"
        csv += "Item,Description,Material/Fabric,Qty,Unit,Supplier,Cost,Total\n"
        let bomItems = [
            ("1", "Main Fabric", "", "", "m", "", "", ""),
            ("2", "Lining Fabric", "", "", "m", "", "", ""),
            ("3", "Interfacing", "", "", "m", "", "", ""),
            ("4", "Thread", "", "", "cones", "", "", ""),
            ("5", "Zipper", "", "", "pcs", "", "", ""),
            ("6", "Buttons", "", "", "pcs", "", "", ""),
            ("7", "Labels (Main)", "", "", "pcs", "", "", ""),
            ("8", "Labels (Care)", "", "", "pcs", "", "", ""),
            ("9", "Labels (Size)", "", "", "pcs", "", "", ""),
            ("10", "Packaging", "", "", "pcs", "", "", ""),
        ]
        for item in bomItems {
            csv += "\(item.0),\"\(item.1)\",\"\(item.2)\",\"\(item.3)\",\"\(item.4)\",\"\(item.5)\",\"\(item.6)\",\"\(item.7)\"\n"
        }
        csv += "\n"

        // Construction Details
        csv += "CONSTRUCTION DETAILS\n"
        csv += "Detail,Value\n"
        let construction = [
            ("Seam Type", "Specify per seam"),
            ("Stitch Type", "Specify per seam"),
            ("Stitch Length", "mm"),
            ("Thread Type", ""),
            ("Thread Color", ""),
            ("Seam Allowance", "cm"),
            ("Hem Type", ""),
            ("Hem Width", "cm"),
            ("Lining", "Yes / No"),
            ("Interfacing", "Specify areas"),
            ("Closure Type", "Zipper / Buttons / Snaps / Hooks"),
            ("Closure Specs", ""),
            ("Labels", "Main / Care / Size / Brand"),
            ("Packaging", ""),
        ]
        for c in construction {
            csv += "\"\(c.0)\",\"\(c.1)\"\n"
        }

        return csv.data(using: .utf8)
    }

    static func exportToExcel(_ project: DesignProject) -> Data? {
        // For Excel, we'll create a CSV with .xlsx extension
        // In production, use a library like ExcelKit or generate proper XLSX XML
        guard let csvData = exportToCSV(project) else { return nil }

        // Add BOM for Excel compatibility
        var excelData = Data()
        excelData.append(contentsOf: [0xEF, 0xBB, 0xBF]) // UTF-8 BOM
        excelData.append(csvData)

        return excelData
    }
}

// MARK: - U3M (Universal 3D Material) Export

extension TechPackExporter {
    struct U3MMaterial: Codable {
        let name: String
        let description: String?
        let baseColor: U3MColor
        let metallic: Float
        let roughness: Float
        let normalMap: String?
        let emissive: U3MColor?
        let clearcoat: Float?
        let clearcoatRoughness: Float?
        let ior: Float?
        let transmission: Float?
        let thickness: Float?
        let attenuationDistance: Float?
        let attenuationColor: U3MColor?
    }

    struct U3MColor: Codable {
        let r: Float
        let g: Float
        let b: Float
        let a: Float
    }

    struct U3MExport: Codable {
        let version = "1.0"
        let materials: [U3MMaterial]
        let metadata: U3MMetadata
    }

    struct U3MMetadata: Codable {
        let generator = "AtelierAI"
        let generatorVersion = "1.0"
        let createdAt: String
        let projectName: String
        let projectID: String
    }

    static func exportToU3M(_ project: DesignProject) -> Data? {
        // Create materials from fabric swatches/layers
        var materials: [U3MMaterial] = []

        // Default material from canvas background
        if let settings = project.settings as? ProjectSettings {
            let bgColor = settings.canvasBackgroundColor.uiColor
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            bgColor.getRed(&r, green: &g, blue: &b, alpha: &a)

            materials.append(U3MMaterial(
                name: "Canvas Background",
                description: "Base canvas material",
                baseColor: U3MColor(r: Float(r), g: Float(g), b: Float(b), a: Float(a)),
                metallic: 0.0,
                roughness: 1.0,
                normalMap: nil,
                emissive: nil,
                clearcoat: nil,
                clearcoatRoughness: nil,
                ior: 1.5,
                transmission: nil,
                thickness: nil,
                attenuationDistance: nil,
                attenuationColor: nil
            ))
        }

        // Add fabric materials (placeholder - would come from FabricLibrary)
        // In a real implementation, iterate through assigned fabrics

        let export = U3MExport(
            materials: materials,
            metadata: U3MMetadata(
                createdAt: ISO8601DateFormatter().string(from: Date()),
                projectName: project.name,
                projectID: project.id.uuidString
            )
        )

        return try? JSONEncoder().encode(export)
    }
}

// MARK: - GLTF Export

extension TechPackExporter {
    struct GLTFExport: Codable {
        let asset: GLTFAsset
        let scene: Int?
        let scenes: [GLTFScene]?
        let nodes: [GLTFNode]?
        let meshes: [GLTFMesh]?
        let materials: [GLTFMaterial]?
        let textures: [GLTFTexture]?
        let images: [GLTFImage]?
        let accessors: [GLTFAccessor]?
        let bufferViews: [GLTFBufferView]?
        let buffers: [GLTFBuffer]?
    }

    struct GLTFAsset: Codable {
        let version = "2.0"
        let generator = "AtelierAI"
        let copyright = "© 2024 AtelierAI"
    }

    struct GLTFScene: Codable {
        let name: String
        let nodes: [Int]
    }

    struct GLTFNode: Codable {
        let name: String
        let mesh: Int?
        let translation: [Float]?
        let rotation: [Float]?
        let scale: [Float]?
        let children: [Int]?
    }

    struct GLTFMesh: Codable {
        let name: String
        let primitives: [GLTFPrimitive]
    }

    struct GLTFPrimitive: Codable {
        let attributes: GLTFAttributes
        let material: Int?
        let mode: Int = 4 // TRIANGLES
    }

    struct GLTFAttributes: Codable {
        let POSITION: Int
        let NORMAL: Int?
        let TEXCOORD_0: Int?
    }

    struct GLTFMaterial: Codable {
        let name: String
        let pbrMetallicRoughness: GLTFPBRMetallicRoughness?
        let normalTexture: GLTFTextureInfo?
        let emissiveTexture: GLTFTextureInfo?
        let occlusionTexture: GLTFTextureInfo?
        let doubleSided: Bool?
    }

    struct GLTFPBRMetallicRoughness: Codable {
        let baseColorFactor: [Float]?
        let baseColorTexture: GLTFTextureInfo?
        let metallicFactor: Float = 0.0
        let roughnessFactor: Float = 1.0
    }

    struct GLTFTextureInfo: Codable {
        let index: Int
        let texCoord: Int = 0
    }

    struct GLTFTexture: Codable {
        let source: Int
        let sampler: Int?
    }

    struct GLTFImage: Codable {
        let uri: String
        let mimeType: String
    }

    struct GLTFAccessor: Codable {
        let bufferView: Int
        let componentType: Int
        let count: Int
        let type: String
        let min: [Float]?
        let max: [Float]?
    }

    struct GLTFBufferView: Codable {
        let buffer: Int
        let byteOffset: Int?
        let byteLength: Int
        let target: Int?
    }

    struct GLTFBuffer: Codable {
        let byteLength: Int
        let uri: String?
    }

    static func exportToGLTF(_ project: DesignProject) -> Data? {
        // Create a basic GLTF with a single plane mesh representing the canvas
        let canvasWidth = Float(project.canvasWidth) / 1000.0 // Convert to meters
        let canvasHeight = Float(project.canvasHeight) / 1000.0

        // Generate plane vertices (2 triangles)
        let positions: [Float] = [
            0, 0, 0,
            canvasWidth, 0, 0,
            canvasWidth, canvasHeight, 0,
            0, canvasHeight, 0
        ]

        let normals: [Float] = Array(repeating: [0, 0, 1], count: 4).flatMap { $0 }
        let texCoords: [Float] = [
            0, 1,
            1, 1,
            1, 0,
            0, 0
        ]
        let indices: [UInt16] = [0, 1, 2, 0, 2, 3]

        // Create buffer data
        let positionData = Data(bytes: positions, count: positions.count * MemoryLayout<Float>.size)
        let normalData = Data(bytes: normals, count: normals.count * MemoryLayout<Float>.size)
        let texCoordData = Data(bytes: texCoords, count: texCoords.count * MemoryLayout<Float>.size)
        let indexData = Data(bytes: indices, count: indices.count * MemoryLayout<UInt16>.size)

        let bufferData = positionData + normalData + texCoordData + indexData

        let export = GLTFExport(
            asset: GLTFAsset(),
            scene: 0,
            scenes: [GLTFScene(name: project.name, nodes: [0])],
            nodes: [GLTFNode(name: "Canvas", mesh: 0, translation: [0, 0, 0], rotation: [0, 0, 0, 1], scale: [1, 1, 1])],
            meshes: [GLTFMesh(name: "CanvasPlane", primitives: [GLTFPrimitive(
                attributes: GLTFAttributes(POSITION: 0, NORMAL: 1, TEXCOORD_0: 2),
                material: 0
            )], children: [])],
            materials: [GLTFMaterial(
                name: "CanvasMaterial",
                pbrMetallicRoughness: GLTFPBRMetallicRoughness(
                    baseColorFactor: [1.0, 1.0, 1.0, 1.0],
                    baseColorTexture: nil,
                    metallicFactor: 0.0,
                    roughnessFactor: 1.0
                ),
                normalTexture: nil,
                emissiveTexture: nil,
                occlusionTexture: nil,
                doubleSided: true
            )],
            textures: [GLTFTexture(source: 0, sampler: 0)],
            images: [GLTFImage(uri: "canvas.png", mimeType: "image/png")],
            accessors: [
                GLTFAccessor(bufferView: 0, componentType: 5126, count: 4, type: "VEC3", min: [0, 0, 0], max: [canvasWidth, canvasHeight, 0]),
                GLTFAccessor(bufferView: 1, componentType: 5126, count: 4, type: "VEC3", min: nil, max: nil),
                GLTFAccessor(bufferView: 2, componentType: 5126, count: 4, type: "VEC2", min: nil, max: nil),
                GLTFAccessor(bufferView: 3, componentType: 5123, count: 6, type: "SCALAR", min: nil, max: nil)
            ],
            bufferViews: [
                GLTFBufferView(buffer: 0, byteOffset: 0, byteLength: positionData.count, target: 34962),
                GLTFBufferView(buffer: 0, byteOffset: positionData.count, byteLength: normalData.count, target: 34962),
                GLTFBufferView(buffer: 0, byteOffset: positionData.count + normalData.count, byteLength: texCoordData.count, target: 34962),
                GLTFBufferView(buffer: 0, byteOffset: positionData.count + normalData.count + texCoordData.count, byteLength: indexData.count, target: 34963)
            ],
            buffers: [GLTFBuffer(byteLength: bufferData.count, uri: "data.bin")]
        )

        return try? JSONEncoder().encode(export)
    }
}