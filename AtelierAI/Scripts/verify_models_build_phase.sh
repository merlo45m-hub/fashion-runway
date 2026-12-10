#!/bin/bash
# Xcode Build Phase Script: Verify Core ML Models
# Add as a Run Script build phase in Xcode target

set -e

echo "🔍 Verifying Core ML models..."

# Configuration
MODELS_DIR="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/Models"
MANIFEST_PATH="${BUILT_PRODUCTS_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/ModelManifest.json"
PYTHON_SCRIPT="${SRCROOT}/Scripts/generate_model_manifest.py"

# Check if manifest exists
if [[ ! -f "$MANIFEST_PATH" ]]; then
    echo "⚠️  ModelManifest.json not found at $MANIFEST_PATH"
    echo "   Run generate_model_manifest.py to create it"
    exit 0  # Don't fail build in development
fi

# Check if Python script exists
if [[ ! -f "$PYTHON_SCRIPT" ]]; then
    echo "⚠️  Verification script not found at $PYTHON_SCRIPT"
    exit 0
fi

# Verify models
echo "Verifying models against manifest..."
if python3 "$PYTHON_SCRIPT" --verify --models-dir "$MODELS_DIR" --output "$MANIFEST_PATH"; then
    echo "✅ Model verification passed"
else
    echo "❌ Model verification failed"
    # In release builds, fail the build
    if [[ "$CONFIGURATION" == "Release" ]]; then
        exit 1
    else
        echo "⚠️  Allowing debug build to continue"
        exit 0
    fi
fi