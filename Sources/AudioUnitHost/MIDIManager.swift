import AudioToolbox
import CoreMIDI
import Foundation

final class MIDIManager {
  typealias MIDIEventBlock = AUScheduleMIDIEventBlock

  struct MIDISource: Identifiable, Equatable, Hashable {
    let id: MIDIEndpointRef
    let name: String

    static func == (lhs: MIDISource, rhs: MIDISource) -> Bool {
      lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
      hasher.combine(id)
    }
  }

  private var client = MIDIClientRef()
  private var inputPort = MIDIPortRef()
  private var sourceRefs: [MIDIEndpointRef] = []
  private var selectedSourceRef: MIDIEndpointRef?
  private var midiEventBlock: MIDIEventBlock?

  var onSourcesChanged: (([MIDISource]) -> Void)?

  init() {
    MIDIClientCreateWithBlock("AUHostMIDIClient" as CFString, &client) { _ in
    }

    MIDIInputPortCreateWithBlock(client, "AUHostInputPort" as CFString, &inputPort) {
      [weak self] packetList, _ in
      self?.handle(packetList: packetList)
    }

    refreshSources()
  }

  deinit {
    if inputPort != 0 {
      MIDIPortDispose(inputPort)
    }
    if client != 0 {
      MIDIClientDispose(client)
    }
  }

  var sources: [MIDISource] {
    sourceRefs.map { MIDISource(id: $0, name: sourceName(for: $0)) }
  }

  var sourceNames: [String] {
    sourceRefs.map { sourceName(for: $0) }
  }

  func setMidiEventBlock(_ block: MIDIEventBlock?) {
    midiEventBlock = block
  }

  func selectSource(_ source: MIDISource?) {
    // Disconnect currently selected source
    if let currentSource = selectedSourceRef {
      MIDIPortDisconnectSource(inputPort, currentSource)
    }

    selectedSourceRef = source?.id

    // Connect new source if provided
    if let sourceRef = source?.id {
      MIDIPortConnectSource(inputPort, sourceRef, nil)
    }
  }

  func refreshSources() {
    // Disconnect all sources
    sourceRefs.forEach { MIDIPortDisconnectSource(inputPort, $0) }
    if let selected = selectedSourceRef {
      MIDIPortDisconnectSource(inputPort, selected)
    }
    sourceRefs.removeAll()
    selectedSourceRef = nil

    let sourceCount = MIDIGetNumberOfSources()
    guard sourceCount > 0 else {
      onSourcesChanged?(sources)
      return
    }

    for index in 0..<sourceCount {
      let source = MIDIGetSource(index)
      sourceRefs.append(source)
    }

    onSourcesChanged?(sources)
  }

  private func handle(packetList: UnsafePointer<MIDIPacketList>) {
    guard let midiEventBlock else { return }

    var packet = packetList.pointee.packet
    for _ in 0..<packetList.pointee.numPackets {
      let length = Int(packet.length)
      if length > 0 {
        withUnsafeBytes(of: &packet.data) { rawBuffer in
          let byteBuffer = rawBuffer.bindMemory(to: UInt8.self)
          if let baseAddress = byteBuffer.baseAddress {
            // Use AUEventSampleTimeImmediate (-1) instead of 0 for proper MIDI scheduling
            // Some plugins (like MONTAGE) require immediate scheduling rather than sampleTime 0
            let sampleTime: AUEventSampleTime = AUEventSampleTimeImmediate
            midiEventBlock(sampleTime, 0, length, baseAddress)
          }
        }
      }
      packet = MIDIPacketNext(&packet).pointee
    }
  }

  private func sourceName(for endpoint: MIDIEndpointRef) -> String {
    var name: Unmanaged<CFString>?
    let status = MIDIObjectGetStringProperty(endpoint, kMIDIPropertyName, &name)
    if status == noErr, let name {
      return name.takeRetainedValue() as String
    }
    return "Unknown Source"
  }
}
