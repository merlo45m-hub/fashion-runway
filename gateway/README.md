# AtelierAI Gateway

FastAPI gateway for AtelierAI fashion design studio — handles AI generation, credits, and Supabase sync.

## Quick Start

### Prerequisites

- Python 3.11+
- Supabase project (create at [supabase.com](https://supabase.com))
- fal.ai API key (for Flux Pro Kontext)
- OpenAI API key (for GPT-Image)

### Installation

```bash
cd gateway
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

### Supabase Setup

1. Create a new Supabase project at https://supabase.com
2. Go to Settings → API to get your keys:
   - Project URL
   - Anon/Public key
   - Service Role key (keep secret!)
3. Run the setup script:

```bash
python setup_supabase.py \
  --url https://your-project.supabase.co \
  --anon-key your_anon_key \
  --service-role-key your_service_role_key
```

This will:
- Run the database schema (tables, RLS policies, indexes)
- Create storage buckets
- Generate `.env` file from template

### Configuration

Edit `.env` and add your AI provider keys:

```env
FAL_API_KEY=your_fal_ai_key
OPENAI_API_KEY=your_openai_key
```

### Running

```bash
uvicorn app.main:app --reload --port 8000
```

The API will be available at `http://localhost:8000`

- Health check: `GET /health`
- API docs: `http://localhost:8000/docs`

## API Endpoints

### Generation

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/v1/generation/` | Create generation job |
| POST | `/api/v1/generation/{job_id}/cancel` | Cancel job |
| GET | `/api/v1/jobs/{job_id}` | Get job status |
| GET | `/api/v1/jobs/` | List jobs |

### Generation Tasks

- `sketch_to_render` - Transform sketches into photorealistic renders
- `print_generation` - Generate seamless fabric patterns
- `recolor` - Recolor existing designs
- `model_preview` - Generate on-model previews

### Authentication

Include Supabase JWT in Authorization header:

```
Authorization: Bearer <supabase_jwt>
```

## Project Structure

```
gateway/
├── app/
│   ├── main.py              # FastAPI app entry
│   ├── config.py            # Pydantic settings
│   ├── routes/
│   │   ├── health.py        # Health checks
│   │   ├── generation.py    # Generation endpoints
│   │   └── jobs.py          # Job management
│   ├── schemas/
│   │   └── generation.py    # Pydantic models
│   └── services/
│       ├── model_router.py  # Provider selection
│       ├── credit_manager.py # Credit system
│       ├── fal_provider.py  # fal.ai integration
│       └── openai_provider.py # OpenAI integration
├── supabase/
│   └── schema.sql           # Database schema
├── tests/
│   └── test_gateway.py      # Unit tests
├── setup_supabase.py        # Setup script
├── requirements.txt
└── .env.example
```

## Database Schema

Key tables:
- `profiles` - User profiles (extends auth.users)
- `user_credits` - Credit balances
- `credit_transactions` - Audit trail
- `generation_jobs` - Async generation jobs
- `design_projects` - Synced from iOS app
- `design_layers` - Project layers
- `fabric_swatches` - Fabric library
- `croquis` - Fashion templates

All tables have Row Level Security (RLS) enabled.

## Development

### Run Tests

```bash
pytest -v
```

### Lint

```bash
ruff check .
black --check .
mypy app/
```

## Deployment

### Environment Variables

Required:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `FAL_API_KEY`
- `OPENAI_API_KEY`
- `JWT_SECRET_KEY`

Optional:
- `GATEWAY_HOST` (default: 0.0.0.0)
- `GATEWAY_PORT` (default: 8000)
- `APP_STORE_SHARED_SECRET` (for StoreKit 2)
- `APP_BUNDLE_ID` (default: com.atelierai.app)

### Docker

```dockerfile
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

## License

Proprietary — All rights reserved.