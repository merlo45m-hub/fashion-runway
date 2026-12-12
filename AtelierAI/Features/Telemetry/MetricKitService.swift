import Foundation
import MetricKit
import OSLog
import SwiftUI

@MainActor
final class MetricKitService: NSObject, ObservableObject {
    static let shared = MetricKitService()

    @Published var isOptedIn: Bool = false {
        didSet {
            UserDefaults.standard.set(isOptedIn, forKey: "telemetry_opted_in")
            if isOptedIn {
                subscribe()
            } else {
                unsubscribe()
                clearLocalData()
            }
        }
    }

    @Published var telemetryData: [TelemetryPayload] = []
    @Published var lastSubmissionDate: Date?

    private let logger = Logger(subsystem: "com.atelierai.app", category: "MetricKit")
    private let maxPayloads = 100

    private override init() {
        self.isOptedIn = UserDefaults.standard.bool(forKey: "telemetry_opted_in")
        loadLocalData()
        if isOptedIn {
            subscribe()
        }
    }

    func subscribe() {
        MXMetricManager.shared.add(self)
        logger.info("Subscribed to MetricKit")
    }

    func unsubscribe() {
        MXMetricManager.shared.remove(self)
        logger.info("Unsubscribed from MetricKit")
    }

    func clearLocalData() {
        telemetryData.removeAll()
        lastSubmissionDate = nil
        UserDefaults.standard.removeObject(forKey: "telemetry_payloads")
        UserDefaults.standard.removeObject(forKey: "telemetry_last_submission")
        logger.info("Cleared local telemetry data")
    }

    func exportData() -> Data? {
        let export = TelemetryExport(
            exportedAt: Date(),
            payloads: telemetryData,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown",
            buildNumber: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown",
            deviceModel: UIDevice.current.model,
            systemVersion: UIDevice.current.systemVersion
        )
        return try? JSONEncoder().encode(export)
    }

    func importData(_ data: Data) {
        guard let export = try? JSONDecoder().decode(TelemetryExport.self, from: data) else { return }
        telemetryData = export.payloads
        saveLocalData()
    }

    private func loadLocalData() {
        if let data = UserDefaults.standard.data(forKey: "telemetry_payloads"),
           let payloads = try? JSONDecoder().decode([TelemetryPayload].self, from: data) {
            telemetryData = payloads
        }
        if let date = UserDefaults.standard.object(forKey: "telemetry_last_submission") as? Date {
            lastSubmissionDate = date
        }
    }

    private func saveLocalData() {
        if let data = try? JSONEncoder().encode(telemetryData) {
            UserDefaults.standard.set(data, forKey: "telemetry_payloads")
        }
        if let date = lastSubmissionDate {
            UserDefaults.standard.set(date, forKey: "telemetry_last_submission")
        }
    }
}

extension MetricKitService: MXMetricManagerSubscriber {
    nonisolated func didReceive(_ payloads: [MXMetricPayload]) {
        Task { @MainActor in
            for payload in payloads {
                let telemetry = TelemetryPayload(from: payload)
                telemetryData.append(telemetry)

                if telemetryData.count > maxPayloads {
                    telemetryData.removeFirst(telemetryData.count - maxPayloads)
                }

                saveLocalData()
            }
            logger.info("Received \(payloads.count) metric payloads")
        }
    }

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        Task { @MainActor in
            for payload in payloads {
                let telemetry = TelemetryPayload(from: payload)
                telemetryData.append(telemetry)

                if telemetryData.count > maxPayloads {
                    telemetryData.removeFirst(telemetryData.count - maxPayloads)
                }

                saveLocalData()
            }
            logger.info("Received \(payloads.count) diagnostic payloads")
        }
    }
}

struct TelemetryPayload: Codable, Identifiable {
    let id = UUID()
    let timestamp: Date
    let payloadType: PayloadType
    let cpuTime: TimeInterval?
    let gpuTime: TimeInterval?
    let memoryUsage: UInt64?
    let diskWrites: UInt64?
    let diskReads: UInt64?
    let cellularUpload: UInt64?
    let cellularDownload: UInt64?
    let wifiUpload: UInt64?
    let wifiDownload: UInt64?
    let launchTime: TimeInterval?
    let hangRate: Double?
    let crashRate: Double?
    let batteryDrain: Double?
    let thermalState: Int?
    let customMetrics: [String: Double]

    enum PayloadType: String, Codable {
        case metric = "metric"
        case diagnostic = "diagnostic"
    }

    init(from payload: MXMetricPayload) {
        self.timestamp = payload.timeStampBegin
        self.payloadType = .metric

        self.cpuTime = payload.cpuMetric?.cumulativeCPUTime?.doubleValue
        self.gpuTime = payload.gpuMetric?.cumulativeGPUTime?.doubleValue

        if let memory = payload.memoryMetric?.peakMemoryUsage {
            self.memoryUsage = memory.uint64Value
        } else {
            self.memoryUsage = nil
        }

        self.diskWrites = payload.diskIOMetric?.cumulativeLogicalWrites?.uint64Value
        self.diskReads = payload.diskIOMetric?.cumulativeLogicalReads?.uint64Value

        self.cellularUpload = payload.cellularConditionMetric?.cumulativeUpload?.uint64Value
        self.cellularDownload = payload.cellularConditionMetric?.cumulativeDownload?.uint64Value
        self.wifiUpload = payload.wifiConditionMetric?.cumulativeUpload?.uint64Value
        self.wifiDownload = payload.wifiConditionMetric?.cumulativeDownload?.uint64Value

        self.launchTime = payload.applicationLaunchMetric?.applicationLaunchTime?.doubleValue
        self.hangRate = payload.applicationResponsivenessMetric?.cumulativeHangRate?.doubleValue
        self.crashRate = nil
        self.batteryDrain = nil
        self.thermalState = nil

        var custom: [String: Double] = [:]
        if let customMetrics = payload.customMetrics {
            for (key, value) in customMetrics {
                custom[key] = value.doubleValue
            }
        }
        self.customMetrics = custom
    }

    init(from payload: MXDiagnosticPayload) {
        self.timestamp = payload.timeStampBegin
        self.payloadType = .diagnostic

        self.cpuTime = nil
        self.gpuTime = nil
        self.memoryUsage = nil
        self.diskWrites = nil
        self.diskReads = nil
        self.cellularUpload = nil
        self.cellularDownload = nil
        self.wifiUpload = nil
        self.wifiDownload = nil

        self.launchTime = nil
        self.hangRate = nil

        if let crashDiagnostics = payload.crashDiagnostics {
            self.crashRate = Double(crashDiagnostics.count)
        } else {
            self.crashRate = 0
        }

        self.batteryDrain = nil
        self.thermalState = nil
        self.customMetrics = [:]
    }
}

struct TelemetryExport: Codable {
    let exportedAt: Date
    let payloads: [TelemetryPayload]
    let appVersion: String
    let buildNumber: String
    let deviceModel: String
    let systemVersion: String
}