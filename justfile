# Nonstop task runner. `just` lists recipes. Every recipe is safe to run from any cwd.
set shell := ["bash", "-euo", "pipefail", "-c"]

root      := justfile_directory()
workspace := root + "/Nonstop.xcworkspace"
package   := root + "/NonstopIOS"
derived   := env_var_or_default("NONSTOP_DERIVED_DATA", env_var("HOME") + "/DevTemp/nonstop/derived-data/xcode")
# Single source of truth for the target simulator. Override: `just sim="iPhone 17" test-ui`.
sim       := env_var_or_default("NONSTOP_SIM", "iPhone 17")
tv_sim    := env_var_or_default("NONSTOP_TV_SIM", "Apple TV")
workers   := "3"   # 16 GB Mac Mini ceiling; 5 stalls clone boot (docs/running-tests.md)

default:
    @just --list

# --- quality gates ---------------------------------------------------------
format:
    xcrun swift-format format --in-place --recursive --configuration {{root}}/.swift-format {{package}}/Sources {{package}}/Tests {{root}}/NonstopApp/Sources {{root}}/NonstopApp/UITests "{{root}}/NonstopApp/Nonstop TV"

format-check:
    xcrun swift-format lint --strict --recursive --configuration {{root}}/.swift-format {{package}}/Sources {{package}}/Tests {{root}}/NonstopApp/Sources {{root}}/NonstopApp/UITests "{{root}}/NonstopApp/Nonstop TV"

lint:
    cd {{root}} && swiftlint lint --strict --baseline .swiftlint.baseline --config .swiftlint.yml

lint-baseline:
    cd {{root}} && swiftlint lint --write-baseline .swiftlint.baseline --config .swiftlint.yml || true

secrets-check:
    cd {{root}} && scripts/check-no-secrets.sh

doc-links:
    cd {{root}} && scripts/check-doc-links.sh

# --- build & test ------------------------------------------------------------
build:
    xcodebuild build -workspace {{workspace}} -scheme Nonstop -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} CODE_SIGNING_ALLOWED=NO -quiet

# build a signed simulator app (an unsigned `just build` app cannot write to the Keychain), install it and start it
run-sim:
    xcodebuild build -workspace {{workspace}} -scheme Nonstop -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} CODE_SIGN_IDENTITY=- -quiet
    xcrun simctl boot "{{sim}}" 2>/dev/null || true
    xcrun simctl install "{{sim}}" {{derived}}/Build/Products/Debug-iphonesimulator/Nonstop.app
    xcrun simctl launch "{{sim}}" "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' {{derived}}/Build/Products/Debug-iphonesimulator/Nonstop.app/Info.plist)"

build-tvos:
    xcodebuild build -workspace {{workspace}} -scheme "Nonstop TV" -destination "platform=tvOS Simulator,name={{tv_sim}}" -derivedDataPath {{derived}} CODE_SIGNING_ALLOWED=NO -quiet

# one test at a time: many tests share NotificationCenter and the .shared stores
test-unit:
    cd {{package}} && swift test --no-parallel 2>&1 | tail -30

# filter: `just test-unit-filter HLSManifestParserTests`
test-unit-filter name:
    cd {{package}} && swift test --no-parallel --filter {{name}} 2>&1 | tail -40

# temporary until WS3-T3.4 adds the Smoke/Live test plans
test-ui-legacy:
    mkdir -p "$HOME/DevTemp/nonstop/logs"
    xcodebuild test -workspace {{workspace}} -scheme Nonstop -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} -parallel-testing-enabled YES -maximum-parallel-testing-workers {{workers}} -only-testing:NonstopUITests 2>&1 | tee $HOME/DevTemp/nonstop/logs/nonstop-parallel-test.log | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -40

test-smoke:
    mkdir -p "$HOME/DevTemp/nonstop/logs"
    xcodebuild test -workspace {{workspace}} -scheme Nonstop -testPlan Smoke -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} -parallel-testing-enabled YES -maximum-parallel-testing-workers {{workers}} -resultBundlePath $HOME/DevTemp/nonstop/logs/nonstop-smoke.xcresult CODE_SIGNING_ALLOWED=NO 2>&1 | tee $HOME/DevTemp/nonstop/logs/nonstop-smoke.log | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -40

test-ui:
    mkdir -p "$HOME/DevTemp/nonstop/logs"
    xcodebuild test -workspace {{workspace}} -scheme Nonstop -testPlan Live -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} -parallel-testing-enabled YES -maximum-parallel-testing-workers {{workers}} -resultBundlePath $HOME/DevTemp/nonstop/logs/nonstop-live.xcresult 2>&1 | tee $HOME/DevTemp/nonstop/logs/nonstop-live.log | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -60

# run one UI test: `just test-ui-one NonstopUITests/PlayerControlsUITests/testPlayPause`
test-ui-one id:
    xcodebuild test -workspace {{workspace}} -scheme Nonstop -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} -only-testing:{{id}} 2>&1 | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -20

ci: secrets-check doc-links format-check lint test-unit
    @echo "CI gate passed"

# regenerate the Unreleased section of CHANGELOG.md from Conventional Commits since the last tag
changelog:
    git-cliff --config {{root}}/cliff.toml --unreleased --prepend {{root}}/CHANGELOG.md

# --- metrics (ratchet, see docs/adr/0001) -------------------------------------
metrics:
    @echo "largest files:"; find {{package}}/Sources -name '*.swift' -exec wc -l {} + | sort -rn | head -11
    @echo "AGENTS.md bytes/lines:"; wc -c -l {{root}}/AGENTS.md
    @echo "a11y literals:"; grep -rho 'accessibilityIdentifier("' --include='*.swift' {{package}}/Sources {{root}}/NonstopApp/Sources | wc -l
    @echo "sleep( in UITests:"; grep -rhoE '\bsleep\(' {{root}}/NonstopApp/UITests | wc -l
    @echo "XCTSkip:"; grep -rho 'XCTSkip' {{root}}/NonstopApp/UITests | wc -l
    @echo ".shared reads in Views:"; grep -rho '\.shared\b' --include='*.swift' {{package}}/Sources/NonstopIOS/Views | wc -l
    @echo "mirror tests:"; grep -rli 'mirror' {{package}}/Tests | wc -l
