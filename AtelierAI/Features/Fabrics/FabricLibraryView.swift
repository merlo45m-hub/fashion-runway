import SwiftUI

struct FabricLibraryView: View {
    @EnvironmentObject var environment: AppEnvironment
    let project: DesignProject
    @State private var selectedCategory: FabricCategory? = nil
    @State private var selectedPatternType: PatternType? = nil
    @State private var searchText = ""
    @State private var showingColorPicker = false
    @State private var customColor = Color.black

    var filteredSwatches: [FabricSwatch] {
        var swatches = environment.fabricLibrary.allSwatches

        if let category = selectedCategory {
            swatches = swatches.filter { $0.category == category }
        }

        if let patternType = selectedPatternType {
            swatches = swatches.filter { $0.patternType == patternType }
        }

        if !searchText.isEmpty {
            swatches = swatches.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
            }
        }

        return swatches
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                FabricToolbarView(
                    selectedCategory: $selectedCategory,
                    selectedPatternType: $selectedPatternType,
                    searchText: $searchText,
                    onColorPicker: { showingColorPicker = true }
                )

                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 120), spacing: 12)],
                        spacing: 12
                    ) {
                        ForEach(filteredSwatches) { swatch in
                            FabricSwatchCardView(
                                swatch: swatch,
                                onSelect: {
                                    applyFabric(swatch)
                                }
                            )
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Fabrics")
            .searchable(text: $searchText, prompt: "Search fabrics...")
            .sheet(isPresented: $showingColorPicker) {
                CustomColorPickerView(selectedColor: $customColor) { color in
                    createCustomFabric(color: color)
                }
            }
        }
    }

    private func applyFabric(_ swatch: FabricSwatch) {
        // Apply selected fabric to current canvas layer or selection
        // TODO: Implement fabric application to canvas
    }

    private func createCustomFabric(color: Color) {
        let newSwatch = FabricSwatch(
            name: "Custom \(color.description.capitalized)",
            category: .custom,
            patternType: .solid,
            color: FabricColor(color),
            thumbnailName: "fabric_custom",
            isBuiltIn: false
        )
        environment.fabricLibrary.addCustomSwatch(newSwatch)
    }
}

struct FabricToolbarView: View {
    @Binding var selectedCategory: FabricCategory?
    @Binding var selectedPatternType: PatternType?
    @Binding var searchText: String
    let onColorPicker: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FabricCategoryFilterButton(
                        title: "All",
                        isSelected: selectedCategory == nil,
                        action: { selectedCategory = nil }
                    )

                    ForEach(FabricCategory.allCases) { category in
                        FabricCategoryFilterButton(
                            title: category.rawValue,
                            isSelected: selectedCategory == category,
                            action: { selectedCategory = category }
                        )
                    }
                }
                .padding(.horizontal)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    PatternFilterButton(
                        title: "All",
                        isSelected: selectedPatternType == nil,
                        action: { selectedPatternType = nil }
                    )

                    ForEach(PatternType.allCases) { pattern in
                        PatternFilterButton(
                            title: pattern.rawValue,
                            isSelected: selectedPatternType == pattern,
                            action: { selectedPatternType = pattern }
                        )
                    }
                }
                .padding(.horizontal)
            }

            HStack {
                Spacer()
                Button(action: onColorPicker) {
                    Label("Custom Color", systemImage: "paintpalette")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal)

            Divider()
        }
        .background(.regularMaterial)
    }
}

struct FabricCategoryFilterButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isSelected ? Color.accentColor : Color.gray.opacity(0.2))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct PatternFilterButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor.opacity(0.2) : Color.gray.opacity(0.15))
                .foregroundStyle(isSelected ? .accentColor : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct FabricSwatchCardView: View {
    let swatch: FabricSwatch
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(swatch.color.color)
                        .aspectRatio(1, contentMode: .fit)

                    if swatch.patternType != .solid {
                        Image(systemName: patternIcon(for: swatch.patternType))
                            .font(.system(size: 24))
                            .foregroundStyle(.white.opacity(0.8))
                            .shadow(radius: 2)
                    }

                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                }

                VStack(spacing: 2) {
                    Text(swatch.name)
                        .font(.caption.weight(.medium))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    Text("\(swatch.category.rawValue) • \(swatch.patternType.rawValue)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    func patternIcon(for pattern: PatternType) -> String {
        switch pattern {
        case .stripe: return "line.3.horizontal"
        case .plaid: return "square.grid.3x3"
        case .floral: return "flower"
        case .geometric: return "triangle"
        case .polkaDot: return "circle.grid.3x3"
        case .houndstooth: return "checkerboard.rectangle"
        case .herringbone: return "chevron.left.chevron.right"
        case .paisley: return "leaf"
        case .abstract: return "paintbrush"
        case .animal: return "pawprint"
        case .custom: return "paintbrush.pointed"
        default: return "square"
        }
    }
}

struct CustomColorPickerView: View {
    @Binding var selectedColor: Color
    let onConfirm: (Color) -> Void
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Create Custom Solid Fabric")
                    .font(.headline)

                ColorPicker("Select Color", selection: $selectedColor, supportsOpacity: false)
                    .labelsHidden()
                    .frame(height: 100)

                Button(action: {
                    onConfirm(selectedColor)
                    dismiss()
                }) {
                    Text("Add to Library")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)

                Spacer()
            }
            .padding()
            .navigationTitle("Custom Color")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}