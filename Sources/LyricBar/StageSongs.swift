import LyricCore
import SwiftUI

/// The songs of the album that plays, in the place of the lyrics.
struct StageSongs: View {
    let result: AlbumSongs.Result
    let track: Track?
    let ink: Color
    let screen: CGSize
    let retry: () -> Void

    private var fontSize: CGFloat { min(max(screen.width * 0.0145, 15), 26) }

    var body: some View {
        Group {
            switch result {
            case .searching: ProgressView().controlSize(.large).accessibilityLabel("正在查曲目")
            case .found(let album): list(album)
            case .notFound: Text("没有查到这张专辑的曲目")
            case .failed(let error):
                VStack(alignment: .leading, spacing: 16) {
                    Text(error == .busy ? "查得太快了, 请等一分钟再试" : "连不上网络, 查不到曲目")
                    Button("再试一次", action: retry).controlSize(.large)
                }
            }
        }
        .font(.system(size: fontSize * 1.3, weight: .semibold))
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func list(_ album: Album) -> some View {
        let current = track.flatMap(album.index)
        return VStack(alignment: .leading, spacing: 0) {
            Text(album.title).lineLimit(2)
            Text(([album.year.map(String.init), "\(album.tracks.count) 首"] as [String?]).compactMap(\.self).joined(separator: ", "))
                .font(.system(size: fontSize * 0.85)).opacity(0.65).padding(.top, 4).padding(.bottom, fontSize)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(album.tracks.indices, id: \.self) { index in
                            row(album, index, isCurrent: index == current).id(index)
                        }
                    }
                    .padding(.vertical, fontSize)
                }
                .scrollIndicators(.never)
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: fontSize)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: fontSize * 2)
                    }
                }
                .onAppear { if let current { reader.scrollTo(current, anchor: .center) } }
                .onChange(of: current) { if let current { withAnimation { reader.scrollTo(current, anchor: .center) } } }
            }
            .padding(.leading, -fontSize * 0.8)
        }
        .padding(.top, screen.height * 0.1)
        // Leaves room for the control bar.
        .padding(.bottom, 32 + RollingBar<EmptyView>.height + 12)
    }

    private func row(_ album: Album, _ index: Int, isCurrent: Bool) -> some View {
        let song = album.tracks[index]
        return HStack(spacing: fontSize * 0.8) {
            Text("\(index + 1)").monospacedDigit().opacity(0.6).frame(width: fontSize * 1.6, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title).lineLimit(1)
                if song.artist != album.artist { Text(song.artist).font(.system(size: fontSize * 0.75)).opacity(0.7).lineLimit(1) }
            }
            Spacer(minLength: fontSize)
            if song.duration > 0 { Text(length(song.duration)).monospacedDigit().opacity(0.6) }
        }
        .font(.system(size: fontSize, weight: isCurrent ? .semibold : .regular))
        .opacity(isCurrent ? 1 : 0.75)
        .padding(.horizontal, fontSize * 0.8)
        .frame(minHeight: fontSize * 2.5)
        .background(ink.opacity(isCurrent ? 0.12 : 0), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private func length(_ duration: TimeInterval) -> String {
        let seconds = Int(duration.rounded())
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
