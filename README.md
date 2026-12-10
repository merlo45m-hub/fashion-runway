# AtelierAI

Professional fashion design studio for iOS — native Swift + SwiftUI with hybrid AI architecture.

## Architecture

- **App**: Native iOS (Swift + SwiftUI, iOS 17+)
- **Canvas**: PencilKit + custom Metal renderer
- **3D**: RealityKit for mannequins
- **On-device AI**: Foundation Models, Core ML
- **Cloud AI**: fal.ai gateway (GPT-Image, FLUX, Firefly)
- **Backend**: FastAPI gateway (auth, routing, credits, jobs)
- **Data**: Supabase (auth, Postgres, storage)
- **Payments**: StoreKit 2

## Project Structure

```
AtelierAI/
├── AtelierAI/
│   ├── App/
│   ├── Features/
│   │   ├── Workspace/
│   │   ├── Canvas/
│   │   ├── Croquis/
│   │   ├── Fabrics/
│   │   ├── AI/
│   │   ├── TechPacks/
│   │   └── Shared/
│   └── Resources/
└── AtelierAITests/

gateway/
├── app/
│   ├── main.py
│   ├── config.py
│   ├── routes/
│   ├── services/
│   └── schemas/
├── requirements.txt
└── .env.example
```

## Development Roadmap

| Phase | Focus |
|-------|-------|
| 1 | Design Studio (canvas, layers, croquis, fabrics, repeat tools) |
| 2 | AI Integration (sketch→render, print generation, recolor) |
| 3 | Professional Tools (3D, tech packs, print-ready export) |

## Getting Started

### iOS App
```bash
open AtelierAI/AtelierAI.xcodeproj
```

### Gateway
```bash
cd gateway
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
uvicorn app.main:app --reload --port 8000
```

## License

Proprietary — All rights reserved.