import Foundation
import Testing

@testable import IntrospectionSDK

@Suite struct WebsiteLoginTests {
    @Test func websiteSignInFields() throws {
        let app = try JSONDecoder().decode(
            ConnectorApp.self,
            from: Data(
                #"""
                {"slug": "example", "name": "Example", "signed_in_url": "https://example.test/home",
                 "sign_out_url": "https://example.test/logout", "sessions_url": "https://example.test/sessions",
                 "sign_in_hosts": ["login.example.test"], "domains": ["example.test"]}
                """#.utf8))
        #expect(app.signedInUrl == "https://example.test/home")
        #expect(app.signOutUrl == "https://example.test/logout")
        #expect(app.sessionsUrl == "https://example.test/sessions")
        #expect(app.signInHosts == ["login.example.test"])
        #expect(app.domains == ["example.test"])

        let task = try JSONDecoder().decode(
            IntrospectionTask.self, from: Data(#"{"id": "b-1", "kind": "browser", "parent_task_id": "t-1"}"#.utf8))
        #expect(task.parentTaskId == "t-1")
    }
}
