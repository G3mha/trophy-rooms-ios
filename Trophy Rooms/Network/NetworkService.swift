import Foundation

class NetworkService {
    static let shared = NetworkService()

    private let url: URL

    private init() {
        #if DEBUG
        // A Debug build can talk to a dev API, such as the catalog API on the
        // owner's Mac: DEBUG_GRAPHQL_URL in Config.xcconfig. Release never reads it.
        let debugValue = Bundle.main.object(forInfoDictionaryKey: "DEBUG_GRAPHQL_URL") as? String ?? ""
        let debugUrl = debugValue.isEmpty ? nil : URL(string: debugValue)
        if !debugValue.isEmpty {
            // A typo must stop the app, not quietly fall back to production with a real account
            guard let debugUrl, debugUrl.scheme == "http" || debugUrl.scheme == "https", debugUrl.host() != nil else {
                fatalError("DEBUG_GRAPHQL_URL isn't a URL: \(debugValue)")
            }
        }
        #else
        let debugUrl: URL? = nil
        #endif
        if let debugUrl {
            self.url = debugUrl
        } else if let configuredUrl = Bundle.main.object(forInfoDictionaryKey: "GRAPHQL_URL") as? String,
           let parsedUrl = URL(string: configuredUrl) {
            self.url = parsedUrl
        } else {
            self.url = URL(string: "https://api.trophyrooms.org/graphql")!
        }
        #if DEBUG
        print("NetworkService: GraphQL endpoint \(url)")
        #endif
    }

    /// A route of the same API outside GraphQL, such as `/auth/xbox/connect`
    func apiURL(_ path: String) -> URL? {
        URL(string: path, relativeTo: url)?.absoluteURL
    }

    func fetch<T: Decodable>(query: String, variables: [String: Any] = [:]) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Set auth token with timeout to prevent hanging
        var token: String?
        do {
            token = try await withTimeout(seconds: 5) {
                await AuthManager.shared.accessToken()
            }
        } catch {
            print("NetworkService: Token fetch failed or timed out: \(error)")
        }
        // A caller cancelled while waiting for the token didn't fail to sign in: say it was cancelled
        if token == nil { try Task.checkCancellation() }
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        } else if AuthManager.shared.isSignedIn {
            // Sent without a token, myCollection and the like answer [], which reads
            // as "your collection is empty"; fail so the screen offers a retry
            throw NSError(domain: "Auth", code: 0, userInfo: [NSLocalizedDescriptionKey: "Couldn’t confirm your sign-in. Check your connection and try again."])
        }

        let body: [String: Any] = [
            "query": query,
            "variables": variables
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 30 // 30 second timeout

        let requestUserId = await AuthManager.shared.userId
        let (responseData, _) = try await URLSession.shared.data(for: request)

        // The account changed while this was in flight: hand the old account's
        // data to no one, or a view model would cache it for the new account
        guard await AuthManager.shared.userId == requestUserId else {
            throw CancellationError()
        }

        // Debug: print raw response
        #if DEBUG
        if let jsonString = String(data: responseData, encoding: .utf8) {
            print("NetworkService: Raw response (first 2000 chars): \(String(jsonString.prefix(2000)))")
        }
        #endif

        do {
            let response = try JSONDecoder().decode(GraphQLResponse<T>.self, from: responseData)
            if let data = response.data {
                #if DEBUG
                if let errors = response.errors, !errors.isEmpty {
                    let messages = errors.map { $0.message }.joined(separator: " | ")
                    print("NetworkService: GraphQL returned partial data with errors: \(messages)")
                }
                #endif
                return data
            }

            if let errors = response.errors, let first = errors.first {
                throw NSError(domain: "GraphQL", code: 0, userInfo: [NSLocalizedDescriptionKey: first.message])
            }

            guard let data = response.data else {
                throw NSError(domain: "GraphQL", code: 0, userInfo: [NSLocalizedDescriptionKey: "No data returned"])
            }

            return data
        } catch let decodingError as DecodingError {
            // A resolver that threw leaves its field null, which fails to decode: the server's message says why
            if let message = (try? JSONDecoder().decode(GraphQLErrorsOnly.self, from: responseData))?.errors?.first?.message {
                throw NSError(domain: "GraphQL", code: 0, userInfo: [NSLocalizedDescriptionKey: message])
            }
            // Provide detailed decoding error information
            let errorMessage: String
            switch decodingError {
            case .keyNotFound(let key, let context):
                errorMessage = "Missing key '\(key.stringValue)' at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
            case .typeMismatch(let type, let context):
                errorMessage = "Type mismatch for '\(type)' at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
            case .valueNotFound(let type, let context):
                errorMessage = "Value not found for '\(type)' at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
            case .dataCorrupted(let context):
                errorMessage = "Data corrupted at path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))"
            @unknown default:
                errorMessage = decodingError.localizedDescription
            }
            print("NetworkService: Decoding error - \(errorMessage)")
            throw NSError(domain: "Decoding", code: 0, userInfo: [NSLocalizedDescriptionKey: errorMessage])
        }
    }
}

struct GraphQLResponse<T: Decodable>: Decodable {
    let data: T?
    let errors: [GraphQLError]?
}

struct GraphQLError: Decodable {
    let message: String
}

/// A response read for its errors alone, when its data didn't decode
struct GraphQLErrorsOnly: Decodable {
    let errors: [GraphQLError]?
}

// Helper to add timeout to async operations
func withTimeout<T>(seconds: Double, operation: @escaping () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }

        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw NSError(domain: "Timeout", code: -1, userInfo: [NSLocalizedDescriptionKey: "Operation timed out"])
        }

        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}
