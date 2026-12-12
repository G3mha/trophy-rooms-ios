import Foundation

/// The admin screens' API: every catalog write answers CatalogMutationResult,
/// and a refusal (a delete the API won't do, a duplicate slug) carries its
/// message, which write() throws so the screen can show it as it is.
enum AdminAPI {
    struct Refused: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private struct Written: Decodable {
        struct Failure: Decodable { let message: String? }
        let success: Bool?
        let id: String?
        let error: Failure?
    }

    /// Runs one mutation; returns the id the API answers with
    @discardableResult
    static func write(_ document: String, _ variables: [String: Any]) async throws -> String? {
        let answer: [String: Written] = try await NetworkService.shared.fetch(query: document, variables: variables)
        guard let written = answer.values.first, written.success == true else {
            throw Refused(message: answer.values.first?.error?.message ?? "The API refused this change.")
        }
        return written.id
    }

    static func read<T: Decodable>(_ document: String, _ variables: [String: Any] = [:]) async throws -> T {
        try await NetworkService.shared.fetch(query: document, variables: variables)
    }

    /// A Relay connection, with its edges' nodes
    struct Connection<Node: Decodable>: Decodable {
        struct Edge: Decodable { let node: Node? }
        let edges: [Edge?]?
        let pageInfo: AdminData.PageInfo
        let totalCount: Int
        var nodes: [Node] { (edges ?? []).compactMap { $0?.node } }
    }

    // MARK: Writes

    static let createPlatform = """
    mutation CreatePlatform($input: CreatePlatformInput!) { createPlatform(input: $input) { success id error { message } } }
    """

    static let updatePlatform = """
    mutation UpdatePlatform($id: ID!, $input: UpdatePlatformInput!) { updatePlatform(id: $id, input: $input) { success id error { message } } }
    """

    static let deletePlatform = """
    mutation DeletePlatform($id: ID!) { deletePlatform(id: $id) { success id error { message } } }
    """

    static let createPlatformRelease = """
    mutation CreatePlatformRelease($input: CreatePlatformReleaseInput!) { createPlatformRelease(input: $input) { success id error { message } } }
    """

    static let updatePlatformRelease = """
    mutation UpdatePlatformRelease($id: ID!, $input: UpdatePlatformReleaseInput!) { updatePlatformRelease(id: $id, input: $input) { success id error { message } } }
    """

    static let deletePlatformRelease = """
    mutation DeletePlatformRelease($id: ID!) { deletePlatformRelease(id: $id) { success id error { message } } }
    """

    static let createGame = """
    mutation CreateGame($input: CreateGameInput!) { createGame(input: $input) { success id error { message } } }
    """

    static let updateGame = """
    mutation UpdateGame($id: ID!, $input: UpdateGameInput!) { updateGame(id: $id, input: $input) { success id error { message } } }
    """

    static let deleteGame = """
    mutation DeleteGame($id: ID!) { deleteGame(id: $id) { success id error { message } } }
    """

    static let createEdition = """
    mutation CreateEdition($input: CreateEditionInput!) { createEdition(input: $input) { success id error { message } } }
    """

    static let updateEdition = """
    mutation UpdateEdition($id: ID!, $input: UpdateEditionInput!) { updateEdition(id: $id, input: $input) { success id error { message } } }
    """

    static let deleteEdition = """
    mutation DeleteEdition($id: ID!) { deleteEdition(id: $id) { success id error { message } } }
    """

    static let createRelease = """
    mutation CreateRelease($input: CreateReleaseInput!) { createRelease(input: $input) { success id error { message } } }
    """

    static let updateRelease = """
    mutation UpdateRelease($id: ID!, $input: UpdateReleaseInput!) { updateRelease(id: $id, input: $input) { success id error { message } } }
    """

    static let deleteRelease = """
    mutation DeleteRelease($id: ID!) { deleteRelease(id: $id) { success id error { message } } }
    """

    static let createDlc = """
    mutation CreateDlc($input: CreateDlcInput!) { createDlc(input: $input) { success id error { message } } }
    """

    static let updateDlc = """
    mutation UpdateDlc($id: ID!, $input: UpdateDlcInput!) { updateDlc(id: $id, input: $input) { success id error { message } } }
    """

    static let deleteDlc = """
    mutation DeleteDlc($id: ID!) { deleteDlc(id: $id) { success id error { message } } }
    """

    static let createAchievementSet = """
    mutation CreateAchievementSet($input: CreateAchievementSetInput!) { createAchievementSet(input: $input) { success id error { message } } }
    """

    static let updateAchievementSet = """
    mutation UpdateAchievementSet($id: ID!, $input: UpdateAchievementSetInput!) { updateAchievementSet(id: $id, input: $input) { success id error { message } } }
    """

    static let deleteAchievementSet = """
    mutation DeleteAchievementSet($id: ID!) { deleteAchievementSet(id: $id) { success id error { message } } }
    """

    static let createAchievement = """
    mutation CreateAchievement($input: CreateAchievementInput!) { createAchievement(input: $input) { success id error { message } } }
    """

    static let updateAchievement = """
    mutation UpdateAchievement($id: ID!, $input: UpdateAchievementInput!) { updateAchievement(id: $id, input: $input) { success id error { message } } }
    """

    static let deleteAchievement = """
    mutation DeleteAchievement($id: ID!) { deleteAchievement(id: $id) { success id error { message } } }
    """

    static let deleteProduct = """
    mutation DeleteProduct($id: ID!) { deleteProduct(id: $id) { success id error { message } } }
    """

    static let setCompatibility = """
    mutation SetCompatibility($deviceId: ID!, $playsId: ID!, $method: PlayMethod!, $note: String) {
        setCompatibility(deviceId: $deviceId, playsId: $playsId, method: $method, note: $note) { success id error { message } }
    }
    """

    static let relateGames = """
    mutation RelateGames($from: ID!, $kind: GameRelationKind!, $to: ID!) {
        relateGames(from: $from, kind: $kind, to: $to) { success id error { message } }
    }
    """

    static let setReleaseDate = """
    mutation SetReleaseDate($releaseId: ID!, $region: Region!, $date: DateTime!) {
        setReleaseDate(releaseId: $releaseId, region: $region, date: $date) { success id error { message } }
    }
    """

    static let mergeProducts = """
    mutation MergeProducts($keepId: ID!, $mergeId: ID!) {
        mergeProducts(keepId: $keepId, mergeId: $mergeId) { success id error { message } }
    }
    """

    static let setUserRole = """
    mutation SetUserRole($userId: ID!, $role: UserRole!) {
        setUserRole(userId: $userId, role: $role) { success error { message } }
    }
    """

    static let moderate = """
    mutation Moderate($input: ModerateInput!) { moderate(input: $input) { success error { message } } }
    """

    static let suspendUser = """
    mutation SuspendUser($userId: ID!, $reason: String) { suspendUser(userId: $userId, reason: $reason) { success error { message } } }
    """

    static let unsuspendUser = """
    mutation UnsuspendUser($userId: ID!) { unsuspendUser(userId: $userId) { success error { message } } }
    """

    // MARK: Reads

    static let openReportCount = """
    query OpenReportCount { openReportCount }
    """

    static let reportQueue = """
    query ReportQueue {
        reportQueue { target targetId title imageUrl gameSlug ownerId ownerSuspended count reasons latestAt }
    }
    """

    static let reportsFor = """
    query ReportsFor($target: ReportTarget!, $targetId: ID!) {
        reportsFor(target: $target, targetId: $targetId) { reason details createdAt reporter { id name } }
    }
    """

    static let platforms = """
    query AdminPlatforms {
        platforms {
            id name slug kind hasReleases description consolePictureUrl
            launchDates { id region date }
            compatibleWith { method note platform { id name } }
        }
    }
    """

    static let games = """
    query AdminGames($search: String, $orderBy: GameOrderBy, $after: String) {
        games(search: $search, orderBy: $orderBy, first: 30, after: $after) {
            edges { node { id slug title type coverUrl releases { id platform { id name } } } }
            pageInfo { hasNextPage endCursor }
            totalCount
        }
    }
    """

    static let game = """
    query AdminGame($id: ID!) {
        game(id: $id) {
            id slug title type description coverUrl developer publisher genre firstReleaseDate
            editions {
                id name description isDefault
                includedDlcs { id }
                releases { id coverUrl description platform { id name } releaseDates { region date } }
            }
            dlcs { id name slug type description coverUrl soldForReleases { id } }
            relations { id kind fromGame { id title } toGame { id title } }
        }
    }
    """

    static let gameSearch = """
    query AdminGameSearch($search: String!) {
        games(search: $search, first: 8) {
            edges { node { id title coverUrl releases { id platform { id name } } } }
            pageInfo { hasNextPage endCursor }
            totalCount
        }
    }
    """

    static let lists = """
    query AdminLists($gameId: ID, $search: String, $after: ID) {
        achievementSets(gameId: $gameId, search: $search, first: 50, after: $after) {
            id title type visibility achievementCount
            game { id title }
            dlc { id name }
            releases { id }
        }
    }
    """

    static let gameTrophies = """
    query AdminGameTrophies($id: ID!) {
        game(id: $id) {
            id title
            achievementSets { id title achievements { id title description iconUrl tier } }
        }
    }
    """

    static let products = """
    query AdminProducts($search: String, $after: ID) {
        products(search: $search, first: 50, after: $after) {
            id name format variant frontImageUrl platform { id name }
        }
    }
    """

    static let users = """
    query AdminUsers($search: String, $after: String) {
        users(search: $search, first: 30, after: $after) {
            edges { node { id name email role suspendedAt suspensionReason } }
            pageInfo { hasNextPage endCursor }
            totalCount
        }
    }
    """
}
