/// Le moteur Swift contre les vecteurs partagés du contrat v1 — le même
/// fichier que server-sdk (Node) et :core (Kotlin). Un cas qui échoue = une
/// divergence de contrat entre runtimes.
import Foundation
import Testing
@testable import FlowConsentCore

struct ContractFixturesTests {

    @Test func allContractV1Fixtures() throws {
        let url = try #require(Bundle.module.url(forResource: "v1", withExtension: "json"))
        let fixtures = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        )
        let nowDefault = try #require(fixtures["now_ms_default"] as? NSNumber).int64Value
        let cases = try #require(fixtures["cases"] as? [[String: Any]])
        #expect(cases.count >= 15, Comment("jeu de fixtures suspicieusement court"))

        for fixtureCase in cases {
            let name = fixtureCase["name"] as? String ?? "?"
            let input = try #require(fixtureCase["input"] as? [String: Any])
            let opts = input["options"] as? [String: Any] ?? [:]
            let expected = try #require(fixtureCase["expected"] as? [String: Any])

            let nowMs = (opts["nowMs"] as? NSNumber)?.int64Value ?? nowDefault
            let decision = ConsentContract.parse(
                input["cookie"] as? String,
                options: ReadConsentOptions(
                    maxAgeDays: (opts["maxAgeDays"] as? NSNumber)?.intValue ?? 395,
                    gpc: (opts["gpc"] as? Bool) ?? false,
                    expectedConfigHash: opts["expectedConfigHash"] as? String,
                    nowMs: { nowMs }
                )
            )

            #expect(decision.reason.rawValue == expected["reason"] as? String, Comment("[\(name)] reason"))
            #expect(decision.hasValidConsent == expected["hasValidConsent"] as? Bool, Comment("[\(name)] hasValidConsent"))

            let expAllowed = try #require(expected["allowed"] as? [String: Bool])
            for (key, value) in expAllowed {
                #expect(decision.allowed[key] == value, Comment("[\(name)] allowed.\(key)"))
                #expect(decision.can(key) == value, Comment("[\(name)] can('\(key)')"))
            }

            let expServices = try #require(expected["services"] as? [String: Bool])
            #expect(decision.services.count == expServices.count, Comment("[\(name)] services (exhaustif)"))
            for (key, value) in expServices {
                #expect(decision.services[key] == value, Comment("[\(name)] services.\(key)"))
            }

            if let visitorId = expected["visitorId"] as? String {
                #expect(decision.visitorId == visitorId, Comment("[\(name)] visitorId"))
            }
            if let configHash = expected["configHash"] as? String {
                #expect(decision.configHash == configHash, Comment("[\(name)] configHash"))
            }
        }
    }

    @Test func attDoctrine() {
        // Marketing accepté -> le prompt ATT devient pertinent ; refus -> jamais.
        let accepted = ConsentContract.parse(
            #"{"accepted":true,"preferences":{"analytics":true,"marketing":true},"configHash":"cafe1234","timestamp":1784436000000}"#,
            options: ReadConsentOptions(nowMs: { 1785300000000 })
        )
        #expect(ConsentContract.shouldRequestATT(accepted))
        #expect(!ConsentContract.shouldRequestATT(ConsentContract.parse(nil)))
    }
}
