import Foundation

/// Chooses the token for the next "load more" request of one feed.
/// The feed token comes first. The remainder of each shelf comes after the feed ends,
/// because a shelf token gives only more items of that one shelf.
struct FeedPager: Sendable {
    private var feedToken: String?
    private var shelfTokens: [String] = []

    init() {}

    init(firstPage: VideoGroup) {
        feedToken = firstPage.nextPageToken
        shelfTokens = firstPage.shelfTokens
    }

    var nextToken: String? { feedToken ?? shelfTokens.first }

    mutating func advance(sent token: String, page: VideoGroup) {
        if token == feedToken {
            feedToken = page.nextPageToken
            shelfTokens.append(contentsOf: page.shelfTokens)
        } else {
            shelfTokens.removeAll { $0 == token }
            shelfTokens.insert(contentsOf: page.shelfTokens, at: 0)
        }
    }
}
