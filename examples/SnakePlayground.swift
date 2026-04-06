import SwiftUI
import UIKit
import PlaygroundSupport

// MARK: - Swift Playground Entry Point
PlaygroundPage.current.setLiveView(
    UIHostingController(rootView: SnakeGameView())
)

// MARK: - Game Models
struct GridPoint: Hashable {
    var x: Int
    var y: Int

    func moved(_ direction: Direction) -> GridPoint {
        switch direction {
        case .up: return GridPoint(x: x, y: y - 1)
        case .down: return GridPoint(x: x, y: y + 1)
        case .left: return GridPoint(x: x - 1, y: y)
        case .right: return GridPoint(x: x + 1, y: y)
        }
    }
}

enum Direction: CaseIterable {
    case up, down, left, right

    var opposite: Direction {
        switch self {
        case .up: return .down
        case .down: return .up
        case .left: return .right
        case .right: return .left
        }
    }
}

enum GameState {
    case ready
    case playing
    case paused
    case gameOver
}

@MainActor
final class SnakeGameModel: ObservableObject {
    @Published var snake: [GridPoint] = []
    @Published var food: GridPoint = GridPoint(x: 0, y: 0)
    @Published var score: Int = 0
    @Published var bestScore: Int = UserDefaults.standard.integer(forKey: "snake_best_score")
    @Published var state: GameState = .ready
    @Published var pulseFood: Bool = false

    let columns: Int
    let rows: Int

    private var direction: Direction = .right
    private var queuedDirection: Direction?
    private var tickTask: Task<Void, Never>?
    private var moveInterval: Duration = .milliseconds(170)

    init(columns: Int = 20, rows: Int = 34) {
        self.columns = columns
        self.rows = rows
        resetGame()
    }

    func startGame() {
        guard state != .playing else { return }
        if state == .gameOver || state == .ready {
            resetGame()
        }
        state = .playing
        startLoop()
    }

    func togglePause() {
        switch state {
        case .playing:
            state = .paused
            tickTask?.cancel()
            tickTask = nil
        case .paused:
            state = .playing
            startLoop()
        default:
            break
        }
    }

    func restart() {
        tickTask?.cancel()
        tickTask = nil
        resetGame()
        startGame()
    }

    func setDirection(_ newDirection: Direction) {
        guard state == .playing else { return }
        guard newDirection != direction.opposite else { return }
        queuedDirection = newDirection
    }

    private func startLoop() {
        tickTask?.cancel()
        tickTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: moveInterval)
                guard !Task.isCancelled else { return }
                step()
            }
        }
    }

    private func step() {
        if let queuedDirection, queuedDirection != direction.opposite {
            direction = queuedDirection
            self.queuedDirection = nil
        }

        guard let head = snake.first else { return }
        var next = head.moved(direction)

        if next.x < 0 { next.x = columns - 1 }
        if next.x >= columns { next.x = 0 }
        if next.y < 0 { next.y = rows - 1 }
        if next.y >= rows { next.y = 0 }

        if snake.contains(next) {
            gameOver()
            return
        }

        snake.insert(next, at: 0)

        if next == food {
            score += 1
            placeFood()
            pulseFood.toggle()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()

            if score > bestScore {
                bestScore = score
                UserDefaults.standard.set(bestScore, forKey: "snake_best_score")
            }

            let speedBoost = max(90, 170 - (score * 4))
            moveInterval = .milliseconds(speedBoost)
        } else {
            snake.removeLast()
        }
    }

    private func gameOver() {
        state = .gameOver
        tickTask?.cancel()
        tickTask = nil
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    private func resetGame() {
        let midX = columns / 2
        let midY = rows / 2
        snake = [
            GridPoint(x: midX, y: midY),
            GridPoint(x: midX - 1, y: midY),
            GridPoint(x: midX - 2, y: midY)
        ]
        direction = .right
        queuedDirection = nil
        score = 0
        moveInterval = .milliseconds(170)
        state = .ready
        placeFood()
    }

    private func placeFood() {
        var candidate: GridPoint
        repeat {
            candidate = GridPoint(
                x: Int.random(in: 0 ..< columns),
                y: Int.random(in: 0 ..< rows)
            )
        } while snake.contains(candidate)
        food = candidate
    }
}

// MARK: - UI
struct SnakeGameView: View {
    @StateObject private var game = SnakeGameModel()
    @State private var dragVector: CGSize = .zero

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.black, Color.indigo.opacity(0.8), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                hud
                board
                controls
            }
            .padding(16)
        }
    }

    private var hud: some View {
        HStack(spacing: 12) {
            statCard(title: "Score", value: "\(game.score)", tint: .cyan)
            statCard(title: "Best", value: "\(game.bestScore)", tint: .purple)

            Button {
                game.togglePause()
            } label: {
                Image(systemName: game.state == .paused ? "play.fill" : "pause.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(!(game.state == .playing || game.state == .paused))
        }
    }

    private func statCard(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
            Text(value)
                .font(.headline.bold())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var board: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let cell = min(size.width / CGFloat(game.columns), size.height / CGFloat(game.rows))
            let boardWidth = cell * CGFloat(game.columns)
            let boardHeight = cell * CGFloat(game.rows)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )

                ForEach(Array(game.snake.enumerated()), id: \.offset) { index, point in
                    let isHead = index == 0
                    RoundedRectangle(cornerRadius: isHead ? cell * 0.38 : cell * 0.28, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isHead ? [Color.mint, Color.cyan] : [Color.green.opacity(0.95), Color.teal.opacity(0.9)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: cell - 1.5, height: cell - 1.5)
                        .position(
                            x: CGFloat(point.x) * cell + (cell / 2),
                            y: CGFloat(point.y) * cell + (cell / 2)
                        )
                        .shadow(color: .cyan.opacity(isHead ? 0.7 : 0.35), radius: isHead ? 8 : 4)
                }

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.orange, Color.red, Color.pink.opacity(0.65)],
                            center: .center,
                            startRadius: 0,
                            endRadius: cell
                        )
                    )
                    .frame(width: cell * 0.9, height: cell * 0.9)
                    .scaleEffect(game.pulseFood ? 1.16 : 0.92)
                    .animation(.spring(response: 0.28, dampingFraction: 0.55), value: game.pulseFood)
                    .position(
                        x: CGFloat(game.food.x) * cell + (cell / 2),
                        y: CGFloat(game.food.y) * cell + (cell / 2)
                    )
                    .shadow(color: .orange.opacity(0.65), radius: 10)

                if game.state != .playing {
                    overlayCard
                        .frame(width: boardWidth, height: boardHeight)
                }
            }
            .frame(width: boardWidth, height: boardHeight)
            .position(x: size.width / 2, y: size.height / 2)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        dragVector = value.translation
                    }
                    .onEnded { _ in
                        handleSwipe(dragVector)
                        dragVector = .zero
                    }
            )
        }
        .frame(maxHeight: .infinity)
    }

    private var overlayCard: some View {
        VStack(spacing: 10) {
            Text(titleForState)
                .font(.title2.bold())
                .foregroundStyle(.white)

            Text(subtitleForState)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)

            Button {
                game.startGame()
            } label: {
                Label(game.state == .gameOver ? "Play Again" : "Start", systemImage: "bolt.fill")
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(colors: [.cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: Capsule()
                    )
                    .foregroundStyle(.white)
            }
            .padding(.top, 6)
        }
        .padding(20)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var titleForState: String {
        switch game.state {
        case .ready: return "Neon Snake"
        case .paused: return "Paused"
        case .gameOver: return "Game Over"
        case .playing: return ""
        }
    }

    private var subtitleForState: String {
        switch game.state {
        case .ready:
            return "Swipe anywhere to steer. Collect sparks and break your best score."
        case .paused:
            return "Take a breath, then continue the run."
        case .gameOver:
            return "Score: \(game.score)  •  Best: \(game.bestScore)"
        case .playing:
            return ""
        }
    }

    private var controls: some View {
        HStack(spacing: 16) {
            controlButton(system: "arrow.up", action: { game.setDirection(.up) })
            controlButton(system: "arrow.left", action: { game.setDirection(.left) })
            controlButton(system: "arrow.down", action: { game.setDirection(.down) })
            controlButton(system: "arrow.right", action: { game.setDirection(.right) })
            Button {
                game.restart()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
    }

    private func controlButton(system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(.ultraThinMaterial, in: Circle())
        }
    }

    private func handleSwipe(_ translation: CGSize) {
        let horizontal = abs(translation.width) > abs(translation.height)
        if horizontal {
            game.setDirection(translation.width > 0 ? .right : .left)
        } else {
            game.setDirection(translation.height > 0 ? .down : .up)
        }
    }
}
