import Foundation
import Testing

@testable import IntrospectionSDK

private func page(_ records: String...) -> String {
    #"{"records": [\#(records.joined(separator: ","))], "count": \#(records.count), "total_count": null, "next": null}"#
}

private func strictClient(_ transport: MockTransport) -> HTTPClient {
    var options = HTTPClient.Options()
    options.strictSchema = true
    return HTTPClient(baseURL: URL(string: "https://cp.test")!, transport: transport, options: options)
}

@Suite struct WorkloadGrantTests {
    @Test func anApplicationDecodesItsAssertionProfileStrictly() async throws {
        let json = page(
            #"{"id": "app-1", "name": "platform", "application_type": "jwks", "assertion_profile": "typed"}"#,
            #"{"id": "app-2", "name": "legacy", "application_type": "spa", "assertion_profile": null}"#,
            #"{"id": "app-3", "name": "older-server", "application_type": "spa"}"#)
        let applications = ApplicationsAPI(http: strictClient(MockTransport(json: json)))
        let records = try await applications.list().firstPage().records
        #expect(records.map(\.assertionProfile) == [.typed, nil, nil])
    }

    @Test func aWagIdpDecodesItsGrantProfileAndClaimsStrictly() async throws {
        let json = page(
            #"""
            {"id": "idp-1", "application_id": "app-1", "idp_provider": "generic", "issuer": "https://platform.example",
             "audience_client_id": "app_123", "grant_profile": "wag", "tenant_claim": "tenant", "tenant_value": "acme",
             "required_claims": {"workload": "agent"}}
            """#,
            #"""
            {"id": "idp-2", "application_id": "app-1", "issuer": "https://acme.okta.com", "grant_profile": null,
             "tenant_claim": null, "tenant_value": null, "required_claims": null}
            """#,
            #"{"id": "idp-3", "application_id": "app-1", "issuer": "https://acme.okta.com"}"#)
        let applications = ApplicationsAPI(http: strictClient(MockTransport(json: json)))
        let idps = try await applications.idps.list("app-1").firstPage().records
        #expect(idps.map(\.grantProfile) == [.wag, nil, nil])
        #expect(idps.map(\.tenantClaim) == ["tenant", nil, nil])
        #expect(idps.map(\.tenantValue) == ["acme", nil, nil])
        #expect(idps.map(\.requiredClaims) == [["workload": "agent"], nil, nil])
    }

    @Test func aWorkloadGrantConnectorDecodesStrictly() async throws {
        let json = page(
            #"""
            {"id": "con-1", "name": "Partner", "provider": "partner", "auth_mode": "workload_grant", "application_id": "app-1",
             "assertion_audience": "https://as.partner.example", "assertion_algorithm": "ML-DSA-65",
             "api_hosts": ["api.partner.example"]}
            """#,
            #"{"id": "con-2", "name": "Slack", "provider": "slack", "auth_mode": "oauth_stored", "assertion_algorithm": null}"#,
            #"{"id": "con-3", "name": "Older", "provider": "github", "auth_mode": "identity_assertion"}"#)
        let connectors = ConnectorsAPI(http: strictClient(MockTransport(json: json)))
        let records = try await connectors.list().firstPage().records
        #expect(records.map(\.authMode) == [.workloadGrant, .oauthStored, .identityAssertion])
        #expect(records.map(\.assertionAlgorithm) == [.mlDsa65, nil, nil])
    }

    @Test func requestsSendTheWorkloadGrantFieldsOnlyWhenSet() async throws {
        let transport = MockTransport { request, _ in
            switch request.url.path {
            case let path where path.hasSuffix("/idps"): return .response(.json(#"{"id": "idp-1"}"#, status: 201))
            case let path where path.hasPrefix("/v1/connectors"): return .response(.json(#"{"id": "con-1"}"#, status: 201))
            default: return .response(.json(#"{"id": "app-1"}"#))
            }
        }
        let client = makeClient(transport)

        var update = ApplicationUpdate()
        update.assertionProfile = .typed
        _ = try await client.applications.update("app-1", update)
        #expect(transport.last?.json == ["assertion_profile": "typed"])
        _ = try await client.applications.update("app-1", ApplicationUpdate(name: "web"))
        #expect(transport.last?.json == ["name": "web"])

        var idp = ApplicationIdpCreate(issuer: "https://platform.example", audienceClientId: "app_123")
        idp.grantProfile = .wag
        idp.tenantClaim = "tenant"
        idp.tenantValue = "acme"
        idp.requiredClaims = ["workload": "agent"]
        _ = try await client.applications.idps.create("app-1", idp)
        #expect(
            transport.last?.json == [
                "issuer": "https://platform.example", "audience_client_id": "app_123", "grant_profile": "wag",
                "tenant_claim": "tenant", "tenant_value": "acme", "required_claims": ["workload": "agent"],
            ])
        _ = try await client.applications.idps.create("app-1", ApplicationIdpCreate(issuer: "https://acme.okta.com"))
        #expect(transport.last?.json == ["issuer": "https://acme.okta.com"])

        var connector = ConnectorCreate(
            name: "Partner", provider: "partner", authMode: .workloadGrant, apiHosts: ["api.partner.example"],
            applicationId: "app-1", assertionAudience: "https://as.partner.example")
        connector.assertionAlgorithm = .es384
        _ = try await client.connectors.create(connector)
        #expect(
            transport.last?.json == [
                "name": "Partner", "provider": "partner", "auth_mode": "workload_grant", "api_hosts": ["api.partner.example"],
                "application_id": "app-1", "assertion_audience": "https://as.partner.example", "assertion_algorithm": "ES384",
            ])
    }
}
