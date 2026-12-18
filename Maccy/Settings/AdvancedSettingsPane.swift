import SwiftUI
import Defaults

struct AdvancedSettingsPane: View {
  // These two lines are shell commands the user is meant to copy and run before copying a
  // password. They are built here instead of coming from the localized strings files because
  // several upstream translations translated the command itself (`defaults write` rendered in
  // Bengali and Tamil) or put the `#` at the end of the comment (Arabic), which makes the
  // pasted line fail silently and the secret gets recorded anyway.
  // Building them in code also keeps the bundle identifier out of 37 vendored .strings files,
  // so those stay byte-identical to upstream.
  private var bundleIdentifier: String {
    Bundle.main.bundleIdentifier ?? "io.github.okazaky.clipb"
  }

  private var turnOffShellScript: String {
    """
    defaults write \(bundleIdentifier) ignoreEvents true
    # copy data
    defaults write \(bundleIdentifier) ignoreEvents false
    """
  }

  private var turnOffNextShellScript: String {
    """
    defaults write \(bundleIdentifier) ignoreOnlyNextEvent true
    # copy data
    """
  }

  var body: some View {
    VStack(alignment: .leading) {
      Defaults.Toggle(key: .ignoreEvents) {
        Text("TurnOff", tableName: "AdvancedSettings")
      }
      Text("TurnOffDescription", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
      Text(verbatim: turnOffShellScript)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .font(.system(size: 11, design: .monospaced))
        .controlSize(.small)
        .padding(.vertical, 2)
      Text("TurnOffViaMenuIconDescription", tableName: "AdvancedSettings")
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .controlSize(.small)
      Text(verbatim: turnOffNextShellScript)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.gray)
        .font(.system(size: 11, design: .monospaced))
        .controlSize(.small)
        .padding(.vertical, 2)

      Divider()

      Defaults.Toggle(key: .clearOnQuit) {
        Text("ClearHistoryOnQuit", tableName: "AdvancedSettings")
      }.help(Text("ClearHistoryOnQuitTooltip", tableName: "AdvancedSettings"))

      Defaults.Toggle(key: .clearSystemClipboard) {
        Text("ClearSystemClipboard", tableName: "AdvancedSettings")
      }.help(Text("ClearSystemClipboardTooltip", tableName: "AdvancedSettings"))
    }
    .frame(minWidth: 350, maxWidth: 450)
    .padding()
  }
}

#Preview {
  AdvancedSettingsPane()
    .environment(\.locale, .init(identifier: "en"))
}
