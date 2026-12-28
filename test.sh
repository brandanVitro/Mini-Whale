#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
run_test() {
    local name="$1"
    shift
    xcrun swiftc -module-cache-path .build/cache -swift-version 5 "$@" -o ".build/$name"
    ".build/$name"
}
run_test rules Sources/Rules.swift Tests/RulesTest.swift
run_test sea-test -O Sources/Sea.swift Tests/SeaTest.swift
run_test power-test Sources/Battery.swift Sources/PowerSession.swift Tests/PowerTest.swift
python3 Tests/guard_test.py
run_test charge-test Sources/ChargeLimit.swift Tests/ChargeTest.swift

if [[ "${1:-}" == "ui" ]]; then
    ./build.sh test
    : > .build/launcher.log
    : > .build/check.log
    echo "Keep Mini in front while the offline window tests run."
    open -n .build/PanelTest.app --args --test-tools
    for ((i=0; i<45; i++)); do
        if grep -q 'Navigation passed' .build/launcher.log && grep -q 'PASS all navigation tests' .build/check.log; then
            cat .build/check.log
            exit 0
        fi
        if grep -q FAIL .build/{check,launcher}.log; then break; fi
        sleep 1
    done
    tail -n 10 .build/{check,launcher}.log
    exit 1
fi
