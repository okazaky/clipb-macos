import AppIntents
import Defaults

struct Clear: AppIntent, CustomIntentMigratedAppIntent {
  static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
  static let intentClassName = "ClearIntent"

  static var title: LocalizedStringResource = "Clear Clipboard History"
  static var description = IntentDescription("Clears all clipb clipboard history except for pinned items.")

  static var parameterSummary: some ParameterSummary {
    Summary("Clear Clipboard History")
  }

  func perform() async throws -> some IntentResult {
    if !Defaults[.suppressClearAlert] {
      try await requestConfirmation()
    }

    await AppState.shared.history.clear()
    return .result()
  }
}
