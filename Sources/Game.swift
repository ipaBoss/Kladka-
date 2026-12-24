import SwiftUI
import AudioToolbox

@main
struct KladkaApp: App {
    var body: some Scene { WindowGroup { GameView() } }
}

struct Cell: Hashable { var x: Int; var y: Int }

final class Game: ObservableObject {
    let w = 9, h = 16
    @Published var board: [Cell: Int] = [:]
    @Published var piece: [Cell] = []
    @Published var color = 0
    @Published var score = 0
    @Published var best = UserDefaults.standard.integer(forKey: "best")
    @Published var flash: Set<Int> = []
    @Published var over = false
    @Published var paused = false
    private var ticks = 0
    private var lines = 0
    private var round = 0
    private var active: Bool { !over && !paused && flash.isEmpty }

    private let shapes: [[(Int, Int)]] = [
        [(0,0),(1,0)],
        [(0,0),(1,0),(2,0)],
        [(0,0),(0,1),(1,1)],
        [(0,0),(1,0),(0,1),(1,1)],
        [(0,0),(1,0),(2,0),(1,1)],
        [(0,0),(2,0),(0,1),(1,1),(2,1)]
    ]

    init() { spawn() }

    func restart() {
        board = [:]; flash = []; score = 0; lines = 0; ticks = 0
        round += 1
        over = false; paused = false
        spawn()
    }

    private func fits(_ p: [Cell]) -> Bool {
        p.allSatisfy { $0.x >= 0 && $0.x < w && $0.y >= 0 && $0.y < h && board[$0] == nil }
    }

    private func spawn() {
        color = Int.random(in: 0..<shapes.count)
        piece = shapes[color].map { Cell(x: $0.0 + 3, y: $0.1) }
        if !fits(piece) {
            over = true
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    @discardableResult
    func move(_ dx: Int, _ dy: Int) -> Bool {
        guard active else { return false }
        let next = piece.map { Cell(x: $0.x + dx, y: $0.y + dy) }
        if fits(next) { piece = next; return true }
        return false
    }

    func side(_ dx: Int) {
        if move(dx, 0) { AudioServicesPlaySystemSound(1104) }
    }

    func rotate() {
        guard active else { return }
        let minX = piece.map(\.x).min()!, minY = piece.map(\.y).min()!
        let maxY = piece.map(\.y).max()!
        let turned = piece.map { Cell(x: minX + maxY - $0.y, y: minY + $0.x - minX) }
        for shift in [0, -1, 1, -2, 2] {
            let p = turned.map { Cell(x: $0.x + shift, y: $0.y) }
            if fits(p) {
                piece = p
                AudioServicesPlaySystemSound(1104)
                return
            }
        }
    }

    func drop() {
        guard active else { return }
        while move(0, 1) {}
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        lock()
    }

    func tick() {
        guard active else { return }
        ticks += 1
        if ticks >= max(2, 8 - lines / 5) {
            ticks = 0
            if !move(0, 1) { lock() }
        }
    }

    private func lock() {
        for c in piece { board[c] = color }
        piece = []
        let full = (0..<h).filter { y in (0..<w).allSatisfy { board[Cell(x: $0, y: y)] != nil } }
        if full.isEmpty { finish(full); return }
        flash = Set(full)
        AudioServicesPlaySystemSound(1057)
        let current = round
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            if current == self.round { self.finish(full) }
        }
    }

    private func finish(_ full: [Int]) {
        for row in full {
            var next: [Cell: Int] = [:]
            for (c, v) in board where c.y != row {
                next[Cell(x: c.x, y: c.y < row ? c.y + 1 : c.y)] = v
            }
            board = next
        }
        flash = []
        lines += full.count
        score += full.count * full.count * 100 + 10
        if score > best {
            best = score
            UserDefaults.standard.set(best, forKey: "best")
        }
        spawn()
    }
}

struct GameView: View {
    @StateObject private var game = Game()
    @Environment(\.scenePhase) private var phase
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    private let colors: [Color] = [.mint, .orange, .pink, .yellow, .cyan, .purple]

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Очки: \(game.score)").font(.title2.bold())
                    Text("Рекорд: \(game.best)").opacity(0.6)
                }
                Spacer()
                Button(game.paused ? "Дальше" : "Пауза") { game.paused.toggle() }
                Button("Заново") { game.restart() }
            }
            board
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { swipe($0.translation) })
                .overlay { if game.over { Text("Конец игры").font(.largeTitle.bold()) } }
        }
        .padding()
        .background(Color.black.ignoresSafeArea())
        .foregroundColor(.white)
        .onReceive(timer) { _ in game.tick() }
        .onChange(of: phase) { p in if p != .active { game.paused = true } }
    }

    private var board: some View {
        Canvas { ctx, size in
            let s = min(size.width / CGFloat(game.w), size.height / CGFloat(game.h))
            let left = (size.width - s * CGFloat(game.w)) / 2
            let falling = Set(game.piece)
            for y in 0..<game.h {
                for x in 0..<game.w {
                    let c = Cell(x: x, y: y)
                    let r = CGRect(x: left + CGFloat(x) * s, y: CGFloat(y) * s, width: s, height: s).insetBy(dx: 1.5, dy: 1.5)
                    var fill = Color.white.opacity(0.07)
                    if let v = game.board[c] { fill = colors[v] }
                    if falling.contains(c) { fill = colors[game.color] }
                    if game.flash.contains(y) { fill = .white }
                    ctx.fill(Path(roundedRect: r, cornerRadius: s / 3), with: .color(fill))
                }
            }
        }
    }

    private func swipe(_ t: CGSize) {
        if abs(t.width) < 15 && abs(t.height) < 15 {
            game.rotate()
        } else if abs(t.width) > abs(t.height) {
            for _ in 0..<max(1, Int(abs(t.width) / 35)) {
                game.side(t.width > 0 ? 1 : -1)
            }
        } else if t.height > 0 {
            game.drop()
        }
    }
}
