#!/usr/bin/env python3
"""
Supabase Setup Script for AtelierAI Gateway

This script helps set up the Supabase project for the AtelierAI gateway.
Run this after creating a Supabase project at https://supabase.com

Usage:
    python setup_supabase.py --url YOUR_SUPABASE_URL --key YOUR_SERVICE_ROLE_KEY
"""

import argparse
import os
import sys
from pathlib import Path

try:
    from supabase import create_client
except ImportError:
    print("Installing supabase...")
    import subprocess
    subprocess.check_call([sys.executable, "-m", "pip", "install", "supabase"])
    from supabase import create_client


def run_schema(supabase_url: str, service_role_key: str) -> bool:
    """Run the schema SQL against the Supabase database."""
    schema_path = Path(__file__).parent / "supabase" / "schema.sql"

    if not schema_path.exists():
        print(f"Schema file not found at {schema_path}")
        return False

    with open(schema_path, "r") as f:
        schema_sql = f.read()

    # Split into individual statements
    statements = [stmt.strip() for stmt in schema_sql.split(";") if stmt.strip()]

    supabase = create_client(supabase_url, service_role_key)

    print("Running schema migrations...")
    for i, stmt in enumerate(statements):
        if not stmt or stmt.startswith("--"):
            continue

        try:
            # Use rpc to execute raw SQL
            result = supabase.rpc("exec_sql", {"sql": stmt}).execute()
            print(f"  ✓ Statement {i+1}/{len(statements)}")
        except Exception as e:
            # Some statements might fail if they already exist (IF NOT EXISTS)
            # or if they're not compatible with RPC
            error_msg = str(e)
            if "already exists" in error_msg.lower() or "duplicate" in error_msg.lower():
                print(f"  ⊘ Statement {i+1}/{len(statements)} (already exists)")
            else:
                print(f"  ✗ Statement {i+1}/{len(statements)} failed: {error_msg[:100]}")
                # Continue with other statements

    print("Schema migration complete!")
    return True


def create_storage_buckets(supabase_url: str, service_role_key: str) -> bool:
    """Create required storage buckets."""
    supabase = create_client(supabase_url, service_role_key)

    buckets = [
        ("project-images", True),
        ("generation-results", True),
        ("fabric-swatches", True),
        ("croquis-thumbnails", True),
        ("tech-packs", False),
    ]

    print("Creating storage buckets...")
    for bucket_name, public in buckets:
        try:
            supabase.storage.create_bucket(bucket_name, options={"public": public})
            print(f"  ✓ Created bucket: {bucket_name} (public={public})")
        except Exception as e:
            error_msg = str(e)
            if "already exists" in error_msg.lower():
                print(f"  ⊘ Bucket {bucket_name} already exists")
            else:
                print(f"  ✗ Failed to create bucket {bucket_name}: {error_msg[:100]}")

    return True


def verify_setup(supabase_url: str, service_role_key: str) -> bool:
    """Verify the Supabase setup."""
    supabase = create_client(supabase_url, service_role_key)

    print("Verifying setup...")

    # Check tables
    tables = [
        "profiles",
        "user_credits",
        "credit_transactions",
        "generation_jobs",
        "design_projects",
        "design_layers",
        "fabric_swatches",
        "croquis",
    ]

    for table in tables:
        try:
            result = supabase.table(table).select("*").limit(1).execute()
            print(f"  ✓ Table {table} accessible")
        except Exception as e:
            print(f"  ✗ Table {table} error: {str(e)[:100]}")
            return False

    # Check storage buckets
    try:
        buckets = supabase.storage.list_buckets()
        bucket_names = [b.name for b in buckets]
        required = ["project-images", "generation-results", "fabric-swatches", "croquis-thumbnails", "tech-packs"]
        for req in required:
            if req in bucket_names:
                print(f"  ✓ Bucket {req} exists")
            else:
                print(f"  ✗ Bucket {req} missing")
                return False
    except Exception as e:
        print(f"  ✗ Storage check failed: {str(e)[:100]}")
        return False

    print("\n✓ All verification checks passed!")
    return True


def generate_env_file(supabase_url: str, anon_key: str, service_role_key: str) -> None:
    """Generate .env file from template."""
    env_example_path = Path(__file__).parent / ".env.example"
    env_path = Path(__file__).parent / ".env"

    if not env_example_path.exists():
        print(f".env.example not found at {env_example_path}")
        return

    with open(env_example_path, "r") as f:
        template = f.read()

    # Replace placeholders
    env_content = template.replace(
        "SUPABASE_URL=your_supabase_url",
        f"SUPABASE_URL={supabase_url}"
    ).replace(
        "SUPABASE_ANON_KEY=your_anon_key",
        f"SUPABASE_ANON_KEY={anon_key}"
    ).replace(
        "SUPABASE_SERVICE_ROLE_KEY=your_service_role_key",
        f"SUPABASE_SERVICE_ROLE_KEY={service_role_key}"
    )

    with open(env_path, "w") as f:
        f.write(env_content)

    print(f"\n✓ Generated .env file at {env_path}")


def main():
    parser = argparse.ArgumentParser(description="Set up Supabase for AtelierAI Gateway")
    parser.add_argument("--url", required=True, help="Supabase project URL (e.g., https://xxx.supabase.co)")
    parser.add_argument("--anon-key", required=True, help="Supabase anon/public key")
    parser.add_argument("--service-role-key", required=True, help="Supabase service role key")
    parser.add_argument("--skip-schema", action="store_true", help="Skip schema migration")
    parser.add_argument("--skip-storage", action="store_true", help="Skip storage bucket creation")
    parser.add_argument("--verify-only", action="store_true", help="Only verify existing setup")

    args = parser.parse_args()

    if args.verify_only:
        verify_setup(args.url, args.service_role_key)
        return

    print(f"Setting up Supabase project: {args.url}\n")

    if not args.skip_schema:
        run_schema(args.url, args.service_role_key)

    if not args.skip_storage:
        create_storage_buckets(args.url, args.service_role_key)

    verify_setup(args.url, args.service_role_key)
    generate_env_file(args.url, args.anon_key, args.service_role_key)

    print("\n✓ Setup complete!")
    print("\nNext steps:")
    print("1. Add FAL_API_KEY and OPENAI_API_KEY to .env")
    print("2. Run: uvicorn app.main:app --reload --port 8000")
    print("3. Test with: curl http://localhost:8000/health")


if __name__ == "__main__":
    main()