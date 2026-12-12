import Foundation
import OSLog
import Combine
import CommonCrypto
import CoreML

@MainActor
public final class CoreMLModelDownloader: ObservableObject {
    public static let shared = CoreMLModelDownloader()

    private let logger = Logger(subsystem: "com.atelierai", category: "ModelDownloader")
    private let session = URLSession(configuration: .default)

    @Published public private(set) var downloads: [CoreMLGenerationService.ModelType: DownloadState] = [:]
    @Published public private(set) var totalProgress: Float = 0

    public struct DownloadState: Sendable {
        public let modelType: CoreMLGenerationService.ModelType
        public var progress: Float
        public var status: Status
        public var bytesDownloaded: Int64
        public var totalBytes: Int64
        public var error: Error?
        public var resumeData: Data?

        public enum Status: Sendable {
            case notStarted
            case downloading
            case paused
            case completed
            case failed
            case verifying
        }
    }

    private var downloadTasks: [CoreMLGenerationService.ModelType: URLSessionDownloadTask] = [:]

    private init() {}

    // MARK: - Public API

    public func downloadModel(_ type: CoreMLGenerationService.ModelType) async throws {
        guard downloads[type]?.status != .downloading else { return }

        let destinationURL = coreMLModelURL(for: type)
        let downloadURL = modelDownloadURL(for: type)

        // Create directory if needed
        try FileManager.default.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        var state = DownloadState(
            modelType: type,
            progress: 0,
            status: .downloading,
            bytesDownloaded: 0,
            totalBytes: 0,
            error: nil
        )
        downloads[type] = state
        updateTotalProgress()

        do {
            let (tempURL, _) = try await session.download(from: downloadURL)
            state.status = .verifying
            state.progress = 0.95
            downloads[type] = state
            updateTotalProgress()

            // Verify download (checksum)
            try await verifyDownload(at: tempURL, for: type)

            // Move to final location
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: tempURL, to: destinationURL)

            state.status = .completed
            state.progress = 1.0
            state.bytesDownloaded = state.totalBytes
            downloads[type] = state
            updateTotalProgress()

            logger.info("Downloaded model: \(type.displayName) to \(destinationURL.path)")

        } catch {
            state.status = .failed
            state.error = error
            downloads[type] = state
            updateTotalProgress()
            logger.error("Failed to download \(type.displayName): \(error)")
            throw error
        }
    }

    public func pauseDownload(_ type: CoreMLGenerationService.ModelType) {
        guard let task = downloadTasks[type] else { return }
        task.cancel { [weak self] resumeData in
            Task { @MainActor in
                self?.handlePause(type: type, resumeData: resumeData)
            }
        }
    }

    public func resumeDownload(_ type: CoreMLGenerationService.ModelType) async throws {
        guard let state = downloads[type],
              state.status == .paused,
              let resumeData = state.resumeData else {
            throw DownloadError.noResumeData
        }

        var newState = state
        newState.status = .downloading
        downloads[type] = newState
        updateTotalProgress()

        let task = session.downloadTask(withResumeData: resumeData)
        downloadTasks[type] = task
        task.resume()

        // Monitor progress via delegate (would need URLSessionDownloadDelegate implementation)
        // For now, using async/await approach above
    }

    public func cancelDownload(_ type: CoreMLGenerationService.ModelType) {
        downloadTasks[type]?.cancel()
        downloadTasks[type] = nil
        downloads[type] = nil
        updateTotalProgress()
    }

    public func deleteModel(_ type: CoreMLGenerationService.ModelType) throws {
        let url = coreMLModelURL(for: type)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
            downloads[type] = nil
            updateTotalProgress()
            logger.info("Deleted model: \(type.displayName)")
        }
    }

    public func getDownloadState(_ type: CoreMLGenerationService.ModelType) -> DownloadState? {
        downloads[type]
    }

    // MARK: - Private Helpers

    private func coreMLModelURL(for type: CoreMLGenerationService.ModelType) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("Models/\(type.modelFileName)", isDirectory: true)
    }

    private func modelDownloadURL(for type: CoreMLGenerationService.ModelType) -> URL {
        // These would be actual URLs to Core ML converted models
        // For production, host on your own CDN or use Hugging Face Hub with Core ML conversion
        let baseURL = "https://models.atelierai.com/coreml"
        return URL(string: "\(baseURL)/\(type.modelFileName).zip")!
    }

    private func verifyDownload(at url: URL, for type: CoreMLGenerationService.ModelType) async throws {
        // Verify file size
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = attrs[.size] as? Int64 ?? 0

        let expectedMinSize = Int64(type.estimatedSizeGB * 1_000_000_000 * 0.8) // 80% of expected
        guard fileSize >= expectedMinSize else {
            throw DownloadError.corruptedDownload("File too small: \(fileSize) bytes")
        }

        // Verify SHA256 checksum (would compare against known good hash)
        // let checksum = try await computeSHA256(url)
        // guard checksum == expectedChecksum(for: type) else { throw DownloadError.checksumMismatch }

        // Verify it's a valid ML package
        let config = MLModelConfiguration()
        config.computeUnits = .cpuOnly // Quick verification
        _ = try MLModel(contentsOf: url, configuration: config)
    }

    private func handlePause(type: CoreMLGenerationService.ModelType, resumeData: Data?) {
        var state = downloads[type] ?? DownloadState(
            modelType: type, progress: 0, status: .paused,
            bytesDownloaded: 0, totalBytes: 0, error: nil
        )
        state.status = .paused
        state.resumeData = resumeData
        downloads[type] = state
        downloadTasks[type] = nil
        updateTotalProgress()
    }

    private func updateTotalProgress() {
        let states = Array(downloads.values)
        guard !states.isEmpty else {
            totalProgress = 0
            return
        }
        totalProgress = states.map { $0.progress }.reduce(0, +) / Float(states.count)
    }

    private func computeSHA256(_ url: URL) async throws -> String {
        let data = try Data(contentsOf: url)
        var hash = [UInt8](repeating: 0, count: 32)
        data.withUnsafeBytes {
            _ = CC_SHA256($0.baseAddress, CC_LONG(data.count), &hash)
        }
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    enum DownloadError: Error, LocalizedError {
        case noResumeData
        case corruptedDownload(String)
        case checksumMismatch
        case invalidURL

        var errorDescription: String? {
            switch self {
            case .noResumeData: return "No resume data available"
            case .corruptedDownload(let msg): return "Corrupted download: \(msg)"
            case .checksumMismatch: return "Checksum verification failed"
            case .invalidURL: return "Invalid download URL"
            }
        }
    }
}