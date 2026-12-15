#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build
swiftc -module-cache-path build/cache Watch.swift History.swift Tests.swift -o build/test
build/test
