#!/bin/sh
# Copies the committed app-level package pins (Config/Package.resolved: Sparkle, ArgumentParser,
# each pinned to the commit of its release tag) into the generated project, so every build uses
# exactly those revisions (PRD §13.2 V10). XcodeGen runs this after `xcodegen generate`
# (options.postGenCommand). After changing a package version in project.yml, build once and copy
# Kaisha.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved back to Config/.
set -eu
cd "$(dirname "$0")/.."
dir=Kaisha.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$dir"
cp Config/Package.resolved "$dir/Package.resolved"
