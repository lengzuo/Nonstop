import Foundation
import Testing

@testable import NonstopIOSCore

/// Shapes copied from TVHTML5 `FEwhat_to_watch` responses of a signed-in account (2026-12-18).
@Suite("Feed token parsing")
struct FeedTokenParsingTests {
    private static func tile(_ id: String) -> [String: Any] {
        [
            "tileRenderer": [
                "contentType": "TILE_CONTENT_TYPE_VIDEO",
                "contentId": id,
                "onSelectCommand": ["watchEndpoint": ["videoId": id]],
                "metadata": ["tileMetadataRenderer": ["title": ["simpleText": id]]],
            ] as [String: Any]
        ]
    }

    private static func continuations(_ token: String) -> [[String: Any]] {
        [["nextContinuationData": ["continuation": token]]]
    }

    private static func shelf(videoIds: [String], token: String?) -> [String: Any] {
        var list: [String: Any] = ["items": videoIds.map(tile)]
        if let token { list["continuations"] = continuations(token) }
        return ["shelfRenderer": ["content": ["horizontalListRenderer": list]]]
    }

    @Test("first page: the feed token is not replaced by a shelf token")
    func firstPageKeepsFeedToken() async throws {
        let response: [String: Any] = [
            "contents": [
                "tvBrowseRenderer": [
                    "content": [
                        "tvSurfaceContentRenderer": [
                            "content": [
                                "sectionListRenderer": [
                                    "contents": [
                                        Self.shelf(videoIds: ["a1", "a2"], token: "shelf-a"),
                                        Self.shelf(videoIds: ["b1", "b2"], token: "shelf-b"),
                                        Self.shelf(videoIds: ["c1"], token: nil),
                                    ],
                                    "continuations": Self.continuations("feed-1"),
                                ]
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let group = try await InnerTubeAPI().parseVideoGroupForTesting(response, title: nil)

        #expect(group.videos.map(\.id) == ["a1", "a2", "b1", "b2", "c1"])
        #expect(group.nextPageToken == "feed-1")
        #expect(group.shelfTokens == ["shelf-a", "shelf-b"])
    }

    @Test("feed continuation page: gives the next feed token and the shelf tokens")
    func feedContinuationPage() async throws {
        let response: [String: Any] = [
            "continuationContents": [
                "sectionListContinuation": [
                    "contents": [
                        Self.shelf(videoIds: ["d1", "d2"], token: "shelf-d"),
                        Self.shelf(videoIds: ["e1"], token: "shelf-e"),
                    ],
                    "continuations": Self.continuations("feed-2"),
                ]
            ]
        ]

        let group = try await InnerTubeAPI().parseVideoGroupForTesting(response, title: nil)

        #expect(group.videos.map(\.id) == ["d1", "d2", "e1"])
        #expect(group.nextPageToken == "feed-2")
        #expect(group.shelfTokens == ["shelf-d", "shelf-e"])
    }

    @Test("last feed page: no feed token")
    func lastFeedPage() async throws {
        let response: [String: Any] = [
            "continuationContents": [
                "sectionListContinuation": [
                    "contents": [Self.shelf(videoIds: ["f1"], token: "shelf-f")]
                ]
            ]
        ]

        let group = try await InnerTubeAPI().parseVideoGroupForTesting(response, title: nil)

        #expect(group.nextPageToken == nil)
        #expect(group.shelfTokens == ["shelf-f"])
    }

    @Test("shelf continuation page: never gives a feed token")
    func shelfContinuationPage() async throws {
        let more: [String: Any] = [
            "continuationContents": [
                "horizontalListContinuation": [
                    "items": [Self.tile("g1"), Self.tile("g2")],
                    "continuations": Self.continuations("shelf-g-2"),
                ]
            ]
        ]
        let last: [String: Any] = [
            "continuationContents": [
                "horizontalListContinuation": ["items": [Self.tile("g3")]]
            ]
        ]

        let moreGroup = try await InnerTubeAPI().parseVideoGroupForTesting(more, title: nil)
        let lastGroup = try await InnerTubeAPI().parseVideoGroupForTesting(last, title: nil)

        #expect(moreGroup.videos.map(\.id) == ["g1", "g2"])
        #expect(moreGroup.nextPageToken == nil)
        #expect(moreGroup.shelfTokens == ["shelf-g-2"])
        #expect(lastGroup.videos.map(\.id) == ["g3"])
        #expect(lastGroup.nextPageToken == nil)
        #expect(lastGroup.shelfTokens.isEmpty)
    }

    @Test("grid page: the token next to the items is the feed token")
    func gridPageToken() async throws {
        let response: [String: Any] = [
            "continuationContents": [
                "gridContinuation": [
                    "items": [Self.tile("h1")],
                    "continuations": Self.continuations("grid-2"),
                ]
            ]
        ]

        let group = try await InnerTubeAPI().parseVideoGroupForTesting(response, title: nil)

        #expect(group.videos.map(\.id) == ["h1"])
        #expect(group.nextPageToken == "grid-2")
        #expect(group.shelfTokens.isEmpty)
    }
}
