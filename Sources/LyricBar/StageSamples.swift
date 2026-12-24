import AppKit
import LyricCore

/// Invented songs and covers for checking the full-screen view without Music.
@MainActor enum StageSamples {
    enum Cover: String, CaseIterable {
        case dance, jazz, rock, folk, white, black, blackAndWhite
    }

    static func track(_ style: MotionStyle) -> Track {
        switch style {
        case .dance: Track(title: "电梯到顶楼", artist: "霓虹便利店", album: "凌晨四点", duration: 0)
        case .jazz: Track(title: "雨停之前", artist: "蓝伞四重奏", album: "打烊后的钢琴", duration: 0)
        case .rock: Track(title: "星期天的唱片店", artist: "橘子汽船", album: "楼上的邻居", duration: 0)
        case .folk: Track(title: "寄到山谷的信", artist: "晒麦子的人", album: "北坡", duration: 0)
        }
    }

    static func lines(_ style: MotionStyle) -> [String] {
        switch style {
        case .dance: ["灯一亮 地板就开始发烫", "Shoes off, hands up, elevator to the sky", "别数拍子 让拍子来数你", "We go round and round the disco sun", "再一首 再一首就回家"]
        case .jazz: ["咖啡凉了 雨还没有停", "Slow umbrella, borrowed moon", "你把故事说到一半", "and the saxophone finished it for you", "街灯替我们守着这张桌子"]
        case .rock: ["把窗户打开 让吉他晒太阳", "Marmalade morning, nowhere to be", "楼下的猫 也跟着点头", "She paints her Mondays tangerine", "我们坐着沙发 飘过屋顶"]
        case .folk: ["我把风 折进信封里", "Write me when the river thaws", "山谷里的灯 一盏一盏睡着", "I kept your chair beside the stove", "等麦子黄了 你就回来"]
        }
    }

    static let longLine = "这一句故意写得很长很长 用来检查三行放不放得下 字号会不会自动缩小 and it keeps going in English too, just to be sure"

    /// Lines of 1.5, 3 and 6 seconds in turn, with one very long line in each round.
    static func timeline(_ style: MotionStyle, length: TimeInterval) -> LyricTimeline {
        let texts = lines(style) + [longLine]
        var lines: [LyricLine] = [], time = 0.5
        while time < length {
            let index = lines.count
            lines.append(LyricLine(time: time, text: texts[index % texts.count]))
            time += index % texts.count == texts.count - 1 ? 6 : [1.5, 3, 6][index % 3]
        }
        return LyricTimeline(lines: lines + [LyricLine(time: time, text: "")])
    }

    static func cover(_ cover: Cover) -> Data {
        let image = NSImage(size: NSSize(width: 600, height: 600), flipped: true) { _ in
            draw(cover)
            return true
        }
        return NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    }

    // MARK: Drawing, after the covers of the approved mockup

    private nonisolated static func draw(_ cover: Cover) {
        switch cover {
        case .dance:
            fill(0x2A0F6B)
            for (radius, color) in [(250, 0xFF2E88), (190, 0xFF8A1F), (130, 0xFFE14A), (66, 0x17D3E6)] { disc(300, 330, CGFloat(radius), color) }
            for index in 0..<9 { rect(CGFloat(index * 70 - 10), 0, 36, CGFloat(60 + (index * 37) % 90), index % 2 == 1 ? 0x17D3E6 : 0xFF2E88) }
        case .jazz:
            fill(0x12242E)
            disc(410, 190, 110, 0xE8A33D)
            rect(0, 430, 600, 170, 0x7A3220)
            color(0xC4682B).setStroke()
            for index in 0..<5 {
                let path = NSBezierPath()
                path.appendArc(withCenter: NSPoint(x: 150, y: 430), radius: CGFloat(60 + index * 44), startAngle: 180, endAngle: 310)
                path.lineWidth = 16
                path.stroke()
            }
        case .rock:
            fill(0xEFDCAE)
            for index in 0..<24 {
                let path = NSBezierPath()
                path.move(to: NSPoint(x: 300, y: 380))
                path.appendArc(withCenter: NSPoint(x: 300, y: 380), radius: 620, startAngle: CGFloat(index) * 15, endAngle: (CGFloat(index) + 0.62) * 15)
                color([0xD9582B, 0xE9A52F, 0x2F7D78][index % 3]).setFill()
                path.fill()
            }
            for (radius, color) in [(150, 0xEFDCAE), (128, 0x8C2F1F), (44, 0xE9A52F), (9, 0xEFDCAE)] { disc(300, 380, CGFloat(radius), color) }
        case .folk:
            NSGradient(starting: color(0xA9C9CF), ending: color(0xF2DFB8))!.draw(in: NSRect(x: 0, y: 0, width: 600, height: 600), angle: 90)
            disc(200, 210, 52, 0xFBF3DC)
            for (index, shade) in [0x86A99A, 0x5F8A78, 0x3C6656].enumerated() {
                let path = NSBezierPath()
                path.move(to: NSPoint(x: 0, y: 600))
                for x in stride(from: 0.0, through: 600, by: 10) {
                    path.line(to: NSPoint(x: x, y: 370 + Double(index) * 70 + 34 * sin(x / (90 + Double(index) * 25) + Double(index) * 2)))
                }
                path.line(to: NSPoint(x: 600, y: 600))
                color(shade).setFill()
                path.fill()
            }
        case .white:
            fill(0xFFFFFF)
            rect(60, 520, 180, 6, 0xDDDDDD)
        case .black:
            fill(0x000000)
            disc(300, 300, 90, 0x181818)
        case .blackAndWhite:
            fill(0xF4F4F4)
            rect(0, 0, 300, 600, 0x101010)
            disc(300, 300, 150, 0x808080)
        }
    }

    private nonisolated static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    private nonisolated static func fill(_ hex: Int) { rect(0, 0, 600, 600, hex) }
    private nonisolated static func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ hex: Int) {
        color(hex).setFill()
        NSRect(x: x, y: y, width: width, height: height).fill()
    }
    private nonisolated static func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: Int) {
        color(hex).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)).fill()
    }
}
