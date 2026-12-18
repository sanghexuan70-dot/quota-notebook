#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/tests
swiftc -parse-as-library Tests/fixtures.swift -o .build/tests/fixtures
.build/tests/fixtures
swiftc -enable-bare-slash-regex Sources/Model.swift Tests/tests.swift -o .build/tests/modelTests
.build/tests/modelTests
for suite in ocrTests storeTests; do
    swiftc -enable-bare-slash-regex -D TESTING Sources/*.swift "Tests/$suite.swift" -o ".build/tests/$suite"
    ".build/tests/$suite"
done
