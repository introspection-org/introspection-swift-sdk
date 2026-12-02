import Foundation

/// Where an inference endpoint's checkpoint is deployed. Unknown server values are preserved.
public struct InferenceBackend: RawRepresentable, Codable, Sendable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    /// Baseten: a `bt://loops:{run}/sampler_weights/{name}` checkpoint, with a Hugging Face key for the base weights.
    public static let baseten: InferenceBackend = "baseten"
    /// Fireworks: a tuned `accounts/{account}/models/{model}`, on a deployment shape.
    public static let fireworks: InferenceBackend = "fireworks"
    /// A backend the Control Plane does not deploy to yet; a create answers 501.
    public static let kubernetes: InferenceBackend = "kubernetes"
}

/// Where an inference endpoint's deployment stands. The worker owns it past `deploying`; the endpoint binds into
/// sessions only while `active`. Unknown server values are preserved.
public struct InferenceStatus: RawRepresentable, Codable, Sendable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    public static let deploying: InferenceStatus = "deploying"
    public static let active: InferenceStatus = "active"
    /// `failureReason` says why; delete the endpoint to deploy again.
    public static let failed: InferenceStatus = "failed"
    /// Being undeployed; the endpoint goes once the backend has deleted the model.
    public static let deleting: InferenceStatus = "deleting"
    /// Scaled to no replicas on purpose: the deployment is kept and costs nothing; enabling it scales it back up.
    public static let disabled: InferenceStatus = "disabled"
}

/// A `kind: inference` endpoint's deployment: what was asked for and the worker's progress on it.
public struct EndpointInference: Codable, Sendable, Hashable {
    public var backend: InferenceBackend
    /// The training run whose checkpoint it serves.
    public var trainingTaskId: String?
    /// The backend's checkpoint path.
    public var checkpoint: String
    /// The checkpoint's base model.
    public var baseModel: String
    /// The backend's name for the hardware.
    public var instanceType: String
    public var minReplicas: Int
    public var maxReplicas: Int
    /// Baseten: the workspace secret that supplies `HF_TOKEN` for the base weights.
    public var hfSecretName: String?
    /// Baseten: the project's Hugging Face key the deploy copies into the backend.
    public var hfEndpointId: String?
    /// Identifies one deploy; a worker's write lands only on its own.
    public var deployId: String
    public var status: InferenceStatus
    public var failureReason: String?
    /// Where the deployed model answers (OpenAI-compatible); nil until `active`.
    public var baseUrl: String?
    /// The `model` a request names on `baseUrl`; nil until `active`.
    public var model: String?
    /// The backend's own ids for the deployment, such as Baseten's `model_id`.
    public var backendRef: [String: String]
    public var requestedAt: Date
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case backend, checkpoint, status, model
        case trainingTaskId = "training_task_id"
        case baseModel = "base_model"
        case instanceType = "instance_type"
        case minReplicas = "min_replicas"
        case maxReplicas = "max_replicas"
        case hfSecretName = "hf_secret_name"
        case hfEndpointId = "hf_endpoint_id"
        case deployId = "deploy_id"
        case failureReason = "failure_reason"
        case baseUrl = "base_url"
        case backendRef = "backend_ref"
        case requestedAt = "requested_at"
        case updatedAt = "updated_at"
    }
}

/// What an inference endpoint deploys: a training run's checkpoint, on the backend's hardware. The
/// ``EndpointCreate`` that carries it is `kind: inference`, its `host` the backend's API host and its `headers` the
/// backend key's one credential reference (Baseten: `Authorization: Api-Key ${NAME}`). A Baseten deploy names exactly
/// one of `hfEndpointId` and `hfSecretName`.
public struct EndpointInferenceSpec: Encodable, Sendable, Hashable {
    public var backend: InferenceBackend
    /// The checkpoint's training run; shown and linked, not read by the Control Plane.
    public var trainingTaskId: String?
    /// The backend's checkpoint path.
    public var checkpoint: String
    /// The checkpoint's base model.
    public var baseModel: String
    /// The backend's name for the hardware.
    public var instanceType: String
    /// `0` lets an idle model scale to zero.
    public var minReplicas: Int
    public var maxReplicas: Int
    /// Baseten: an existing workspace secret that supplies `HF_TOKEN` for the base weights.
    public var hfSecretName: String?
    /// Baseten: the project's Hugging Face key, which the deploy copies into the owner's Baseten workspace.
    public var hfEndpointId: String?

    public init(
        backend: InferenceBackend, checkpoint: String, baseModel: String, instanceType: String, trainingTaskId: String? = nil,
        minReplicas: Int = 0, maxReplicas: Int = 1, hfSecretName: String? = nil, hfEndpointId: String? = nil
    ) {
        self.backend = backend
        self.checkpoint = checkpoint
        self.baseModel = baseModel
        self.instanceType = instanceType
        self.trainingTaskId = trainingTaskId
        self.minReplicas = minReplicas
        self.maxReplicas = maxReplicas
        self.hfSecretName = hfSecretName
        self.hfEndpointId = hfEndpointId
    }

    private enum CodingKeys: String, CodingKey {
        case backend, checkpoint
        case trainingTaskId = "training_task_id"
        case baseModel = "base_model"
        case instanceType = "instance_type"
        case minReplicas = "min_replicas"
        case maxReplicas = "max_replicas"
        case hfSecretName = "hf_secret_name"
        case hfEndpointId = "hf_endpoint_id"
    }
}

/// The part of an inference endpoint a PATCH may change, besides its name: its replica range (both bounds together),
/// and `enabled` (`false` scales a deployed endpoint to no replicas and keeps it; `true` scales a disabled one back up).
public struct EndpointInferenceReplicas: Encodable, Sendable, Hashable {
    public var minReplicas: Int?
    public var maxReplicas: Int?
    public var enabled: Bool?

    public init(minReplicas: Int? = nil, maxReplicas: Int? = nil, enabled: Bool? = nil) {
        self.minReplicas = minReplicas
        self.maxReplicas = maxReplicas
        self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case minReplicas = "min_replicas"
        case maxReplicas = "max_replicas"
    }
}

/// A Fireworks deployment shape a tuned model can be deployed on, from ``EndpointsAPI/inferenceShapes(_:model:project:)``.
public struct InferenceShape: Codable, Sendable, Hashable {
    /// `accounts/{account}/deploymentShapes/{shape}`: an inference spec's `instanceType`.
    public var name: String
    public var displayName: String?
    public var acceleratorType: String?
    public var acceleratorCount: Int?
    public var precision: String?

    public init(
        name: String, displayName: String? = nil, acceleratorType: String? = nil, acceleratorCount: Int? = nil, precision: String? = nil
    ) {
        self.name = name
        self.displayName = displayName
        self.acceleratorType = acceleratorType
        self.acceleratorCount = acceleratorCount
        self.precision = precision
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        acceleratorType = try container.decodeIfPresent(String.self, forKey: .acceleratorType)
        precision = try container.decodeIfPresent(String.self, forKey: .precision)
        // Passed through from Fireworks, whose JSON may carry the count as a number or a string.
        acceleratorCount =
            (try? container.decodeIfPresent(Int.self, forKey: .acceleratorCount))
            ?? (try? container.decodeIfPresent(String.self, forKey: .acceleratorCount)).flatMap { $0.flatMap(Int.init) }
    }

    private enum CodingKeys: String, CodingKey {
        case name, precision
        case displayName = "display_name"
        case acceleratorType = "accelerator_type"
        case acceleratorCount = "accelerator_count"
    }
}
