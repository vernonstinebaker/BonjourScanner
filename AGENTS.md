# AGENTS.md

This file contains build/test commands and code style guidelines for the BonjourScanner project.

## Build Commands

### iOS/macOS Build

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug build
```

### macOS Build

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk macosx -configuration Debug build
```

## Test Commands

### Run Unit Tests

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug test
```

### Run UI Tests

```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug test -testPlan BonjourScannerUITests
```

## Code Style Guidelines

- Use Swift standard naming conventions
- Prefer structs over classes where possible
- Use computed properties for derived values
- Keep functions short and focused
- Use descriptive variable names
- Add comments for complex logic
- Follow the existing code style in the project

## Testing Framework

The project uses the built-in XCTest framework for unit tests.

## Platform Specific Notes

- The app supports both iOS and macOS
- ARP functionality is only available on macOS
- Use #if os(macOS) for platform-specific code

## Security Considerations

- Do not log sensitive information
- Validate inputs to prevent injection attacks
- Use secure coding practices

## Performance Considerations

- Minimize UI updates on main thread
- Use background queues for network operations
- Cache OUI data for performance

This file ensures consistency across different development sessions and provides quick reference for common operations.