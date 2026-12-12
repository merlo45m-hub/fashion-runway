#!/bin/bash
# Performance Budget Validation Script
# Runs locally or in CI to validate performance budgets

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
ATELIER_DIR="$PROJECT_ROOT/AtelierAI"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default budgets (can be overridden by env vars)
MAX_FRAME_TIME_MS="${PERF_MAX_FRAME_TIME_MS:-8.33}"
MAX_LAUNCH_TIME_MS="${PERF_MAX_LAUNCH_TIME_MS:-2000}"
MAX_BINARY_SIZE_MB="${PERF_MAX_BINARY_SIZE_MB:-100}"
MAX_MEMORY_MB="${PERF_MAX_MEMORY_MB:-500}"
MAX_CPU_PERCENT="${PERF_MAX_CPU_PERCENT:-80}"
MAX_GPU_PERCENT="${PERF_MAX_GPU_PERCENT:-90}"

echo -e "${BLUE}=== AtelierAI Performance Budget Validation ===${NC}"
echo "Frame time budget: ${MAX_FRAME_TIME_MS}ms (120fps)"
echo "Launch time budget: ${MAX_LAUNCH_TIME_MS}ms"
echo "Binary size budget: ${MAX_BINARY_SIZE_MB}MB"
echo "Memory budget: ${MAX_MEMORY_MB}MB"
echo "CPU budget: ${MAX_CPU_PERCENT}%"
echo "GPU budget: ${MAX_GPU_PERCENT}%"
echo ""

FAILED=0

# Function to check a metric
check_metric() {
    local name="$1"
    local value="$2"
    local budget="$3"
    local unit="$4"
    local operator="${5:--gt}" # default: greater than

    if [ "$operator" = "-gt" ]; then
        # Use bc for floating point comparison
        if (( $(echo "$value > $budget" | bc -l) )); then
            echo -e "${RED}❌ $name: ${value}${unit} exceeds budget of ${budget}${unit}${NC}"
            FAILED=1
            return 1
        else
            echo -e "${GREEN}✅ $name: ${value}${unit} (budget: ${budget}${unit})${NC}"
            return 0
        fi
    elif [ "$operator" = "-lt" ]; then
        if (( $(echo "$value < $budget" | bc -l) )); then
            echo -e "${RED}❌ $name: ${value}${unit} below minimum of ${budget}${unit}${NC}"
            FAILED=1
            return 1
        else
            echo -e "${GREEN}✅ $name: ${value}${unit} (minimum: ${budget}${unit})${NC}"
            return 0
        fi
    fi
}

# Check if build artifact exists
if [ ! -d "$ATELIER_DIR/build" ]; then
    echo -e "${YELLOW}⚠️  Build directory not found. Run 'xcodebuild' first.${NC}"
    exit 1
fi

# Find the app binary
APP_PATH=$(find "$ATELIER_DIR/build" -name "*.app" -type d | head -1)
if [ -z "$APP_PATH" ]; then
    echo -e "${RED}❌ No .app found in build artifacts${NC}"
    exit 1
fi

BINARY_NAME=$(basename "$APP_PATH" .app)
BINARY_PATH="$APP_PATH/$BINARY_NAME"

if [ ! -f "$BINARY_PATH" ]; then
    echo -e "${RED}❌ Binary not found at $BINARY_PATH${NC}"
    exit 1
fi

# 1. Check Binary Size
echo -e "${BLUE}--- Binary Size Check ---${NC}"
SIZE_BYTES=$(stat -f%z "$BINARY_PATH" 2>/dev/null || stat -c%s "$BINARY_PATH")
SIZE_MB=$((SIZE_BYTES / 1024 / 1024))
check_metric "Binary Size" "$SIZE_MB" "$MAX_BINARY_SIZE_MB" "MB"

# 2. Run Performance Tests
echo -e "${BLUE}--- Running Performance Tests ---${NC}"
cd "$ATELIER_DIR"

# Run performance tests and capture results
xcodebuild test \
    -workspace AtelierAI.xcworkspace \
    -scheme AtelierAI \
    -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.0' \
    -only-testing:AtelierAITests/PerformanceTests \
    -derivedDataPath build \
    -resultBundlePath build/perf_results.xcresult \
    2>&1 | tail -20

# Parse performance metrics if available
if [ -f "build/perf_results.xcresult" ]; then
    echo -e "${BLUE}--- Parsing Performance Metrics ---${NC}"

    # Use xcparse if available
    if command -v xcparse &> /dev/null; then
        xcparse metrics build/perf_results.xcresult build/perf_metrics.json 2>/dev/null || true

        if [ -f "build/perf_metrics.json" ]; then
            echo "Performance metrics extracted:"
            cat build/perf_metrics.json | jq '.' 2>/dev/null || cat build/perf_metrics.json

            # Validate frame time
            MAX_FRAME_TIME=$(cat build/perf_metrics.json | jq -r '.metrics[] | select(.name == "frameTime") | .max' 2>/dev/null || echo "0")
            if [ "$MAX_FRAME_TIME" != "0" ] && [ "$MAX_FRAME_TIME" != "null" ]; then
                MAX_FRAME_TIME_MS_CALC=$(echo "$MAX_FRAME_TIME * 1000" | bc -l)
                check_metric "Max Frame Time" "$MAX_FRAME_TIME_MS_CALC" "$MAX_FRAME_TIME_MS" "ms"
            fi

            # Validate launch time
            LAUNCH_TIME=$(cat build/perf_metrics.json | jq -r '.metrics[] | select(.name == "launchTime") | .value' 2>/dev/null || echo "0")
            if [ "$LAUNCH_TIME" != "0" ] && [ "$LAUNCH_TIME" != "null" ]; then
                LAUNCH_TIME_MS_CALC=$(echo "$LAUNCH_TIME * 1000" | bc -l)
                check_metric "Launch Time" "$LAUNCH_TIME_MS_CALC" "$MAX_LAUNCH_TIME_MS" "ms"
            fi

            # Validate memory
            MEMORY_MB=$(cat build/perf_metrics.json | jq -r '.metrics[] | select(.name == "memory") | .max' 2>/dev/null || echo "0")
            if [ "$MEMORY_MB" != "0" ] && [ "$MEMORY_MB" != "null" ]; then
                check_metric "Peak Memory" "$MEMORY_MB" "$MAX_MEMORY_MB" "MB"
            fi

            # Validate CPU
            CPU_PCT=$(cat build/perf_metrics.json | jq -r '.metrics[] | select(.name == "cpu") | .avg' 2>/dev/null || echo "0")
            if [ "$CPU_PCT" != "0" ] && [ "$CPU_PCT" != "null" ]; then
                check_metric "Average CPU" "$CPU_PCT" "$MAX_CPU_PERCENT" "%"
            fi

            # Validate GPU
            GPU_PCT=$(cat build/perf_metrics.json | jq -r '.metrics[] | select(.name == "gpu") | .avg' 2>/dev/null || echo "0")
            if [ "$GPU_PCT" != "0" ] && [ "$GPU_PCT" != "null" ]; then
                check_metric "Average GPU" "$GPU_PCT" "$MAX_GPU_PERCENT" "%"
            fi
        fi
    else
        echo -e "${YELLOW}⚠️  xcparse not installed. Skipping detailed metric parsing.${NC}"
        echo "Install with: brew install xcparse"
    fi
fi

# 3. Check for memory leaks (if leaks tool available)
if command -v leaks &> /dev/null; then
    echo -e "${BLUE}--- Memory Leak Check ---${NC}"
    # This would run the app and check for leaks
    # leaks -atExit -- <app_binary> 2>&1 | grep -E "Leak|leak" || true
    echo "Leak check skipped (requires running app)"
fi

# Summary
echo ""
echo -e "${BLUE}=== Summary ===${NC}"
if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}✅ All performance budgets PASSED${NC}"
    exit 0
else
    echo -e "${RED}❌ Some performance budgets FAILED${NC}"
    exit 1
fi