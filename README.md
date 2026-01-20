# AudioUnit Host

A macOS application for hosting and running AudioUnit instruments with MIDI input support. Built with SwiftUI and designed to provide a simple, clean interface for loading and playing AudioUnit plugins.

## Features

- **AudioUnit Instrument Loading**: Automatically discovers and loads all available AudioUnit MusicDevice plugins on your system
- **MIDI Input Support**: Connect to any MIDI input device and route MIDI events to the loaded instrument
- **Audio Output Selection**: Choose from available audio output devices or use the system default
- **Plugin UI Display**: Automatically opens plugin-specific user interfaces in separate windows
- **Real-time Status**: Monitor engine state and plugin status in real-time

## Requirements

- macOS 13.0 or later
- Swift 6.2 or later
- Xcode 15.0 or later (for building from source)

## Building

This project uses Swift Package Manager. To build and run:

```bash
swift build
swift run
```

Or open the project in Xcode:

```bash
open Package.swift
```

## Usage

1. **Launch the application**: Run `swift run` or open the built app
2. **Select an instrument**: Click on any AudioUnit instrument from the list to load it
3. **Connect MIDI input**: Choose a MIDI input device from the dropdown menu
4. **Select audio output**: Optionally choose a specific audio output device (defaults to system default)
5. **Play**: Send MIDI notes to your selected MIDI input device to play the instrument
6. **Plugin UI**: If the plugin provides a custom UI, it will automatically open in a separate window

## Project Structure

```text
Sources/AudioUnitHost/
├── AudioUnitHost.swift          # Main app entry point and window configuration
├── AudioUnitHostModel.swift     # Core business logic for AudioUnit management
├── ContentView.swift            # SwiftUI main interface
└── MIDIManager.swift            # MIDI input handling and routing
```

### Key Components

- **AudioUnitHostModel**: Manages the AVAudioEngine, AudioUnit lifecycle, MIDI routing, and audio device selection
- **MIDIManager**: Handles CoreMIDI integration, source discovery, and MIDI event routing to AudioUnits
- **ContentView**: SwiftUI interface displaying available instruments, MIDI sources, and audio devices

## Architecture

The application uses a Model-View architecture:

- **Model**: `AudioUnitHostModel` is an `@ObservableObject` that manages all audio and MIDI state
- **View**: `ContentView` observes the model and provides the user interface
- **MIDI Handling**: `MIDIManager` provides a clean abstraction over CoreMIDI for MIDI input

The audio engine uses `AVAudioEngine` with the loaded AudioUnit connected to the main mixer node. MIDI events are scheduled using the AudioUnit's `scheduleMIDIEventBlock`.

## Known Issues

- There may be issues with plugin window closing that can cause crashes. The window delegate is set to `nil` before closing to prevent recursion, but some edge cases may still exist.

## Development

### Adding Features

- **Support for other AudioUnit types**: Currently only `kAudioUnitType_MusicDevice` is supported. To add effects or other types, modify the `AudioComponentDescription` in `loadAvailableComponents()`
- **Preset management**: AudioUnit presets could be loaded and saved
- **Multiple instances**: Support for loading multiple AudioUnits simultaneously
- **Audio recording**: Add ability to record audio output

### Debugging

The application provides status messages that can help debug issues:

- Component loading status
- Engine start/stop status
- MIDI source connection status
- Audio device selection status

## License

[Add your license here]

## Contributing

[Add contribution guidelines here]
