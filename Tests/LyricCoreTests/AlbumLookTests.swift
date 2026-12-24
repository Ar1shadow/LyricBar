import Foundation
import Testing
@testable import LyricCore

@MainActor @Suite struct AlbumLookTests {
    let name = "LyricBarTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    let store: AlbumLookStore

    init() {
        defaults = UserDefaults(suiteName: name)!
        store = AlbumLookStore(defaults: defaults)
    }

    static func song(_ title: String, by artist: String = "甲", on album: String, albumArtist: String = "", genre: String = "") -> Track {
        Track(title: title, artist: artist, album: album, duration: 200, albumArtist: albumArtist, genre: genre)
    }

    @Test(arguments: [
        ("Rock", .rock), ("Alternative", .rock), ("Heavy Metal", .rock), ("Punk", .rock), ("Pop/Rock", .rock),
        ("摇滚", .rock), ("另类音乐", .rock), ("Alternatif", .rock), ("Métal", .rock),
        ("Jazz", .jazz), ("Blues", .jazz), ("R&B/Soul", .jazz), ("爵士乐", .jazz), ("蓝调", .jazz), ("節奏藍調", .jazz),
        ("Dance", .dance), ("Electronic", .dance), ("Hip-Hop/Rap", .dance), ("Disco", .dance), ("K-Pop", .dance),
        ("舞曲", .dance), ("电子音乐", .dance), ("嘻哈", .dance), ("Électronique", .dance),
        ("Dance Rock", .rock),
        ("Pop", .folk), ("Mandopop", .folk), ("国语流行", .folk), ("Variété française", .folk), ("", .folk),
    ] as [(String, MotionStyle)])
    func mapsGenres(genre: String, style: MotionStyle) {
        #expect(MotionStyle(genre: genre) == style)
    }

    @Test func choicesBelongToTheAlbum() {
        store.setMotion(.jazz, for: Self.song("一", on: "专辑", genre: "Rock"))
        store.setStrength(.strong, for: Self.song("一", on: "专辑", genre: "Rock"))
        store.setFont(.pixel, for: Self.song("一", on: "专辑", genre: "Rock"))
        #expect(store.look(for: Self.song("二", on: "专辑", genre: "Rock")) == StageLook(motion: .jazz, strength: .strong, font: .pixel))
        #expect(store.look(for: Self.song("三", on: "另一张", genre: "Rock")) == StageLook(motion: .rock, strength: .medium, font: .followStyle))
        // Two artists may use the same album name.
        #expect(store.look(for: Self.song("四", by: "乙", on: "专辑", genre: "Rock")).motion == .rock)
    }

    @Test func compilationSharesOneLook() {
        store.setMotion(.dance, for: Self.song("一", by: "甲", on: "合辑", albumArtist: "群星"))
        #expect(store.look(for: Self.song("二", by: "乙", on: "合辑", albumArtist: "群星")).motion == .dance)
    }

    @Test func choicesSurviveARestart() {
        defer { defaults.removePersistentDomain(forName: name) }
        let song = Self.song("一", on: "专辑")
        store.setMotion(.rock, for: song)
        store.setStrength(.light, for: song)
        store.setFont(.script, for: song)
        #expect(AlbumLookStore(defaults: defaults).look(for: song) == StageLook(motion: .rock, strength: .light, font: .script))
    }

    @Test func untouchedChoicesFollowTheGenre() {
        store.setFont(.pixel, for: Self.song("一", on: "专辑"))
        #expect(store.look(for: Self.song("一", on: "专辑")).motion == .folk)
        #expect(store.look(for: Self.song("一", on: "专辑", genre: "Rock")) == StageLook(motion: .rock, strength: .medium, font: .pixel))
    }

    @Test func songsWithoutAlbumAreNotSaved() {
        defer { defaults.removePersistentDomain(forName: name) }
        let song = Self.song("单曲", on: "")
        store.setMotion(.rock, for: song)
        #expect(store.look(for: song).motion == .rock)
        #expect(store.look(for: Self.song("另一首", on: "")).motion == .folk)
        #expect(AlbumLookStore(defaults: defaults).look(for: song).motion == .folk)
    }

    @Test func noTrackUsesDefaults() {
        #expect(store.look(for: nil) == StageLook(motion: .folk, strength: .medium, font: .followStyle))
    }
}
