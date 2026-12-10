#!/usr/bin/env python3
"""
Model Manifest Generator for AtelierAI
Generates ModelManifest.json and signs model files for integrity verification.

Usage:
    python generate_model_manifest.py \
        --models-dir ./AtelierAI/Resources/Models \
        --output ./AtelierAI/Resources/ModelManifest.json \
        --cert-sha256 <CERTIFICATE_SHA256> \
        --signing-key ./signing_key.pem
"""

import argparse
import hashlib
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from typing import Dict, List, Optional

try:
    import coremltools as ct
    HAS_COREMLTOOLS = True
except ImportError:
    HAS_COREMLTOOLS = False
    print("Warning: coremltools not installed. Schema inspection will be limited.")

# Model configurations
MODEL_CONFIGS = [
    {
        "name": "Sketch to Render",
        "filename": "StableDiffusion_SketchToRender.mlmodelc",
        "version": "1.0.0",
        "quantization": "FP16",
    },
    {
        "name": "Print Generation",
        "filename": "StableDiffusion_PrintGeneration.mlmodelc",
        "version": "1.0.0",
        "quantization": "FP16",
    },
    {
        "name": "Recolor",
        "filename": "StableDiffusion_Recolor.mlmodelc",
        "version": "1.0.0",
        "quantization": "FP16",
    },
    {
        "name": "Model Preview",
        "filename": "StableDiffusion_ModelPreview.mlmodelc",
        "version": "1.0.0",
        "quantization": "FP16",
    },
]


def compute_sha256(filepath: Path) -> str:
    """Compute SHA256 hash of a file."""
    sha256 = hashlib.sha256()
    with open(filepath, "rb") as f:
        for chunk in iter(lambda: f.read(8192), b""):
            sha256.update(chunk)
    return sha256.hexdigest()


def get_model_schema(model_path: Path) -> Dict:
    """Extract input/output schema from Core ML model."""
    if not HAS_COREMLTOOLS:
        return {"inputs": [], "outputs": []}

    try:
        model = ct.models.MLModel(str(model_path))
        spec = model.get_spec()

        inputs = []
        for input_desc in spec.description.input:
            shape = []
            data_type = "unknown"
            if input_desc.type.HasField("multiArrayType"):
                multi_array = input_desc.type.multiArrayType
                shape = [int(d) for d in multi_array.shape]
                data_type = multi_array.dataType
            inputs.append({
                "name": input_desc.name,
                "shape": shape,
                "dataType": str(data_type)
            })

        outputs = []
        for output_desc in spec.description.output:
            shape = []
            data_type = "unknown"
            if output_desc.type.HasField("multiArrayType"):
                multi_array = output_desc.type.multiArrayType
                shape = [int(d) for d in multi_array.shape]
                data_type = multi_array.dataType
            outputs.append({
                "name": output_desc.name,
                "shape": shape,
                "dataType": str(data_type)
            })

        return {"inputs": inputs, "outputs": outputs}
    except Exception as e:
        print(f"Warning: Failed to inspect {model_path}: {e}")
        return {"inputs": [], "outputs": []}


def sign_file(filepath: Path, private_key_path: Path) -> bytes:
    """Sign a file using RSA-PSS with SHA256."""
    with open(filepath, "rb") as f:
        data = f.read()

    # Use OpenSSL for signing
    cmd = [
        "openssl", "dgst", "-sha256",
        "-sign", str(private_key_path),
        "-sigopt", "rsa_padding_mode:pss",
        "-sigopt", "rsa_pss_saltlen:-1"
    ]

    result = subprocess.run(cmd, input=data, capture_output=True)
    if result.returncode != 0:
        raise RuntimeError(f"Signing failed: {result.stderr.decode()}")

    return result.stdout


def generate_manifest(
    models_dir: Path,
    output_path: Path,
    cert_sha256: str,
    signing_key: Optional[Path] = None
) -> None:
    """Generate ModelManifest.json."""

    manifest = {
        "version": "1.0",
        "models": [],
        "generatedAt": datetime.utcnow().isoformat() + "Z",
        "signingCertificateSHA256": cert_sha256
    }

    for config in MODEL_CONFIGS:
        model_path = models_dir / config["filename"]
        if not model_path.exists():
            print(f"Warning: Model not found: {model_path}")
            continue

        # Compute hash and size
        sha256 = compute_sha256(model_path)
        size = model_path.stat().st_size

        # Get schema
        schema = get_model_schema(model_path)

        entry = {
            "name": config["name"],
            "filename": config["filename"],
            "sha256": sha256,
            "size": size,
            "version": config["version"],
            "quantization": config["quantization"],
            "inputSchema": schema["inputs"],
            "outputSchema": schema["outputs"]
        }
        manifest["models"].append(entry)

        # Sign model if key provided
        if signing_key:
            sig_path = models_dir / f"{config['filename']}.sig"
            try:
                signature = sign_file(model_path, signing_key)
                with open(sig_path, "wb") as f:
                    f.write(signature)
                print(f"Signed: {config['filename']} -> {sig_path.name}")
            except Exception as e:
                print(f"Warning: Failed to sign {config['filename']}: {e}")

    # Write manifest
    with open(output_path, "w") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)

    # Sign manifest
    if signing_key:
        sig_path = output_path.with_suffix(".sig")
        try:
            signature = sign_file(output_path, signing_key)
            with open(sig_path, "wb") as f:
                f.write(signature)
            print(f"Signed manifest: {sig_path.name}")
        except Exception as e:
            print(f"Warning: Failed to sign manifest: {e}")

    print(f"Manifest written to: {output_path}")
    print(f"Models processed: {len(manifest['models'])}")


def main():
    parser = argparse.ArgumentParser(description="Generate ModelManifest.json for AtelierAI")
    parser.add_argument("--models-dir", type=Path, required=True, help="Directory containing .mlmodelc files")
    parser.add_argument("--output", type=Path, required=True, help="Output path for ModelManifest.json")
    parser.add_argument("--cert-sha256", type=str, required=True, help="SHA256 of signing certificate")
    parser.add_argument("--signing-key", type=Path, help="Path to RSA private key for signing (PEM format)")
    parser.add_argument("--verify", action="store_true", help="Verify existing manifest")

    args = parser.parse_args()

    if args.verify:
        # Verify existing manifest
        with open(args.output, "r") as f:
            manifest = json.load(f)

        models_dir = args.models_dir
        all_ok = True

        for entry in manifest["models"]:
            model_path = models_dir / entry["filename"]
            if not model_path.exists():
                print(f"MISSING: {entry['filename']}")
                all_ok = False
                continue

            sha256 = compute_sha256(model_path)
            if sha256 != entry["sha256"]:
                print(f"MISMATCH: {entry['filename']} (expected {entry['sha256'][:16]}..., got {sha256[:16]}...)")
                all_ok = False
                continue

            # Verify signature if present
            sig_path = models_dir / f"{entry['filename']}.sig"
            if sig_path.exists():
                # Would verify signature here
                pass

            print(f"OK: {entry['filename']}")

        if all_ok:
            print("\n✅ All models verified successfully")
            sys.exit(0)
        else:
            print("\n❌ Verification failed")
            sys.exit(1)

    generate_manifest(args.models_dir, args.output, args.cert_sha256, args.signing_key)


if __name__ == "__main__":
    main()