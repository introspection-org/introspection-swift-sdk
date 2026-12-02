import Foundation
import Testing

@testable import IntrospectionSDK

@Suite struct EndpointInferenceTests {
    private static func endpointJSON(status: String) -> String {
        #"""
        {"id": "e-9", "org_id": "o", "project_id": "p", "name": "prompt-router-tuned", "host": "model-abc123.api.baseten.co",
         "base_url": null, "kind": "inference", "metadata": {}, "headers": {"Authorization": "Api-Key ${BASETEN_API_KEY}"},
         "header_names": ["Authorization"], "credential_refs": ["BASETEN_API_KEY"], "assertion_claims": null,
         "authorized_application_id": null, "runtime_id": null, "runtime_group_id": null, "environment": null,
         "verify_path": null, "last_verified_at": null, "mcp_check": null, "training_provider": null,
         "inference": {"backend": "baseten", "training_task_id": "01a232ce-ecfd-7686-a105-bdc2b67d9862",
           "checkpoint": "bt://loops:qzkmg8q/sampler_weights/final", "base_model": "zai-org/GLM-5.3-Flash",
           "instance_type": "RTX-PRO-6000:8", "min_replicas": 0, "max_replicas": 1, "hf_secret_name": null,
           "hf_endpoint_id": "44444444-4444-4444-4444-444444444444", "deploy_id": "33333333-3333-3333-3333-333333333333",
           "status": "\#(status)", "failure_reason": null,
           "base_url": "https://model-abc123.api.baseten.co/environments/production/sync/v1", "model": "abc123",
           "backend_ref": {"model_id": "abc123", "deployment_id": "dep1"},
           "requested_at": "2026-12-01T00:00:00Z", "updated_at": "2026-12-01T00:05:00Z"},
         "created_by_member_id": "m", "created_at": "2026-12-01T00:00:00Z", "updated_at": "2026-12-01T00:05:00Z"}
        """#
    }

    private static func strictEndpoints(_ transport: MockTransport) -> EndpointsAPI {
        var options = HTTPClient.Options()
        options.strictSchema = true
        return EndpointsAPI(http: HTTPClient(baseURL: URL(string: "https://cp.test")!, transport: transport, options: options))
    }

    @Test func anInferenceEndpointReadsItsDeployment() async throws {
        let transport = MockTransport(json: Self.endpointJSON(status: "active"))
        let endpoint = try await Self.strictEndpoints(transport).get("e-9")
        #expect(endpoint.kind == .inference)
        let inference = try #require(endpoint.inference)
        #expect(inference.backend == .baseten)
        #expect(inference.status == .active)
        #expect(inference.model == "abc123")
        #expect(inference.backendRef["model_id"] == "abc123")
        #expect(inference.hfEndpointId == "44444444-4444-4444-4444-444444444444")
        #expect(inference.requestedAt == Date(timeIntervalSince1970: 1_796_083_200))
        #expect(transport.last?.path == "/v1/endpoints/e-9")
    }

    @Test func anInferenceStatusThisBuildPredatesStillDecodes() throws {
        let endpoint = try JSONCoding.decoder.decode(Endpoint.self, from: Data(Self.endpointJSON(status: "draining").utf8))
        #expect(endpoint.inference?.status == InferenceStatus(rawValue: "draining"))
    }

    @Test func aBasetenTrainingKeyNamesItsProvider() throws {
        let json = #"{"id": "e-2", "kind": "training", "host": "api.baseten.co", "training_provider": "baseten"}"#
        let endpoint = try JSONCoding.decoder.decode(Endpoint.self, from: Data(json.utf8))
        #expect(endpoint.trainingProvider == .baseten)
    }

    @Test func creatingAnInferenceEndpointSendsItsDeployment() async throws {
        let transport = MockTransport(status: 202, json: Self.endpointJSON(status: "deploying"))
        var body = EndpointCreate(
            name: "prompt-router-tuned", host: "api.baseten.co", headers: ["Authorization": "Api-Key ${BASETEN_API_KEY}"],
            kind: .inference)
        body.inference = EndpointInferenceSpec(
            backend: .baseten, checkpoint: "bt://loops:qzkmg8q/sampler_weights/final", baseModel: "zai-org/GLM-5.3-Flash",
            instanceType: "RTX-PRO-6000:8", hfEndpointId: "44444444-4444-4444-4444-444444444444")
        let endpoint = try await makeClient(transport).endpoints.create(body)
        #expect(endpoint.inference?.status == .deploying)
        #expect(transport.last?.request.method == "POST")
        #expect(
            transport.last?.json == [
                "name": "prompt-router-tuned", "host": "api.baseten.co", "kind": "inference",
                "headers": ["Authorization": "Api-Key ${BASETEN_API_KEY}"],
                "inference": [
                    "backend": "baseten", "checkpoint": "bt://loops:qzkmg8q/sampler_weights/final",
                    "base_model": "zai-org/GLM-5.3-Flash", "instance_type": "RTX-PRO-6000:8", "min_replicas": 0,
                    "max_replicas": 1, "hf_endpoint_id": "44444444-4444-4444-4444-444444444444",
                ],
            ])
    }

    @Test func disablingAnInferenceEndpointSendsOnlyEnabled() async throws {
        let transport = MockTransport(json: Self.endpointJSON(status: "disabled"))
        var update = EndpointUpdate()
        update.inference = EndpointInferenceReplicas(enabled: false)
        let endpoint = try await makeClient(transport).endpoints.update("e-9", update)
        #expect(endpoint.inference?.status == .disabled)
        #expect(transport.last?.request.method == "PATCH")
        #expect(transport.last?.json == ["inference": ["enabled": false]])
    }

    @Test func resizingSendsBothBounds() async throws {
        let transport = MockTransport(json: Self.endpointJSON(status: "active"))
        var update = EndpointUpdate()
        update.inference = EndpointInferenceReplicas(minReplicas: 1, maxReplicas: 3)
        _ = try await makeClient(transport).endpoints.update("e-9", update)
        #expect(transport.last?.json == ["inference": ["min_replicas": 1, "max_replicas": 3]])
    }

    @Test func deletingAnInferenceEndpointAccepts202() async throws {
        let transport = MockTransport { _, _ in .response(HTTPResponse(status: 202, headers: [:], body: Data())) }
        try await makeClient(transport).endpoints.delete("e-9", project: "p-1")
        #expect(transport.last?.request.method == "DELETE")
        #expect(transport.last?.path == "/v1/endpoints/e-9")
    }

    @Test func listsAFireworksKeysDeploymentShapes() async throws {
        let json = #"""
            [{"name": "accounts/fireworks/deploymentShapes/lora-h100", "display_name": "LoRA H100",
              "accelerator_type": "NVIDIA_H100_80GB", "accelerator_count": 1, "precision": "BF16"},
             {"name": "accounts/fireworks/deploymentShapes/h200x2", "display_name": "H200 x2",
              "accelerator_type": "NVIDIA_H200_141GB", "accelerator_count": "2", "precision": null}]
            """#
        let transport = MockTransport(json: json)
        let shapes = try await Self.strictEndpoints(transport).inferenceShapes(
            "k/1", model: "accounts/acme/models/tuned", project: "p-1")
        #expect(shapes.map(\.name) == ["accounts/fireworks/deploymentShapes/lora-h100", "accounts/fireworks/deploymentShapes/h200x2"])
        #expect(shapes.map(\.acceleratorCount) == [1, 2])
        #expect(shapes.first?.displayName == "LoRA H100")
        #expect(transport.last?.request.method == "GET")
        #expect(transport.last?.request.url.absoluteString.hasPrefix("https://cp.test/v1/endpoints/k%2F1/inference-shapes?") == true)
        #expect(transport.last?.query == ["project": ["p-1"], "model": ["accounts/acme/models/tuned"]])
    }
}
