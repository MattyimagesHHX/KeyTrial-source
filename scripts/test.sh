#!/bin/zsh
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"
BUILD_SDK="${KEYTRAIL_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
if [[ ! -d "$BUILD_SDK" ]]; then BUILD_SDK="$(xcrun --show-sdk-path)"; fi
DEVELOPER_FRAMEWORKS="$(xcode-select -p)/Library/Developer/Frameworks"
swift test --disable-xctest --build-system native --sdk "$BUILD_SDK" \
    -Xswiftc -F -Xswiftc "$DEVELOPER_FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$DEVELOPER_FRAMEWORKS"
