#!/usr/bin/env bash
# Typechecks the app and its Swift Testing files without building, against the
# packages of the newest Xcode build to a device. The flags mirror the app
# target's Debug build settings (default MainActor isolation, approachable
# concurrency, DEBUG), so #if DEBUG code is checked too. The tests are checked
# as their own module, through @testable import, as Xcode compiles them.
# Prints the errors and a count; exits 1 on any error. Full log: build/typecheck.log
set -uo pipefail
cd "$(dirname "$0")/.."

products=$(ls -dt ~/Library/Developer/Xcode/DerivedData/Trophy_Rooms-*/Build/Products/Debug-iphoneos 2>/dev/null | head -1)
if [ -z "$products" ]; then
  echo "No Debug-iphoneos products in DerivedData: build to the phone from Xcode once."
  exit 1
fi

out=build/typecheck
mkdir -p "$out"
log=build/typecheck.log
platform=$(xcrun -sdk iphoneos --show-sdk-platform-path)
toolchain=$(dirname "$(xcrun --find swift)")/..

common=(-target arm64-apple-ios26.0 -swift-version 5 -DDEBUG -I "$products" -F "$products/PackageFrameworks")
for feature in DisableOutwardActorInference GlobalActorIsolatedTypesUsability InferIsolatedConformances \
  InferSendableFromCaptures MemberImportVisibility NonisolatedNonsendingByDefault; do
  common+=(-enable-upcoming-feature "$feature")
done

app=()
while IFS= read -r -d '' file; do app+=("$file"); done < <(find "Trophy Rooms" -name '*.swift' -print0)
tests=()
while IFS= read -r -d '' file; do tests+=("$file"); done < <(find "Trophy RoomsTests" -name '*.swift' -print0)

{
  xcrun -sdk iphoneos swiftc -emit-module -enable-testing -module-name Trophy_Rooms \
    -emit-module-path "$out/Trophy_Rooms.swiftmodule" -default-isolation MainActor \
    -enable-experimental-feature DebugDescriptionMacro -enable-bare-slash-regex "${common[@]}" "${app[@]}" &&
    xcrun -sdk iphoneos swiftc -typecheck -module-name Trophy_RoomsTests -I "$out" \
      -F "$platform/Developer/Library/Frameworks" -plugin-path "$toolchain/lib/swift/host/plugins/testing" \
      "${common[@]}" "${tests[@]}"
} >"$log" 2>&1
status=$?

grep -E '^[^[:space:]|].*:[0-9]+:[0-9]+: error:' "$log"
errors=$(grep -cE '^[^[:space:]|].*:[0-9]+:[0-9]+: error:' "$log")
warnings=$(grep -cE '^[^[:space:]|].*:[0-9]+:[0-9]+: warning:' "$log")
echo "Typecheck against $products: $errors errors, $warnings warnings"
if [ "$status" -ne 0 ] && [ "$errors" -eq 0 ]; then
  tail -20 "$log"
  exit 1
fi
[ "$errors" -eq 0 ]
