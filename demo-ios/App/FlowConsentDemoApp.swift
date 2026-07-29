// Point d'entrée d'app à COPIER dans un projet Xcode — ce fichier est
// volontairement hors compilation SPM (il vit hors de Sources/) : un @main
// d'app iOS ne se vérifie pas en CI sans projet Xcode ni simulateur.
//
// Mise en route (2 minutes) :
//  1. Xcode > File > New > Project… > iOS > App (SwiftUI).
//  2. File > Add Package Dependencies… > Add Local… > choisir le dossier
//     demo-ios/ du repo (il tire FlowConsentCore par chemin).
//  3. Remplacer le fichier App généré par celui-ci.
//  4. Target > Info : ajouter NSUserTrackingUsageDescription (texte affiché
//     par le prompt ATT) — sans cette clé, requestTrackingAuthorization
//     rend .denied sans afficher de prompt.
import SwiftUI
import FlowConsentDemoScreen

@main
struct FlowConsentDemoApp: App {
    var body: some Scene {
        WindowGroup {
            // Remplacer par la licence de votre bannière et l'URL de son Worker.
            ConsentDemoScreen(
                licenseCode: "demo-license",
                workerUrl: URL(string: "https://demo-license.consent.flowconsent.com")!
            )
        }
    }
}
