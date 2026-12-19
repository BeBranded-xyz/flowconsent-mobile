/// Affichage SwiftUI de l'écran de consentement. Toute la logique est dans
/// `ConsentScreenContent` (testée) ; ici, seulement la mise en page.
///
///     // Le plus court : l'écran s'affiche seul là où la loi l'exige.
///     ContentView().flowConsentSheet()
///
///     // Ou à la demande (lien « Gérer mes cookies » des réglages) :
///     .sheet(isPresented: $showPrivacy) { FlowConsentView(config: remote.raw) }
#if canImport(SwiftUI)
import SwiftUI
import FlowConsentCore

@available(iOS 15.0, macOS 12.0, *)
public struct FlowConsentView: View {
    private let content: ConsentScreenContent
    private let onDone: (ConsentDecision) -> Void
    @State private var customizing = false
    @State private var choice: [ConsentCategory: Bool]
    @Environment(\.openURL) private var openURL

    /// - Parameters:
    ///   - config: `RemoteConfig.raw` (ou `[:]` : textes intégrés).
    ///   - onDone: appelé après l'enregistrement du choix.
    public init(config: [String: Any], onDone: @escaping (ConsentDecision) -> Void = { _ in }) {
        let content = ConsentScreenContent(config: config)
        self.content = content
        self.onDone = onDone
        // Rien de coché d'avance, même pour une catégorie déjà acceptée :
        // l'écran recueille un choix, il ne le présume pas.
        _choice = State(initialValue: content.choice(acceptAll: false))
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(content.texts.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(content.texts.description).font(.body)
                if let url = content.privacyPolicyURL {
                    Button(content.texts.privacyPolicy) { openURL(url) }.font(.footnote)
                }

                if customizing {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(content.texts.necessary, systemImage: "lock").font(.subheadline)
                        ForEach(content.categories, id: \.self) { category in
                            Toggle(content.texts.categories[category] ?? category.rawValue, isOn: binding(category))
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Accepter et refuser : même style, même taille, même niveau.
                HStack(spacing: 12) {
                    actionButton(content.texts.rejectAll) { finish(content.choice(acceptAll: false)) }
                    actionButton(content.texts.acceptAll) { finish(content.choice(acceptAll: true)) }
                }
                if customizing {
                    actionButton(content.texts.save) { finish(choice) }
                } else {
                    Button(content.texts.customize) { customizing = true }
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .environment(\.locale, Locale(identifier: content.texts.language))
    }

    private func binding(_ category: ConsentCategory) -> Binding<Bool> {
        Binding(get: { choice[category] ?? false }, set: { choice[category] = $0 })
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity).padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
    }

    private func finish(_ choice: [ConsentCategory: Bool]) {
        onDone(content.apply(choice))
    }
}

@available(iOS 15.0, macOS 12.0, *)
private struct FlowConsentSheetModifier: ViewModifier {
    let debugCountry: String?
    @State private var config: [String: Any]?
    @State private var presented = false

    func body(content: Content) -> some View {
        content
            .task {
                // Config injoignable : écran quand même si aucun choix valide
                // (shouldShowConsentScreen se replie sur « afficher »).
                let remote = try? await FlowConsent.fetchRemoteConfig(debugCountry: debugCountry)
                config = remote?.raw ?? [:]
                presented = FlowConsent.shouldShowConsentScreen()
            }
            .sheet(isPresented: $presented) {
                FlowConsentView(config: config ?? [:]) { _ in presented = false }
                    .interactiveDismissDisabledIfAvailable()
            }
    }
}

@available(iOS 15.0, macOS 12.0, *)
private extension View {
    /// Fermer la feuille d'un geste ne vaut ni acceptation ni refus : le
    /// visiteur doit choisir (il peut toujours refuser en un clic).
    @ViewBuilder func interactiveDismissDisabledIfAvailable() -> some View {
        interactiveDismissDisabled(true)
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension View {
    /// Affiche l'écran de consentement au lancement si la juridiction du
    /// visiteur l'exige et qu'aucun choix valide n'existe. À poser une fois,
    /// sur la vue racine, après `FlowConsent.configure(...)`.
    func flowConsentSheet(debugCountry: String? = nil) -> some View {
        modifier(FlowConsentSheetModifier(debugCountry: debugCountry))
    }
}
#endif
