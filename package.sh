#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build
dest="$PWD/build/MoveLock-source.zip"
stage=$(mktemp -d "$PWD/build/source.XXXXXX")
mkdir -p "$stage/MoveLock/Assets"
cp .gitignore LICENSE README.md Dashboard.swift History.swift HistoryWindow.swift Tests.swift Watch.swift main.swift build.sh test.sh package.sh Enable.command Disable.command "$stage/MoveLock/"
cp -R Localization "$stage/MoveLock/"
cp Assets/{MoveLock,Dashboard,History}.png "$stage/MoveLock/Assets/"
cd "$stage"
zip -q -X -r source.zip MoveLock
mv source.zip "$dest"
echo "$dest"
