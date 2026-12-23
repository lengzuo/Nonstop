import Foundation
import Testing

@testable import NonstopIOSCore

@Suite("Search suggestion parsing")
struct SearchSuggestionParsingTests {

    @Test("The suggestions are read from inside the callback")
    func callback() {
        let data = Data(#"window.google.ac.h(["cat",[["cats",0,[]],["cat video",0,[22]]],{"k":1}])"#.utf8)
        #expect(InnerTubeAPI.parseSuggestions(data) == ["cats", "cat video"])
    }

    @Test("A response that is not a suggestion list gives nil", arguments: ["", "][", "<html></html>", "[1, 2]"])
    func malformed(text: String) {
        #expect(InnerTubeAPI.parseSuggestions(Data(text.utf8)) == nil)
    }
}
