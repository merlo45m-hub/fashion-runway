import Foundation

// MARK: - Performance Budget Configuration

public struct PerformanceBudget: Codable, Sendable {
    public let frameTimeBudget: FrameTimeBudget
    public let launchTimeBudget: LaunchTimeBudget
    public let binarySizeBudget: BinarySizeBudget
    public let memoryBudget: MemoryBudget
    public let cpuBudget: CPUBudget
    public let gpuBudget: GPUBudget
    public let networkBudget: NetworkBudget
    public let storageBudget: StorageBudget

    public static let `default` = PerformanceBudget(
        frameTimeBudget: FrameTimeBudget(
            targetFPS: 120,
            maxFrameTimeMs: 8.33,
            p99FrameTimeMs: 10.0,
            maxFrameDropsPerSecond: 2
        ),
        launchTimeBudget: LaunchTimeBudget(
            coldLaunchMs: 2000,
            warmLaunchMs: 500,
            timeToInteractiveMs: 1500
        ),
        binarySizeBudget: BinarySizeBudget(
            maxAppBinaryMB: 100,
            maxTotalBundleMB: 500,
            maxFrameworkMB: 50
        ),
        memoryBudget: MemoryBudget(
            maxResidentMB: 500,
            maxPeakMB: 800,
            maxLeakedMB: 10
        ),
        cpuBudget: CPUBudget(
            maxAveragePercent: 80,
            maxPeakPercent: 95,
            maxBackgroundPercent: 10
        ),
        gpuBudget: GPUBudget(
            maxAveragePercent: 90,
            maxPeakPercent: 100,
            maxFrameTimeMs: 8.33
        ),
        networkBudget: NetworkBudget(
            maxSyncPayloadKB: 1024,
            maxLatencyMs: 500,
            maxRetries: 3
        ),
        storageBudget: StorageBudget(
            maxProjectSizeMB: 100,
            maxCacheSizeMB: 500,
            maxTempSizeMB: 100
        )
    )

    public init(
        frameTimeBudget: FrameTimeBudget,
        launchTimeBudget: LaunchTimeBudget,
        binarySizeBudget: BinarySizeBudget,
        memoryBudget: MemoryBudget,
        cpuBudget: CPUBudget,
        gpuBudget: GPUBudget,
        networkBudget: NetworkBudget,
        storageBudget: StorageBudget
    ) {
        self.frameTimeBudget = frameTimeBudget
        self.launchTimeBudget = launchTimeBudget
        self.binarySizeBudget = binarySizeBudget
        self.memoryBudget = memoryBudget
        self.cpuBudget = cpuBudget
        self.gpuBudget = gpuBudget
        self.networkBudget = networkBudget
        self.storageBudget = storageBudget
    }
}

public struct FrameTimeBudget: Codable, Sendable {
    public let targetFPS: Int
    public let maxFrameTimeMs: Double
    public let p99FrameTimeMs: Double
    public let maxFrameDropsPerSecond: Int

    public var frameTimeBudgetNs: UInt64 {
        UInt64(maxFrameTimeMs * 1_000_000)
    }
}

public struct LaunchTimeBudget: Codable, Sendable {
    public let coldLaunchMs: Int
    public let warmLaunchMs: Int
    public let timeToInteractiveMs: Int
}

public struct BinarySizeBudget: Codable, Sendable {
    public let maxAppBinaryMB: Int
    public let maxTotalBundleMB: Int
    public let maxFrameworkMB: Int
}

public struct MemoryBudget: Codable, Sendable {
    public let maxResidentMB: Int
    public let maxPeakMB: Int
    public let maxLeakedMB: Int
}

public struct CPUBudget: Codable, Sendable {
    public let maxAveragePercent: Int
    public let maxPeakPercent: Int
    public let maxBackgroundPercent: Int
}

public struct GPUBudget: Codable, Sendable {
    public let maxAveragePercent: Int
    public let maxPeakPercent: Int
    public let maxFrameTimeMs: Double
}

public struct NetworkBudget: Codable, Sendable {
    public let maxSyncPayloadKB: Int
    public let maxLatencyMs: Int
    public let maxRetries: Int
}

public struct StorageBudget: Codable, Sendable {
    public let maxProjectSizeMB: Int
    public let maxCacheSizeMB: Int
    public let maxTempSizeMB: Int
}

// MARK: - Performance Report

public struct PerformanceReport: Codable, Sendable {
    public let timestamp: Date
    public let gitCommit: String
    public let gitBranch: String
    public let deviceModel: String
    public let osVersion: String
    public let results: [PerformanceMetric]

    public var passed: Bool {
        results.allSatisfy { $0.passed }
    }

    public var failedMetrics: [PerformanceMetric] {
        results.filter { !$0.passed }
    }
}

public struct PerformanceMetric: Codable, Sendable, Identifiable {
    public let id = UUID()
    public let name: String
    public let category: Category
    public let value: Double
    public let unit: String
    public let budget: Double
    public let passed: Bool
    public let severity: Severity
    public let details: String?

    public enum Category: String, Codable, Sendable {
        case rendering = "rendering"
        case launch = "launch"
        case memory = "memory"
        case cpu = "cpu"
        case gpu = "gpu"
        case network = "network"
        case storage = "storage"
        case binary = "binary"
    }

    public enum Severity: String, Codable, Sendable {
        case info = "info"
        case warning = "warning"
        case error = "error"
        case critical = "critical"
    }
}

// MARK: - Budget Validator

public final class PerformanceBudgetValidator {
    private let budget: PerformanceBudget
    private let logger = Logger(subsystem: "com.atelierai", category: "PerfBudget")

    public init(budget: PerformanceBudget = .default) {
        self.budget = budget
    }

    public func validate(_ report: PerformanceReport) -> ValidationResult {
        var violations: [BudgetViolation] = []

        for metric in report.results {
            if !metric.passed {
                let violation = BudgetViolation(
                    metric: metric,
                    budgetValue: budgetValue(for: metric),
                    exceededBy: metric.value - budgetValue(for: metric)
                )
                violations.append(violation)
            }
        }

        return ValidationResult(
            passed: violations.isEmpty,
            violations: violations,
            summary: generateSummary(violations)
        )
    }

    private func budgetValue(for metric: PerformanceMetric) -> Double {
        switch metric.category {
        case .rendering:
            return budget.frameTimeBudget.maxFrameTimeMs
        case .launch:
            return Double(budget.launchTimeBudget.coldLaunchMs)
        case .memory:
            return Double(budget.memoryBudget.maxResidentMB)
        case .cpu:
            return Double(budget.cpuBudget.maxAveragePercent)
        case .gpu:
            return Double(budget.gpuBudget.maxAveragePercent)
        case .network:
            return Double(budget.networkBudget.maxSyncPayloadKB)
        case .storage:
            return Double(budget.storageBudget.maxProjectSizeMB)
        case .binary:
            return Double(budget.binarySizeBudget.maxAppBinaryMB)
        }
    }

    private func generateSummary(_ violations: [BudgetViolation]) -> String {
        if violations.isEmpty {
            return "✅ All performance budgets passed"
        }

        var summary = "❌ \(violations.count) budget violation(s):\n"
        for violation in violations {
            summary += "  - \(violation.metric.name): \(violation.metric.value)\(violation.metric.unit) (budget: \(violation.budgetValue)\(violation.metric.unit), exceeded by \(violation.exceededBy)\(violation.metric.unit))\n"
        }
        return summary
    }
}

public struct BudgetViolation: Codable, Sendable {
    public let metric: PerformanceMetric
    public let budgetValue: Double
    public let exceededBy: Double
}

public struct ValidationResult: Codable, Sendable {
    public let passed: Bool
    public let violations: [BudgetViolation]
    public let summary: String
}

// MARK: - CI Integration

extension PerformanceBudgetValidator {
    public func generateCIOutput(_ result: ValidationResult) -> String {
        var output = ""

        if result.passed {
            output += "✅ Performance budgets: PASSED\n"
        } else {
            output += "❌ Performance budgets: FAILED\n"
        }

        output += result.summary

        // GitHub Actions annotations
        for violation in result.violations {
            let severity = violation.metric.severity.rawValue
            let file = "PerformanceTests.swift"
            let line = 1 // Would be actual line in real implementation

            output += "::\(severity) file=\(file),line=\(line)::\(violation.metric.name): \(violation.metric.value)\(violation.metric.unit) exceeds budget of \(violation.budgetValue)\(violation.metric.unit)\n"
        }

        return output
    }
}

import OSLog