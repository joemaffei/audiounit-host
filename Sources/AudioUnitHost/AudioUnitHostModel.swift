@preconcurrency import AVFoundation
import AppKit
import AudioToolbox
import CoreAudio
import CoreAudioKit
import Foundation

@MainActor
final class AudioUnitHostModel: ObservableObject {
  struct AUComponentItem: Identifiable {
    let id: String
    let component: AVAudioUnitComponent

    var name: String {
      component.name
    }

    var manufacturerName: String {
      component.manufacturerName
    }
  }

  struct AudioOutputDevice: Identifiable, Equatable, Hashable {
    let id: AudioDeviceID
    let name: String

    static func == (lhs: AudioOutputDevice, rhs: AudioOutputDevice) -> Bool {
      lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
      hasher.combine(id)
    }
  }

  @Published private(set) var components: [AUComponentItem] = []
  @Published private(set) var selectedComponentID: String?
  @Published private(set) var isEngineRunning = false
  @Published private(set) var status = "Idle"
  @Published private(set) var midiSources: [MIDIManager.MIDISource] = []
  @Published var selectedMIDISource: MIDIManager.MIDISource?
  @Published private(set) var audioOutputDevices: [AudioOutputDevice] = []
  @Published var selectedAudioOutputDevice: AudioOutputDevice?
  @Published private(set) var pluginViewController: NSViewController?
  @Published var isShowingPluginUI = false

  private let engine = AVAudioEngine()
  private var currentUnit: AVAudioUnit?
  private var pluginWindow: NSWindow?
  private var pluginWindowDelegate: PluginWindowDelegate?
  private let midiManager = MIDIManager()

  init() {
    midiManager.onSourcesChanged = { [weak self] sources in
      Task { @MainActor in
        self?.midiSources = sources
        // Auto-select first source if none selected
        if self?.selectedMIDISource == nil, let firstSource = sources.first {
          self?.selectedMIDISource = firstSource
          self?.midiManager.selectSource(firstSource)
        }
      }
    }
    loadAvailableComponents()
    refreshAudioOutputDevices()
    midiSources = midiManager.sources
    if let firstSource = midiSources.first {
      selectedMIDISource = firstSource
      midiManager.selectSource(firstSource)
    }
  }

  func loadAvailableComponents() {
    let description = AudioComponentDescription(
      componentType: kAudioUnitType_MusicDevice,
      componentSubType: 0,
      componentManufacturer: 0,
      componentFlags: 0,
      componentFlagsMask: 0
    )

    let manager = AVAudioUnitComponentManager.shared()
    let found = manager.components(matching: description)
    let items =
      found
      .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
      .map { AUComponentItem(id: componentIdentifier($0), component: $0) }

    components = items
    status = "Found \(items.count) instruments"
  }

  func select(component item: AUComponentItem) {
    selectedComponentID = item.id
    status = "Loading \(item.name)..."
    loadAudioUnit(component: item.component)
  }

  func isSelected(_ item: AUComponentItem) -> Bool {
    selectedComponentID == item.id
  }

  private func loadAudioUnit(component: AVAudioUnitComponent) {
    stopEngineAndDetachUnit()
    Task { @MainActor in
      do {
        let unit = try await AVAudioUnit.instantiate(
          with: component.audioComponentDescription,
          options: []
        )
        configureEngine(with: unit)
        loadPluginUI(for: unit)
      } catch {
        status = "Load failed: \(error.localizedDescription)"
      }
    }
  }

  private func configureEngine(with unit: AVAudioUnit) {
    engine.attach(unit)
    let format = unit.outputFormat(forBus: 0)
    engine.connect(unit, to: engine.mainMixerNode, format: format)

    // Configure audio output device if selected
    if let outputDevice = selectedAudioOutputDevice {
      configureAudioOutputDevice(outputDevice)
    }

    engine.prepare()

    do {
      try engine.start()
      isEngineRunning = true
      status = "Running \(unit.name)"
      currentUnit = unit
      midiManager.setMidiEventBlock(unit.auAudioUnit.scheduleMIDIEventBlock)
    } catch {
      status = "Engine start failed: \(error.localizedDescription)"
      isEngineRunning = false
    }
  }

  private func configureAudioOutputDevice(_ device: AudioOutputDevice) {
    // Set the default output device using CoreAudio
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDefaultOutputDevice,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )

    var deviceID = device.id
    let status = AudioObjectSetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      UInt32(MemoryLayout<AudioDeviceID>.size),
      &deviceID
    )

    if status != noErr {
      self.status = "Failed to set output device: \(status)"
    }
  }

  func refreshAudioOutputDevices() {
    var propertySize: UInt32 = 0
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )

    var status = AudioObjectGetPropertyDataSize(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &propertySize
    )

    guard status == noErr else {
      audioOutputDevices = []
      return
    }

    let deviceCount = Int(propertySize) / MemoryLayout<AudioDeviceID>.size
    var deviceIDs = [AudioDeviceID](repeating: 0, count: deviceCount)

    status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &propertySize,
      &deviceIDs
    )

    guard status == noErr else {
      audioOutputDevices = []
      return
    }

    var outputDevices: [AudioOutputDevice] = []
    for deviceID in deviceIDs {
      // Check if device has output streams
      var address = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyStreams,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
      )

      var propertySize: UInt32 = 0
      status = AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &propertySize)
      guard status == noErr, propertySize > 0 else { continue }

      // Get device name
      address.mSelector = kAudioDevicePropertyDeviceNameCFString
      propertySize = UInt32(MemoryLayout<CFString>.size)
      var name: Unmanaged<CFString>?

      status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &propertySize, &name)
      if status == noErr, let name {
        let deviceName = name.takeRetainedValue() as String
        outputDevices.append(AudioOutputDevice(id: deviceID, name: deviceName))
      }
    }

    audioOutputDevices = outputDevices.sorted { $0.name < $1.name }

    // Auto-select default device if none selected
    if selectedAudioOutputDevice == nil {
      var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
      )
      var defaultDeviceID: AudioDeviceID = 0
      var propertySize = UInt32(MemoryLayout<AudioDeviceID>.size)

      status = AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject),
        &address,
        0,
        nil,
        &propertySize,
        &defaultDeviceID
      )

      if status == noErr,
        let defaultDevice = outputDevices.first(where: { $0.id == defaultDeviceID })
      {
        selectedAudioOutputDevice = defaultDevice
      } else if let firstDevice = outputDevices.first {
        selectedAudioOutputDevice = firstDevice
      }
    }
  }

  func selectMIDISource(_ source: MIDIManager.MIDISource?) {
    selectedMIDISource = source
    midiManager.selectSource(source)
  }

  func selectAudioOutputDevice(_ device: AudioOutputDevice?) {
    selectedAudioOutputDevice = device
    // Restart engine if running to apply new output device
    if isEngineRunning, let unit = currentUnit {
      stopEngineAndDetachUnit()
      configureEngine(with: unit)
    } else if let device = device {
      configureAudioOutputDevice(device)
    }
  }

  nonisolated func cleanup() {
    // Ensure cleanup runs on main thread
    if Thread.isMainThread {
      MainActor.assumeIsolated {
        stopEngineAndDetachUnit()
      }
    } else {
      DispatchQueue.main.sync {
        MainActor.assumeIsolated {
          stopEngineAndDetachUnit()
        }
      }
    }
  }

  @MainActor
  private func stopEngineAndDetachUnit() {
    closePluginWindow()
    pluginViewController = nil
    isShowingPluginUI = false
    midiManager.setMidiEventBlock(nil)
    engine.stop()
    if let unit = currentUnit {
      engine.disconnectNodeInput(unit)
      engine.detach(unit)
      currentUnit = nil
    }
    isEngineRunning = false
  }

  private func componentIdentifier(_ component: AVAudioUnitComponent) -> String {
    let desc = component.audioComponentDescription
    return "\(desc.componentType)-\(desc.componentSubType)-\(desc.componentManufacturer)"
  }

  private func loadPluginUI(for unit: AVAudioUnit) {
    closePluginWindow()
    pluginViewController = nil
    isShowingPluginUI = false
    let unitName = unit.name
    unit.auAudioUnit.requestViewController { [weak self] viewController in
      Task { @MainActor in
        guard let self = self else { return }
        if let viewController = viewController {
          self.pluginViewController = viewController
          self.openPluginWindow(with: viewController, title: unitName)
          self.isShowingPluginUI = true
          self.status = "Showing \(unitName) UI"
        } else {
          self.status = "No UI available for \(unitName)"
        }
      }
    }
  }

  private func openPluginWindow(with viewController: NSViewController, title: String) {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = title
    window.contentViewController = viewController
    window.center()
    window.makeKeyAndOrderFront(nil)
    window.isReleasedWhenClosed = false
    let delegate = PluginWindowDelegate { [weak self] in
      self?.closePluginWindow()
    }
    window.delegate = delegate
    pluginWindowDelegate = delegate
    pluginWindow = window
  }

  private func closePluginWindow() {
    // Remove delegate first to prevent infinite recursion
    pluginWindow?.delegate = nil
    pluginWindowDelegate = nil
    pluginWindow?.close()
    pluginWindow = nil
    isShowingPluginUI = false
  }
}

private class PluginWindowDelegate: NSObject, NSWindowDelegate {
  let onClose: () -> Void

  init(onClose: @escaping () -> Void) {
    self.onClose = onClose
  }

  func windowWillClose(_ notification: Notification) {
    onClose()
  }
}
