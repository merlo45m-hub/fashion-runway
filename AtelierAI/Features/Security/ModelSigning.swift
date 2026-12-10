import Foundation
import CryptoKit
import Security
import OSLog

enum ModelSigningError: Error, LocalizedError {
    case keyNotFound
    case signingFailed
    case verificationFailed
    case invalidSignature
    case keyGenerationFailed
    case secureEnclaveUnavailable

    var errorDescription: String? {
        switch self {
        case .keyNotFound: return "Signing key not found in Secure Enclave"
        case .signingFailed: return "Failed to sign model data"
        case .verificationFailed: return "Signature verification failed"
        case .invalidSignature: return "Invalid signature format"
        case .keyGenerationFailed: return "Failed to generate key pair"
        case .secureEnclaveUnavailable: return "Secure Enclave not available"
        }
    }
}

struct ModelSignature: Codable {
    let algorithm: String = "RSA-PSS-SHA256"
    let signature: Data
    let signedAt: Date
    let modelHash: String
    let version: String = "1.0"
}

final class ModelSigner {
    static let shared = ModelSigner()

    private let logger = Logger(subsystem: "com.atelierai.app", category: "ModelSigning")
    private let keyTag = "com.atelierai.modelSigning".data(using: .utf8)!
    private let publicKeyTag = "com.atelierai.modelSigning.public".data(using: .utf8)!

    private init() {}

    // MARK: - Key Management

    func generateKeyPair() throws -> SecKey {
        let accessControl = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            [.privateKeyUsage, .userPresence],
            nil
        )!

        let privateKeyParams: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 4096,
            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrApplicationTag as String: keyTag,
                kSecAttrAccessControl as String: accessControl,
                kSecAttrLabel as String: "AtelierAI Model Signing Key"
            ]
        ]

        var error: Unmanaged<CFError>?
        guard let privateKey = SecKeyCreateRandomKey(privateKeyParams as CFDictionary, &error) else {
            throw ModelSigningError.keyGenerationFailed
        }

        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
            throw ModelSigningError.keyGenerationFailed
        }

        // Store public key reference
        let publicKeyData = SecKeyCopyExternalRepresentation(publicKey, nil!)! as Data
        try publicKeyData.write(to: publicKeyURL())

        logger.info("Generated RSA-PSS 4096 key pair in Secure Enclave")
        return privateKey
    }

    func getPrivateKey() throws -> SecKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: keyTag,
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecReturnRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return try generateKeyPair()
        }

        guard status == errSecSuccess, let key = result else {
            throw ModelSigningError.keyNotFound
        }

        return key as! SecKey
    }

    func getPublicKey() throws -> SecKey {
        let publicKeyData = try Data(contentsOf: publicKeyURL())
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecReturnRef as String: true,
            kSecValueData as String: publicKeyData
        ]

        var result: CFTypeRef?
        let status = SecItemAdd(query as CFDictionary, &result)

        if status == errSecDuplicateItem {
            // Key already exists, fetch it
            let fetchQuery: [String: Any] = [
                kSecClass as String: kSecClassKey,
                kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
                kSecReturnRef as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            let fetchStatus = SecItemCopyMatching(fetchQuery as CFDictionary, &result)
            guard fetchStatus == errSecSuccess, let key = result else {
                throw ModelSigningError.keyNotFound
            }
            return key as! SecKey
        }

        guard status == errSecSuccess, let key = result else {
            throw ModelSigningError.keyNotFound
        }

        return key as! SecKey
    }

    func getPublicKeyData() throws -> Data {
        return try Data(contentsOf: publicKeyURL())
    }

    private func publicKeyURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("model_signing_public.der")
    }

    // MARK: - Signing

    func signModel(at url: URL) throws -> ModelSignature {
        let modelData = try Data(contentsOf: url)
        let modelHash = SHA256.hash(data: modelData).compactMap { String(format: "%02x", $0) }.joined()

        let privateKey = try getPrivateKey()

        var error: Unmanaged<CFError>?
        let algorithm = SecKeyAlgorithm.rsaSignatureMessagePSSSHA256

        guard SecKeyIsAlgorithmSupported(privateKey, .sign, algorithm) else {
            throw ModelSigningError.signingFailed
        }

        guard let signature = SecKeyCreateSignature(
            privateKey,
            algorithm,
            modelData as CFData,
            &error
        ) else {
            throw ModelSigningError.signingFailed
        }

        let signatureData = signature as Data
        let modelSignature = ModelSignature(
            signature: signatureData,
            signedAt: Date(),
            modelHash: modelHash
        )

        let signatureURL = url.appendingPathExtension("sig")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let signatureData_ = try encoder.encode(modelSignature)
        try signatureData_.write(to: signatureURL)

        logger.info("Signed model: \(url.lastPathComponent), hash: \(modelHash.prefix(16))...")
        return modelSignature
    }

    // MARK: - Verification

    func verifyModel(at url: URL) throws -> Bool {
        let modelData = try Data(contentsOf: url)
        let signatureURL = url.appendingPathExtension("sig")

        guard FileManager.default.fileExists(atPath: signatureURL.path) else {
            logger.warning("No signature file found for: \(url.lastPathComponent)")
            return false
        }

        let signatureData = try Data(contentsOf: signatureURL)
        let modelSignature = try JSONDecoder().decode(ModelSignature.self, from: signatureData)

        // Verify model hash
        let currentHash = SHA256.hash(data: modelData).compactMap { String(format: "%02x", $0) }.joined()
        guard currentHash == modelSignature.modelHash else {
            logger.error("Model hash mismatch for: \(url.lastPathComponent)")
            throw ModelSigningError.verificationFailed
        }

        let publicKey = try getPublicKey()
        let algorithm = SecKeyAlgorithm.rsaSignatureMessagePSSSHA256

        guard SecKeyIsAlgorithmSupported(publicKey, .verify, algorithm) else {
            throw ModelSigningError.verificationFailed
        }

        var error: Unmanaged<CFError>?
        let isValid = SecKeyVerifySignature(
            publicKey,
            algorithm,
            modelData as CFData,
            modelSignature.signature as CFData,
            &error
        )

        if !isValid {
            logger.error("Signature verification failed for: \(url.lastPathComponent)")
            throw ModelSigningError.invalidSignature
        }

        logger.info("Verified model: \(url.lastPathComponent), signed: \(modelSignature.signedAt)")
        return true
    }

    // MARK: - Bundle Verification (for bundled models)

    func verifyBundledModel(named name: String, extension ext: String = "mlmodelc") throws -> Bool {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            throw ModelSigningError.keyNotFound
        }

        // Check for signature in bundle
        guard let sigURL = Bundle.main.url(forResource: name, withExtension: "sig") else {
            logger.warning("No signature for bundled model: \(name)")
            return false
        }

        let modelData = try Data(contentsOf: url)
        let signatureData = try Data(contentsOf: sigURL)
        let modelSignature = try JSONDecoder().decode(ModelSignature.self, from: signatureData)

        let currentHash = SHA256.hash(data: modelData).compactMap { String(format: "%02x", $0) }.joined()
        guard currentHash == modelSignature.modelHash else {
            throw ModelSigningError.verificationFailed
        }

        let publicKey = try getPublicKey()
        let algorithm = SecKeyAlgorithm.rsaSignatureMessagePSSSHA256

        var error: Unmanaged<CFError>?
        let isValid = SecKeyVerifySignature(
            publicKey,
            algorithm,
            modelData as CFData,
            modelSignature.signature as CFData,
            &error
        )

        return isValid
    }

    // MARK: - Export Public Key (for CI/CD)

    func exportPublicKeyPEM() throws -> String {
        let publicKeyData = try getPublicKeyData()
        let keyDict: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecValueData as String: publicKeyData,
            kSecReturnRef as String: false
        ]

        var result: CFTypeRef?
        let status = SecItemAdd(keyDict as CFDictionary, &result)

        if status != errSecSuccess && status != errSecDuplicateItem {
            throw ModelSigningError.keyNotFound
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var dataRef: CFTypeRef?
        let fetchStatus = SecItemCopyMatching(query as CFDictionary, &dataRef)
        guard fetchStatus == errSecSuccess, let data = dataRef as? Data else {
            throw ModelSigningError.keyNotFound
        }

        let pem = "-----BEGIN PUBLIC KEY-----\n" +
            data.base64EncodedString(options: .lineLength64Characters) +
            "\n-----END PUBLIC KEY-----"

        return pem
    }
}

// MARK: - Build-Time Signing Tool (CLI)

#if canImport(ArgumentParser)
import ArgumentParser

struct ModelSignCLI: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "modelsign",
        abstract: "Sign Core ML models with RSA-PSS for AtelierAI"
    )

    @Argument(help: "Path to model file (.mlmodelc or .mlpackage)")
    var modelPath: String

    @Option(name: .shortAndLong, help: "Output signature file path")
    var output: String?

    @Flag(name: .shortAndLong, help: "Verify existing signature")
    var verify: Bool = false

    mutating func run() throws {
        let url = URL(fileURLWithPath: modelPath)
        let signer = ModelSigner.shared

        if verify {
            let isValid = try signer.verifyModel(at: url)
            print(isValid ? "✅ Signature valid" : "❌ Signature invalid")
        } else {
            let signature = try signer.signModel(at: url)
            let outputURL = output.map { URL(fileURLWithPath: $0) } ?? url.appendingPathExtension("sig")
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(signature)
            try data.write(to: outputURL)
            print("✅ Signed: \(outputURL.path)")
        }
    }
}
#endif