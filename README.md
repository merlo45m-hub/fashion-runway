# AtelierAI

Professional fashion design studio for iOS — native Swift + SwiftUI with fully local AI architecture.

## Architecture

- **App**: Native iOS (Swift + SwiftUI, iOS 17+)
- **Canvas**: PencilKit + custom Metal renderer (planned)
- **3D**: RealityKit for mannequins (planned)
- **On-device AI**: Foundation Models framework (iOS 18+) + Core ML (Stable Diffusion, etc.)
- **Data**: SwiftData (local-only, no cloud dependencies)
- **Payments**: StoreKit 2 (planned)

## Project Structure

```
AtelierAI/
├── AtelierAI/
│   ├── App/
│   │   ├── AtelierAIApp.swift
│   │   ├── AppEnvironment.swift
│   │   └── Info.plist
│   ├── Features/
│   │   ├── Workspace/          # Project management, navigation
│   │   ├── Canvas/             # PencilKit drawing, layers, blend modes
│   │   ├── Croquis/            # Fashion template library
│   │   ├── Fabrics/            # Fabric swatch library with patterns
│   │   ├── AI/                 # Local AI Assistant (Foundation Models + Core ML)
│   │   ├── TechPacks/          # PDF tech pack export
│   │   └── Shared/             # Models, services, SwiftData persistence
│   └── Resources/
└── AtelierAITests/
```

## Development Roadmap

| Phase | Status | Focus |
|-------|--------|-------|
| 1 | ✅ Complete | Design Studio (canvas, layers, croquis, fabrics, tech packs) |
| 2 | ✅ Complete | Local AI Integration (sketch→render, print generation, recolor, on-device) |
| 3 | 🔄 Planned | Professional Tools (3D mannequins, Metal renderer, StoreKit 2) |

## Implemented Features

### Phase 1: Design Studio
- **Workspace**: Project browser, sidebar navigation, new project creation
- **Canvas**: PencilKit drawing, layer panel (visibility, opacity, 18 blend modes), brush tools
- **Croquis Library**: Categorized templates (standard, plus-size, male, child, maternity, petite, tall)
- **Fabric Library**: 13 categories, 12 pattern types, custom color picker
- **Tech Packs**: Comprehensive PDF export with specs, measurements, BOM, construction notes

### Phase 2: Local AI Integration
- **Core ML Generation**: Sketch-to-render, print generation, recolor, model preview via local Stable Diffusion models
- **On-Device LLM**: Foundation Models for design suggestions, tech specs, color analysis, fabric recommendations
- **Hybrid Assistant**: Chat interface with both Core ML image gen and Foundation Models text
- **Model Manager**: Load/unload Core ML models, quantization settings, storage management
- **Fine-tuning Pipeline**: LoRA adapter training for custom design aesthetics

## Getting Started

### iOS App
```bash
open AtelierAI/AtelierAI.xcodeproj
# Requires Xcode 15+, iOS 17+ target
# For AI features: iOS 18+ (Foundation Models), Core ML models in app bundle
```

### Core ML Models
Add the following `.mlmodelc` files to your Xcode project bundle:
- `StableDiffusion_SketchToRender.mlmodelc`
- `StableDiffusion_PrintGeneration.mlmodelc`
- `StableDiffusion_Recolor.mlmodelc`
- `StableDiffusion_ModelPreview.mlmodelc`

Models should accept:
- Input: `image` (CVPixelBuffer 512x512), `prompt` (String), `prompt_embedding` (MLMultiArray 768)
- Output: `output` or `generated_image` (MLMultiArray 3x512x512 or 4x512x512)

## Running Tests
```bash
# iOS tests (in Xcode)
# Product > Test (⌘U)
```

## Configuration

No cloud configuration needed — fully local!

For model optimization, see **Model Manager** in the AI Assistant (sparkles menu → Model Manager).

## Privacy & Data

- **100% Local**: No data leaves your device
- **No Accounts**: No authentication, no cloud sync
- **SwiftData**: Encrypted local storage on device
- **Core ML**: On-device inference only

## License

Proprietary — All rights reserved.