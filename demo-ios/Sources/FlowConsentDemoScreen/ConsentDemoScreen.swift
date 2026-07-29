/// Écran de recueil de consentement d'exemple (cadrage §4 point 5) : SwiftUI
/// natif, simple, à copier dans votre app et adapter à votre design system.
/// Il consomme FlowConsentCore via DemoConsentStore (glue à remplacer par la
/// façade iOS quand elle sera publiée).
///
/// Critères de succès démontrés (§10 du cadrage) :
///  1. premier lancement → `reason == no_cookie` (le « no_record » du cadrage)
///     et consent map Google entièrement `denied` ;
///  2/3. refus / acceptation → preuve `POST /track`
///     (`collectionMethod: mobile-sdk`, `platform: ios`) ;
///  4. config changée → `version_mismatch` → l'écran redemande ;
///  5. doctrine ATT : le bouton ATT n'est actif que quand
///     `shouldRequestATT()` rend true, c.-à-d. après acceptation marketing —
///     et c'est l'app qui déclenche le prompt, jamais le SDK.
import SwiftUI
import FlowConsentCore
#if os(iOS) && canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

public struct ConsentDemoScreen: View {
    @StateObject private var store: DemoConsentStore
    @State private var customize = false
    @State private var analytics = false
    @State private var marketing = false
    @State private var preferencesCat = false
    @State private var attOutcome: String?

    /// Remplacez par la licence de votre bannière et l'URL de son Worker
    /// (https://<licence>.consent.flowconsent.com). Avec les valeurs de démo,
    /// GET /config échoue proprement et l'écran reste fonctionnel.
    public init(
        licenseCode: String = "demo-license",
        workerUrl: URL = URL(string: "https://demo-license.consent.flowconsent.com")!
    ) {
        _store = StateObject(wrappedValue: DemoConsentStore(licenseCode: licenseCode, workerUrl: workerUrl))
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                decisionCard
                googleConsentCard
                choiceButtons
                if customize { customizePanel }
                attSection
                if let proof = store.lastProof {
                    Text("Preuve envoyée : \(proof) — visible dans le Consent Registry, webhooks déclenchés côté serveur.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Button("Réinitialiser (rejouer le premier lancement)") {
                    store.clear()
                    attOutcome = nil
                }
                .font(.footnote)
            }
            .padding(20)
        }
        .task { await store.fetchRemoteConfig() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Vos données, votre choix").font(.title2).bold()
            Text(
                "Cette app d'exemple utilise le SDK FlowConsent pour recueillir votre "
                    + "consentement, l'appliquer aux SDK tiers (Google Consent Mode) et en "
                    + "conserver la preuve. Tant que vous n'avez pas choisi, tout est refusé."
            )
            .font(.callout)
        }
    }

    private var decisionCard: some View {
        card("Décision courante") {
            // Au premier lancement : no_cookie — le « no_record » du cadrage
            // (aucun enregistrement, le visiteur n'a pas encore choisi).
            Text("reason = \(store.decision.reason.rawValue)")
            Text("hasValidConsent = \(store.decision.hasValidConsent ? "true" : "false")")
            if let hash = store.decision.configHash { Text("configHash (choix) = \(hash)") }
            if let remote = store.remoteConfigHash { Text("config_hash (distant) = \(remote)") }
            if let error = store.configError {
                Text("GET /config indisponible (\(error)) — licence de démo, re-consentement par config_hash inactif")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            Divider()
            ForEach(store.decision.allowed.sorted(by: { $0.key < $1.key }), id: \.key) { category, allowed in
                Text("\(allowed ? "✓" : "✗")  \(category)")
            }
        }
    }

    private var googleConsentCard: some View {
        // Même mapping que la bannière web et Android : analytics →
        // analytics_storage ; marketing → ad_storage + ad_user_data +
        // ad_personalization. Dans une vraie app, passer ce map à
        // Analytics.setConsent(...) (Firebase) au démarrage — avant tout
        // logEvent — puis après chaque choix. La démo n'embarque pas Firebase :
        // elle affiche le map (entièrement `denied` avant tout choix).
        card("Google Consent Mode") {
            let map = ConsentContract.toGoogleConsentMap(store.decision)
            ForEach(map.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                Text("\(key) = \(value)")
            }
        }
    }

    private var choiceButtons: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button("Tout accepter") { choose(analytics: true, marketing: true, preferences: true) }
                    .buttonStyle(.borderedProminent)
                Button("Tout refuser") { choose(analytics: false, marketing: false, preferences: false) }
                    .buttonStyle(.bordered)
            }
            Button("Personnaliser") { customize.toggle() }
                .font(.callout)
        }
    }

    private var customizePanel: some View {
        card("Personnaliser") {
            Toggle("Fonctionnel (toujours actif)", isOn: .constant(true)).disabled(true)
            Toggle("Mesure d'audience (analytics)", isOn: $analytics)
            Toggle("Marketing", isOn: $marketing)
            Toggle("Préférences", isOn: $preferencesCat)
            Button("Enregistrer mes choix") {
                choose(analytics: analytics, marketing: marketing, preferences: preferencesCat)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    /// Doctrine ATT (§5) : RGPD d'abord, ATT ensuite, et seulement si le
    /// marketing a été accepté. `shouldRequestATT()` encapsule la règle ; le
    /// SDK ne déclenche jamais le prompt — c'est ce bouton (l'app) qui le fait.
    private var attSection: some View {
        card("App Tracking Transparency") {
            let should = ConsentContract.shouldRequestATT(store.decision)
            Text("shouldRequestATT() = \(should ? "true" : "false")")
            Text(
                should
                    ? "Marketing accepté : l'app peut maintenant présenter le prompt ATT."
                    : "Prompt ATT non justifié : le marketing n'a pas été accepté (RGPD d'abord)."
            )
            .font(.footnote)
            .foregroundColor(.secondary)
            Button("Présenter le prompt ATT") { requestATT() }
                .disabled(!should)
            if let outcome = attOutcome {
                Text(outcome).font(.footnote)
            }
        }
    }

    private func choose(analytics: Bool, marketing: Bool, preferences: Bool) {
        // Stocke le contrat v1 et envoie la preuve à POST /track (critères 2-3).
        store.setConsent(analytics: analytics, marketing: marketing, preferences: preferences)
        customize = false
        // ← ici, dans une vraie app : Analytics.setConsent(
        //       ConsentContract.toGoogleConsentMap(store.decision)) — cf. README.
    }

    private func requestATT() {
        #if os(iOS) && canImport(AppTrackingTransparency)
        // Nécessite NSUserTrackingUsageDescription dans l'Info.plist de l'app.
        ATTrackingManager.requestTrackingAuthorization { status in
            Task { @MainActor in
                if status == .authorized {
                    attOutcome = "ATT autorisé."
                } else {
                    // Refus ATT ⇒ marketing forcé à false dans le contrat local.
                    store.forceMarketingOff()
                    attOutcome = "ATT refusé → marketing repassé à false (doctrine §5)."
                }
            }
        }
        #else
        attOutcome = "Le prompt ATT n'existe que sur iOS (build macOS de CI)."
        #endif
    }

    @ViewBuilder
    private func card(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.gray.opacity(0.12))
        .cornerRadius(12)
    }
}
