IOS_SIM ?= iPhone 17

.PHONY: lint format check test-core test-mac test-ios test dead-code

lint:
	swiftlint --strict
	swiftformat --lint BonjourCore/Sources BonjourScanner

format:
	swiftformat BonjourCore/Sources BonjourScanner

check:
	xcodebuild build -project BonjourScanner.xcodeproj -scheme BonjourScanner -destination 'platform=macOS' -allowProvisioningUpdates -quiet
	xcodebuild build -project BonjourScanner.xcodeproj -scheme BonjourScanner -destination 'platform=iOS Simulator,name=$(IOS_SIM)' -quiet

test-core:
	cd BonjourCore && swift test

test-mac:
	xcodebuild test -project BonjourScanner.xcodeproj -scheme BonjourScanner -destination 'platform=macOS' -allowProvisioningUpdates

test-ios:
	xcodebuild test -project BonjourScanner.xcodeproj -scheme BonjourScanner -destination 'platform=iOS Simulator,name=$(IOS_SIM)'

test: test-core test-mac test-ios

dead-code:
	@command -v periphery >/dev/null 2>&1 || { echo "periphery not installed"; exit 1; }
	periphery scan --project BonjourScanner.xcodeproj --schemes BonjourScanner --targets BonjourScanner
