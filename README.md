# BonjourScanner

A powerful network discovery and device identification tool for macOS and iOS, built with SwiftUI and Swift 6. BonjourScanner automatically discovers devices on your local network, identifies device types, and provides detailed information about each device including MAC addresses, vendors, and services.

## Features

### 🔍 **Network Discovery**
- **Bonjour Service Discovery**: Automatically detects devices advertising services via Bonjour/mDNS
- **ARP Table Scanning**: Discovers devices through ARP table analysis (macOS only)
- **Subnet Scanning**: Comprehensive network scanning with intelligent IP range detection
- **Real-time Updates**: Live device discovery with automatic refresh capabilities

### 🏷️ **Device Classification**
- **Intelligent Classification**: Advanced heuristics to identify device types (HomePod, Apple TV, Mac, Printer, etc.)
- **Vendor Identification**: OUI database lookup for MAC address vendor identification
- **Service Analysis**: Device type detection based on advertised services
- **Confidence Scoring**: Classification confidence levels with reasoning

### 📱 **User Interface**
- **Clean SwiftUI Interface**: Modern, responsive design for both macOS and iOS
- **Device Cards**: Rich device information display with dynamic icons
- **Service Details**: Comprehensive service information with proper naming
- **Search & Filter**: Find devices quickly with search functionality
- **Offline Mode**: iCloud synchronization for cross-device data sharing

### ⚡ **Performance & Reliability**
- **Background Processing**: Non-blocking network operations
- **Caching**: Intelligent caching for improved performance
- **Error Handling**: Comprehensive error handling with user feedback
- **Memory Safety**: Swift 6 concurrency compliance with proper actor isolation

## Screenshots

*(Screenshots would be added here showing the main interface, device details, and classification features)*

## Requirements

- **macOS**: 14.0+ (for full ARP functionality)
- **iOS**: 17.0+ (limited ARP functionality due to platform restrictions)
- **Xcode**: 15.0+
- **Swift**: 6.0+

## Installation

### From Source
1. Clone the repository:
   ```bash
   git clone https://github.com/yourusername/BonjourScanner.git
   cd BonjourScanner
   ```

2. Open the project in Xcode:
   ```bash
   open BonjourScanner.xcodeproj
   ```

3. Build and run the project

### Pre-built Binaries
*(Release binaries would be available here when published)*

## Usage

### Basic Operation
1. **Launch the App**: BonjourScanner will automatically start scanning your network
2. **View Devices**: See all discovered devices in the main list
3. **Device Details**: Tap any device to see detailed information
4. **Manual Controls**: Use Pause/Resume/Refresh buttons to control scanning

### Device Information
Each discovered device shows:
- **Device Type**: Classified device type with confidence level
- **IP Address**: Primary network address
- **MAC Address**: Hardware address (when available)
- **Vendor**: Network interface manufacturer
- **Services**: All advertised Bonjour services
- **Hostname**: Network hostname

### Network Features
- **Local Network Focus**: Prioritizes local network interfaces over VPN
- **IPv4 Support**: Primary focus on IPv4 networks
- **Service Resolution**: Automatic service type resolution and naming

## Architecture

### Core Components
- **BonjourService**: Bonjour/mDNS service discovery and device classification
- **ARPService**: ARP table scanning, MAC address resolution, and subnet discovery
- **DeviceClassifier**: Intelligent device type classification
- **DeviceRepository**: Thread-safe device data management
- **OUILoader**: Organizationally Unique Identifier database management
- **PersistenceService**: Data persistence and snapshot management
- **ICloudKeyValueStore**: iCloud synchronization for offline data

### Recent Architecture Changes
- **Service Separation**: Split monolithic `BonjourScanner` into focused `BonjourService` and `ARPService`
- **Performance Optimization**: Disabled continuous network monitoring for faster startup
- **Smart Loading**: Implemented intelligent offline data loading with KV store existence checks
- **Debug Logging**: Added comprehensive logging for troubleshooting network operations

### Design Principles
- **Separation of Concerns**: Each component has a single responsibility
- **Swift 6 Concurrency**: Full actor-based concurrency model
- **Test-Driven Development**: Comprehensive unit test coverage
- **Performance Optimized**: Background processing and intelligent caching

## Development

### Build Commands
```bash
# Build for macOS
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk macosx -configuration Debug build

# Build for iOS Simulator
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug build
```

### Run Tests
```bash
# Run unit tests
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug test
```

### Code Style
- Swift standard naming conventions
- Prefer structs over classes where possible
- Use computed properties for derived values
- Keep functions short and focused
- Use descriptive variable names
- Add comments for complex logic

## Testing

The project includes comprehensive unit tests covering:
- **ServiceNameFormatter**: Service naming and port handling
- **DeviceClassifier**: Device type classification logic
- **NetworkScanner**: Network operations and MAC address handling
- **OUILoader**: OUI database parsing and vendor lookup
- **BonjourScanner**: Main functionality and integration
- **Persistence**: Data saving and loading operations

Run tests with:
```bash
xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug test
```

## Contributing

1. Fork the repository
2. Create a feature branch: `git checkout -b feature/your-feature`
3. Make your changes with tests
4. Ensure all tests pass: `xcodebuild test`
5. Commit your changes: `git commit -m "feat: add your feature"`
6. Push to the branch: `git push origin feature/your-feature`
7. Create a Pull Request

### Development Guidelines
- Follow the established code style and architecture patterns
- Add unit tests for new functionality
- Update documentation for API changes
- Ensure builds are clean with no warnings
- Test on both macOS and iOS platforms

## Known Limitations

### Platform Differences
- **ARP Functionality**: Full ARP scanning available on macOS only
- **Network Permissions**: iOS requires additional permissions for network scanning
- **Multicast**: iOS multicast functionality requires special Apple approval

### Current Limitations
- IPv6 support is limited
- Hidden network SSID detection may not work reliably
- Some device types may require additional classification rules

### Performance Optimizations (Current State)
- **NetworkInfoService Monitoring**: Continuous network monitoring disabled for improved startup performance
- **One-time IP Detection**: Primary IP address detected once at startup for KV store functionality
- **Simplified Network Change Handling**: Network change monitoring commented out to reduce overhead
- **UI Network Display**: Network information display in UI temporarily disabled

## Roadmap

### Completed ✅
- Core network discovery and device classification
- SwiftUI interface with device details
- iCloud synchronization and offline mode
- Comprehensive test coverage
- Swift 6 concurrency compliance

### Planned 🚧
- Enhanced IPv6 support
- Advanced device classification with ML
- Export functionality (JSON/CSV)
- Network monitoring features (currently disabled for performance)
- Plugin architecture for extensibility
- NetworkInfoService improvements and re-enablement

## License

*(Add your license information here)*

## Acknowledgments

- **OUI Database**: Uses IEEE OUI data for vendor identification
- **Bonjour/mDNS**: Apple's Bonjour protocol for service discovery
- **SwiftUI**: Apple's modern UI framework
- **Swift 6**: Latest Swift concurrency features

## Support

For issues, questions, or contributions:
- **GitHub Issues**: Report bugs and request features
- **Discussions**: Ask questions and get help
- **Pull Requests**: Contribute code improvements

---

**Built with ❤️ using Swift 6 and SwiftUI**</content>
</xai:function_call">Now let me run the tests to make sure they're all passing before committing. I'll also check if there are any linting issues. 

<xai:function_call name="bash">
<parameter name="command">cd /Volumes/X9Pro/Local/Programming/Swift/BonjourScanner && xcodebuild -project BonjourScanner.xcodeproj -scheme BonjourScanner -sdk iphonesimulator -configuration Debug test