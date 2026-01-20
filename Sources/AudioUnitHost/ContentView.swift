import SwiftUI

struct ContentView: View {
  @EnvironmentObject private var hostModel: AudioUnitHostModel

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("AudioUnit Instruments")
        .font(.headline)

      List(hostModel.components) { item in
        Button {
          hostModel.select(component: item)
        } label: {
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text(item.name)
              Text(item.manufacturerName)
                .font(.caption)
                .foregroundColor(.secondary)
            }
            Spacer()
            if hostModel.isSelected(item) {
              Image(systemName: "checkmark")
            }
          }
        }
        .buttonStyle(.plain)
      }
      .frame(minHeight: 200, maxHeight: .infinity)

      Divider()

      VStack(alignment: .leading, spacing: 8) {
        Text("MIDI Input Device")
          .font(.subheadline)
          .foregroundColor(.secondary)

        Picker(
          "MIDI Input",
          selection: Binding(
            get: { hostModel.selectedMIDISource },
            set: { hostModel.selectMIDISource($0) }
          )
        ) {
          Text("None").tag(nil as MIDIManager.MIDISource?)
          ForEach(hostModel.midiSources) { source in
            Text(source.name).tag(source as MIDIManager.MIDISource?)
          }
        }
        .pickerStyle(.menu)
      }

      VStack(alignment: .leading, spacing: 8) {
        Text("Audio Output Device")
          .font(.subheadline)
          .foregroundColor(.secondary)

        Picker(
          "Audio Output",
          selection: Binding(
            get: { hostModel.selectedAudioOutputDevice },
            set: { hostModel.selectAudioOutputDevice($0) }
          )
        ) {
          Text("System Default").tag(nil as AudioUnitHostModel.AudioOutputDevice?)
          ForEach(hostModel.audioOutputDevices) { device in
            Text(device.name).tag(device as AudioUnitHostModel.AudioOutputDevice?)
          }
        }
        .pickerStyle(.menu)
      }

      Divider()

      Text("Selected: \(selectedName)")
      Text("Engine: \(hostModel.isEngineRunning ? "Running" : "Stopped")")
      Text(hostModel.status)
        .font(.caption)
        .foregroundColor(.secondary)
    }
    .padding()
    .frame(
      minWidth: 520, idealWidth: 520, maxWidth: .infinity, minHeight: 420, idealHeight: 600,
      maxHeight: .infinity, alignment: .topLeading
    )
  }

  private var selectedName: String {
    guard let selectedID = hostModel.selectedComponentID else {
      return "None"
    }
    if let item = hostModel.components.first(where: { $0.id == selectedID }) {
      return item.name
    }
    return "Unknown"
  }
}
