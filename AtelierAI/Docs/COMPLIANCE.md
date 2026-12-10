# AtelierAI Compliance Documentation

## SOC 2 Type II / ISO 27001 Readiness

### Security (CC6.1-CC6.8)

| Control | Implementation | Status |
|---------|---------------|--------|
| **Access Control** | Local-only auth via iOS Keychain/FaceID. No cloud auth. | ✅ |
| **Encryption at Rest** | SwiftData + FileProtectionCompleteUntilFirstUserAuthentication | ✅ |
| **Encryption in Transit** | N/A (no network calls for core features) | N/A |
| **Key Management** | iOS Secure Enclave for model signing keys | ✅ |
| **Network Segmentation** | No backend services. Optional iCloud/CKContainer only for sync opt-in. | ✅ |
| **Vulnerability Management** | Dependabot + CodeQL in CI. Swift Package audit. | ✅ |
| **Incident Response** | Local crash reporting via MetricKit (opt-in). No external endpoints. | ✅ |

### Availability (CC7.1-CC7.5)

| Control | Implementation | Status |
|---------|---------------|--------|
| **System Monitoring** | MetricKit (opt-in): launch time, memory, CPU, hangs, crashes | ✅ |
| **Capacity Management** | Local storage only. User manages device capacity. | ✅ |
| **Backup/Recovery** | iCloud backup (user-controlled). SwiftData export/import. | ✅ |
| **Disaster Recovery** | Local-only app. No service dependencies. | ✅ |

### Confidentiality (CC8.1)

| Control | Implementation | Status |
|---------|---------------|--------|
| **Data Classification** | All data: User content (designs, projects). No PII collected. | ✅ |
| **Data Retention** | User-controlled. Local SwiftData. Delete anytime. | ✅ |
| **Data Disposal** | Standard iOS app deletion removes all data. | ✅ |

### Privacy (CC9.1-CC9.2)

| Control | Implementation | Status |
|---------|---------------|--------|
| **Collection Notice** | Telemetry opt-in sheet with full disclosure | ✅ |
| **Choice/Consent** | Explicit opt-in required. Default: OFF. | ✅ |
| **Access/Rectification** | Export/import telemetry data. Clear all data button. | ✅ |
| **Minimization** | Only MetricKit standard metrics. No custom PII. | ✅ |

---

## Data Flow Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                      USER DEVICE                             │
│  ┌─────────────────────────────────────────────────────┐    │
│  │                  AtelierAI App                       │    │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  │    │
│  │  │ SwiftData   │  │ Keychain    │  │ MetricKit   │  │    │
│  │  │ (Projects,  │  │ (Model      │  │ (Opt-in     │  │    │
│  │  │  Layers,    │  │  Signing    │  │  Telemetry) │  │    │
│  │  │  Annotations)           │  │  │             │  │    │
│  │  └─────────────┘  └─────────────┘  └─────────────┘  │    │
│  │        │                │                │           │    │
│  │        ▼                ▼                ▼           │    │
│  │  ┌─────────────────────────────────────────────────┐  │    │
│  │  │           Local Filesystem (App Sandbox)        │  │    │
│  │  │  • Design projects (.atelierai)                 │  │    │
│  │  │  • Exported tech packs (PDF, CSV, U3M, GLTF)   │    │
│  │  │  • Model files (.mlpackage, .mlmodelc)          │  │    │
│  │  └─────────────────────────────────────────────────┘  │    │
│  └─────────────────────────────────────────────────────┘    │
│                    │                    │                    │
│         ┌──────────┴──────────┐  ┌──────┴──────────┐        │
│         ▼                     ▼  ▼                 ▼        │
│  ┌─────────────┐      ┌─────────────┐       ┌─────────────┐ │
│  │ iCloud      │      │ Multipeer   │       │ Local       │ │
│  │ (Optional)  │      │ Connectivity│       │ Export/     │ │
│  │ - Sync      │      │ (LAN/BT)    │       │ Import      │ │
│  │ - Backup    │      │ - P2P Sync  │       │ - User Init │ │
│  └─────────────┘      └─────────────┘       └─────────────┘ │
└─────────────────────────────────────────────────────────────┘
```

**No external API calls for core functionality.**
**No third-party analytics.**
**No user tracking.**

---

## Threat Model

| Threat | Likelihood | Impact | Mitigation |
|--------|------------|--------|------------|
| Local data theft | Low | High | FileProtectionComplete, Keychain, Secure Enclave |
| Model tampering | Low | High | RSA-PSS signature verification at load |
| Sync interception | Medium | Medium | MultipeerConnectivity encryption required |
| iCloud credential theft | Low | Medium | Apple-managed, no app access to credentials |
| Supply chain attack | Low | High | CodeQL, Dependabot, signed dependencies |
| Telemetry data leak | Low | Low | Opt-in only, local storage, user export control |

---

## Audit Evidence Checklist

### Documentation
- [ ] System architecture diagram
- [ ] Data flow diagram
- [ ] Threat model
- [ ] Risk assessment
- [ ] Incident response plan
- [ ] Business continuity plan

### Technical Controls
- [ ] Code signing certificates (Apple Developer Program)
- [ ] Provisioning profiles (App Store distribution)
- [ ] Model signing keys (RSA-PSS, stored in Secure Enclave)
- [ ] Dependency vulnerability scanning (CodeQL, Dependabot)
- [ ] CI/CD pipeline with security gates
- [ ] Test coverage reports (>80% target)

### Operational Controls
- [ ] Change management (Git flow, PR reviews, signed commits)
- [ ] Access control (GitHub branch protection, 2FA required)
- [ ] Vulnerability management (weekly Dependabot, monthly CodeQL)
- [ ] Incident response (local crash logs, MetricKit diagnostics)
- [ ] Backup testing (iCloud backup restore verification)

### Privacy Controls
- [ ] Privacy policy (App Store listing)
- [ ] Data processing addendum (N/A - no processing)
- [ ] Consent records (telemetry opt-in stored in UserDefaults)
- [ ] Data subject request process (local delete/export)
- [ ] Data retention schedule (user-controlled)

---

## App Store Compliance

### App Store Review Guidelines

| Guideline | Compliance |
|-----------|------------|
| **2.1 App Completeness** | Full featured fashion design studio |
| **2.3 Accurate Metadata** | Accurate descriptions, screenshots |
| **2.5.1 Software Requirements** | iOS 17+, declared in Info.plist |
| **3.1.1 In-App Purchase** | StoreKit 2 + RevenueCat for subscriptions |
| **3.1.2 Subscriptions** | Auto-renewable, proper UI |
| **3.2.1 Business Model** | Clear pricing, restore purchases |
| **4.1 Design** | Native SwiftUI, follows HIG |
| **5.1.1 Data Collection** | Opt-in telemetry only, no tracking |
| **5.1.2 Data Use** | Local only, user controls |
| **5.1.3 Data Sharing** | No sharing without consent |
| **5.2.1 Intellectual Property** | Original code, licensed dependencies |
| **5.3.1 Gambling** | N/A |
| **5.4.1 VPN** | N/A |

### Privacy Nutrition Labels

| Data Type | Collected | Linked to Identity | Tracking |
|-----------|-----------|-------------------|----------|
| Identifiers | No | No | No |
| Usage Data | Opt-in only | No | No |
| Diagnostics | Opt-in only | No | No |
| User Content | Local only | No | No |
| Purchases | Apple/RevenueCat | Yes (Apple) | No |

---

## Model Signing & Verification

### Key Generation (Offline, One-time)
```bash
# Generate RSA-PSS key pair
openssl genpkey -algorithm RSA-PSS -pkeyopt rsa_keygen_bits:4096 \
  -pkeyopt rsa_pss_keygen_mgf1_md:sha256 \
  -pkeyopt rsa_pss_keygen_saltlen:32 \
  -out model_signing_private.pem

# Extract public key
openssl pkey -in model_signing_private.pem -pubout -out model_signing_public.pem
```

### Signing Models (CI/CD)
```swift
// ModelSigner.swift (build-time tool)
let privateKey = loadPrivateKeyFromSecureEnclave()
let modelData = try Data(contentsOf: modelURL)
let signature = try RSA.PSS.sign(modelData, with: privateKey, hash: .sha256)
try signature.write(to: modelURL.appendingPathExtension("sig"))
```

### Verification (Runtime)
```swift
// ModelVerifier.swift (app runtime)
let publicKey = loadPublicKeyFromBundle()
let modelData = try Data(contentsOf: modelURL)
let signature = try Data(contentsOf: modelURL.appendingPathExtension("sig"))
let isValid = try RSA.PSS.verify(modelData, signature: signature, with: publicKey, hash: .sha256)
guard isValid else { throw ModelError.invalidSignature }
```

---

## CI/CD Security Gates

```yaml
# .github/workflows/ci.yml security gates
jobs:
  security:
    - CodeQL Analysis (Swift)
    - Dependency Audit (swift package audit)
    - Secret Scanning (git-secrets)
    - License Compliance (license-checker)
  test:
    - Unit Tests (>80% coverage)
    - Integration Tests
    - Accessibility Audit (XCUITest + VoiceOver)
  build:
    - Code Signing Verification
    - Entitlements Validation
    - Binary Analysis (otool, codesign -vv)
  deploy:
    - Notarization (macOS) / App Store Connect Validation (iOS)
    - SBOM Generation (cyclonedx)
    - Attestation Signing (cosign/sigstore)
```

---

## Compliance Timeline

| Phase | Target Date | Deliverables |
|-------|-------------|--------------|
| **Phase 5a: Documentation** | Week 1-2 | Policies, procedures, architecture docs |
| **Phase 5b: Technical Controls** | Week 3-4 | Model signing, CI/CD hardening, encryption |
| **Phase 5c: Testing & Evidence** | Week 5-6 | Penetration test, vulnerability scan, audit logs |
| **Phase 5d: Audit Prep** | Week 7-8 | Evidence package, auditor walkthrough |
| **Phase 5e: Certification** | Week 9-12 | SOC 2 Type II / ISO 27001 audit |

---

## Contact

**Security Team**: security@atelierai.app
**Compliance Officer**: compliance@atelierai.app
**Bug Bounty**: https://atelierai.app/security