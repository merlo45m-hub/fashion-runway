# AtelierAI

Professional fashion design studio for iOS — native Swift + SwiftUI with hybrid AI architecture.

## Architecture

- **App**: Native iOS (Swift + SwiftUI, iOS 17+)
- **Canvas**: PencilKit + custom Metal renderer (planned)
- **3D**: RealityKit for mannequins (planned)
- **On-device AI**: Foundation Models framework (iOS 18+)
- **Cloud AI**: fal.ai gateway (FLUX Pro Kontext), OpenAI (GPT-Image)
- **Backend**: FastAPI gateway (auth, routing, credits, async jobs)
- **Data**: Supabase (auth, Postgres, storage, RLS)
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
│   │   ├── AI/                 # AI Assistant, on-device + cloud
│   │   ├── TechPacks/          # PDF tech pack export
│   │   └── Shared/             # Models, services, persistence
│   └── Resources/
└── AtelierAITests/

gateway/
├── app/
│   ├── main.py                 # FastAPI entry point
│   ├── config.py               # Pydantic settings
│   ├── routes/
│   │   ├── health.py
│   │   ├── generation.py       # Generation job endpoints
│   │   └── jobs.py             # Job management
│   ├── schemas/
│   │   └── generation.py       # Pydantic models
│   └── services/
│       ├── model_router.py     # Provider selection
│       ├── credit_manager.py   # Credit system
│       ├── fal_provider.py     # fal.ai FLUX Pro Kontext
│       └── openai_provider.py  # OpenAI GPT-Image
├── supabase/
│   └── schema.sql              # Complete schema with RLS
├── tests/
│   ├── test_gateway.py
│   ├── test_providers.py
│   └── conftest.py
├── setup_supabase.py           # Automated Supabase setup
├── requirements.txt
├── pyproject.toml
└── README.md
```

## Development Roadmap

| Phase | Status | Focus |
|-------|--------|-------|
| 1 | ✅ Complete | Design Studio (canvas, layers, croquis, fabrics, tech packs) |
| 2 | ✅ Complete | AI Integration (sketch→render, print generation, recolor, on-device) |
| 3 | 🔄 Planned | Professional Tools (3D mannequins, Metal renderer, StoreKit 2) |

## Implemented Features

### Phase 1: Design Studio
- **Workspace**: Project browser, sidebar navigation, new project creation
- **Canvas**: PencilKit drawing, layer panel (visibility, opacity, blend modes), brush tools
- **Croquis Library**: Categorized templates (standard, plus-size, male, child, maternity, petite, tall)
- **Fabric Library**: 13 categories, 12 pattern types, custom color picker
- **Tech Packs**: Comprehensive PDF export with specs, measurements, BOM, construction notes

### Phase 2: AI Integration
- **Cloud Generation**: Sketch-to-render, print generation, recolor, model preview via fal.ai/OpenAI
- **On-Device AI**: Foundation Models for design suggestions, tech specs, color analysis, fabric recommendations
- **Hybrid Assistant**: Chat interface with both cloud and on-device capabilities
- **Async Jobs**: Background processing with polling, webhooks, credit system
- **Provider Abstraction**: Model router for seamless provider switching

## Getting Started

### iOS App
```bash
open AtelierAI/AtelierAI.xcodeproj
# Requires Xcode 15+, iOS 17+ target
```

### Gateway
```bash
cd gateway
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# Set up Supabase (run once)
python setup_supabase.py \
  --url https://your-project.supabase.co \
  --anon-key your_anon_key \
  --service-role-key your_service_role_key

# Add AI provider keys to .env
# FAL_API_KEY=...
# OPENAI_API_KEY=...

uvicorn app.main:app --reload --port 8000
```

### Running Tests
```bash
# Gateway tests
cd gateway && pytest -v

# iOS tests (in Xcode)
# Product > Test (⌘U)
```

## Configuration

### Required Environment Variables (gateway/.env)
```env
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your_anon_key
SUPABASE_SERVICE_ROLE_KEY=your_service_role_key
FAL_API_KEY=your_fal_ai_key
OPENAI_API_KEY=your_openai_key
JWT_SECRET_KEY=your_jwt_secret
```

### Optional
```env
GATEWAY_HOST=0.0.0.0
GATEWAY_PORT=8000
APP_STORE_SHARED_SECRET=your_shared_secret
APP_BUNDLE_ID=com.atelierai.app
```

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Health check |
| GET | `/ready` | Readiness check |
| POST | `/api/v1/generation/` | Create generation job |
| POST | `/api/v1/generation/{job_id}/cancel` | Cancel job |
| GET | `/api/v1/jobs/{job_id}` | Get job status |
| GET | `/api/v1/jobs/` | List jobs |

### Generation Tasks
- `sketch_to_render` - Transform sketches into photorealistic renders (10 credits)
- `print_generation` - Generate seamless fabric patterns (5 credits)
- `recolor` - Recolor existing designs (3 credits)
- `model_preview` - Generate on-model previews (15 credits)

## Database Schema

Key tables with Row Level Security:
- `profiles` - User profiles
- `user_credits` - Credit balances
- `credit_transactions` - Audit trail
- `generation_jobs` - Async generation jobs
- `design_projects` - Synced from iOS app
- `design_layers` - Project layers
- `fabric_swatches` - Fabric library
- `croquis` - Fashion templates

Storage buckets: project-images, generation-results, fabric-swatches, croquis-thumbnails, tech-packs

## License

Proprietary — All rights reserved.