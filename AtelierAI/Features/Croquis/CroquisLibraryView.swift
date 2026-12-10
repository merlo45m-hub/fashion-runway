import SwiftUI

struct CroquisLibraryView: View {
    @EnvironmentObject var environment: AppEnvironment
    let project: DesignProject
    @State private var selectedCategory: CroquisCategory? = nil
    @State private var searchText = ""

    var filteredCroquis: [Croquis] {
        var croquis = environment.croquisLibrary.allCroquis

        if let category = selectedCategory {
            croquis = croquis.filter { $0.category == category }
        }

        if !searchText.isEmpty {
            croquis = croquis.filter {
                $0.name.localizedCaseInsensitiveContains(searchText) ||
                $0.poseName.localizedCaseInsensitiveContains(searchText)
            }
        }

        return croquis
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                CroquisToolbarView(
                    selectedCategory: $selectedCategory,
                    searchText: $searchText
                )

                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 160), spacing: 16)],
                        spacing: 16
                    ) {
                        ForEach(filteredCroquis) { croquis in
                            CroquisCardView(
                                croquis: croquis,
                                isSelected: project.selectedCroquisID == croquis.id,
                                onSelect: {
                                    selectCroquis(croquis)
                                }
                            )
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Models")
            .searchable(text: $searchText, prompt: "Search croquis...")
        }
    }

    private func selectCroquis(_ croquis: Croquis) {
        guard var updatedProject = environment.currentProject else { return }
        updatedProject.selectedCroquisID = croquis.id
        updatedProject.updatedAt = Date()
        environment.currentProject = updatedProject
    }
}

struct CroquisToolbarView: View {
    @Binding var selectedCategory: CroquisCategory?
    @Binding var searchText: String

    var body: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    CategoryFilterButton(
                        title: "All",
                        isSelected: selectedCategory == nil,
                        action: { selectedCategory = nil }
                    )

                    ForEach(CroquisCategory.allCases) { category in
                        CategoryFilterButton(
                            title: category.rawValue,
                            isSelected: selectedCategory == category,
                            action: { selectedCategory = category }
                        )
                    }
                }
                .padding(.horizontal)
            }

            Divider()
        }
        .background(.regularMaterial)
    }
}

struct CategoryFilterButton: View {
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

struct CroquisCardView: View {
    let croquis: Croquis
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.gray.opacity(0.15))
                        .aspectRatio(3/4, contentMode: .fit)

                    if isSelected {
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.accentColor, lineWidth: 3)
                    }

                    Image(systemName: croquis.category.systemImage)
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 4) {
                    Text(croquis.name)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    Text("\(croquis.gender.rawValue) • \(croquis.bodyType.rawValue)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(croquis.poseName)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}