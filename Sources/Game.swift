import SwiftUI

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
    @Published var over = false
    @Published var paused = false
    private var ticks = 0
    private var lines = 0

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
        board = [:]; score = 0; lines = 0; ticks = 0
        over = false; paused = false
        spawn()
    }

    private func fits(_ p: [Cell]) -> Bool {
        p.allSatisfy { $0.x >= 0 && $0.x < w && $0.y >= 0 && $0.y < h && board[$0] == nil }
    }

    private func spawn() {
        color = Int.random(in: 0..<shapes.count)
        piece = shapes[color].map { Cell(x: $0.0 + 3, y: $0.1) }
        if !fits(piece) { over = true }
    }

    @discardableResult
    func move(_ dx: Int, _ dy: Int) -> Bool {
        guard !over, !paused else { return false }
        let next = piece.map { Cell(x: $0.x + dx, y: $0.y + dy) }
        if fits(next) { piece = next; return true }
        return false
    }

    func rotate() {
        guard !over, !paused else { return }
        let minX = piece.map(\.x).min()!, minY = piece.map(\.y).min()!
        let maxY = piece.map(\.y).max()!
        let turned = piece.map { Cell(x: minX + maxY - $0.y, y: minY + $0.x - minX) }
        for shift in [0, -1, 1, -2, 2] {
            let p = turned.map { Cell(x: $0.x + shift, y: $0.y) }
            if fits(p) { piece = p; return }
        }
    }

    func drop() {
        guard !over, !paused else { return }
        while move(0, 1) {}
        lock()
    }

    func tick() {
        guard !over, !paused else { return }
        ticks += 1
        if ticks >= max(2, 8 - lines / 5) {
            ticks = 0
            if !move(0, 1) { lock() }
        }
    }

    private func lock() {
        for c in piece { board[c] = color }
        let full = (0..<h).filter { y in (0..<w).allSatisfy { board[Cell(x: $0, y: y)] != nil } }
        for row in full {
            var next: [Cell: Int] = [:]
            for (c, v) in board where c.y != row {
                next[Cell(x: c.x, y: c.y < row ? c.y + 1 : c.y)] = v
            }
            board = next
        }
        lines += full.count
        score += full.count * full.count * 100 + 10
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
                Text("Очки: \(game.score)").font(.title2.bold())
                Spacer()
                Button(game.paused ? "Дальше" : "Пауза") { game.paused.toggle() }
                Button("Заново") { game.restart() }
            }
            Canvas { ctx, size in
                let s = min(size.width / CGFloat(game.w), size.height / CGFloat(game.h))
                let left = (size.width - s * CGFloat(game.w)) / 2
                let active = Set(game.piece)
                for y in 0..<game.h {
                    for x in 0..<game.w {
                        let c = Cell(x: x, y: y)
                        let r = CGRect(x: left + CGFloat(x) * s, y: CGFloat(y) * s, width: s, height: s).insetBy(dx: 1.5, dy: 1.5)
                        var fill = Color.white.opacity(0.07)
                        if let v = game.board[c] { fill = colors[v] }
                        if active.contains(c) { fill = colors[game.color] }
                        ctx.fill(Path(roundedRect: r, cornerRadius: s / 3), with: .color(fill))
                    }
                }
            }
            .overlay { if game.over { Text("Конец игры").font(.largeTitle.bold()) } }
            HStack(spacing: 12) {
                key("arrow.left") { game.move(-1, 0) }
                key("arrow.clockwise") { game.rotate() }
                key("arrow.down.to.line") { game.drop() }
                key("arrow.right") { game.move(1, 0) }
            }
        }
        .padding()
        .background(Color.black.ignoresSafeArea())
        .foregroundColor(.white)
        .onReceive(timer) { _ in game.tick() }
        .onChange(of: phase) { p in if p != .active { game.paused = true } }
    }

    private func key(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(Color.white.opacity(0.15))
                .cornerRadius(16)
        }
    }
}
