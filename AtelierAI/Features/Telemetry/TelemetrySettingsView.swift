import SwiftUI
import UniformTypeIdentifiers

struct TelemetrySettingsView: View {
    @StateObject private var telemetry = MetricKitService.shared
    @State private var showingExportSheet = false
    @State private var exportedData: Data?
    @State private var showingClearConfirmation = false
    @State private var showingImportPicker = false

    var body: some View {
        Form {
            Section {
                Toggle("Share Analytics", isOn: $telemetry.isOptedIn)
                    .tint(.accentColor)
            } header: {
                Text("Telemetry")
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("When enabled, AtelierAI collects anonymous performance metrics using Apple's MetricKit framework.")
                    Text("Data includes: app launch time, memory usage, CPU/GPU time, hang rates, crash diagnostics, battery impact, and network usage.")
                    Text("No personal data, design content, or project information is collected. All data stays on your device unless you choose to export it.")
                    Text("You can disable this at any time, which will immediately stop collection and delete all local data.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            if telemetry.isOptedIn {
                Section("Data Management") {
                    HStack {
                        Label("Stored Payloads", systemImage: "chart.bar.doc.horizontal")
                        Spacer()
                        Text("\(telemetry.telemetryData.count)")
                            .foregroundStyle(.secondary)
                    }

                    if let lastSubmission = telemetry.lastSubmissionDate {
                        HStack {
                            Label("Last Export", systemImage: "square.and.arrow.up")
                            Spacer()
                            Text(lastSubmission.formatted(date: .abbreviated, time: .shortened))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        exportedData = telemetry.exportData()
                        showingExportSheet = true
                    } label: {
                        Label("Export Data", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        showingImportPicker = true
                    } label: {
                        Label("Import Data", systemImage: "square.and.arrow.down")
                    }

                    Button(role: .destructive) {
                        showingClearConfirmation = true
                    } label: {
                        Label("Clear All Data", systemImage: "trash")
                    }
                }

                Section("Recent Metrics") {
                    if telemetry.telemetryData.isEmpty {
                        Text("No metrics collected yet. Use the app to generate data.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(telemetry.telemetryData.suffix(10).reversed()) { payload in
                            TelemetryRow(payload: payload)
                        }
                    }
                }
            }
        }
        .navigationTitle("Analytics & Privacy")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showingExportSheet,
            document: ExportedTelemetryDocument(data: exportedData),
            contentType: .json,
            defaultFilename: "atelierai-telemetry-\(Date().ISO8601Format())"
        ) { result in
            if case .success(let url) = result {
                telemetry.lastSubmissionDate = Date()
            }
        }
        .fileImporter(
            isPresented: $showingImportPicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result,
               let url = urls.first,
               let data = try? Data(contentsOf: url) {
                telemetry.importData(data)
            }
        }
        .alert("Clear All Telemetry Data?", isPresented: $showingClearConfirmation) {
            Button("Clear", role: .destructive) {
                telemetry.clearLocalData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently delete all locally stored telemetry data. This cannot be undone.")
        }
    }
}

struct TelemetryRow: View {
    let payload: TelemetryPayload

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: payload.payloadType == .metric ? "chart.line.uptrend.xyaxis" : "exclamationmark.triangle")
                    .foregroundStyle(payload.payloadType == .metric ? .blue : .orange)
                Text(payload.payloadType.rawValue.capitalized)
                    .font(.caption)
                    .fontWeight(.medium)
                Spacer()
                Text(payload.timestamp.formatted(date: .omitted, time: .standard))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let launchTime = payload.launchTime {
                Label("Launch: \(String(format: "%.2f", launchTime))s", systemImage: "timer")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let memory = payload.memoryUsage {
                Label("Memory: \(ByteCountFormatter.string(fromByteCount: Int64(memory), countStyle: .memory))", systemImage: "memorychip")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let hangRate = payload.hangRate {
                Label("Hang Rate: \(String(format: "%.2f%%", hangRate * 100))", systemImage: "hare")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let crashRate = payload.crashRate, crashRate > 0 {
                Label("Crashes: \(Int(crashRate))", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 2)
    }
}

struct ExportedTelemetryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    let data: Data?

    init(data: Data?) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = nil
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let data = data else { throw CocoaError(.fileWriteUnknown) }
        return FileWrapper(regularFileWithContents: data)
    }
}