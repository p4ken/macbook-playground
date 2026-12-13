import Foundation

enum DimState: Equatable {
    case normal
    case dim(stage: Int)
    case off
}

enum DimCommand: Equatable {
    case setGauge(Double)
    case showOverlay(alpha: Double)
    case hideOverlay
}

struct DimMachine {
    static let pinnedGauge = 0.25
    static let stageAlphas: [Double] = [0.4, 0.6, 0.8]
    static let epsilon = 0.05
    static let settleInterval = 0.3

    private(set) var state: DimState = .normal
    private var previousGauge: Double?
    private var pending: (deadline: TimeInterval, retries: Int)?

    mutating func handle(
        gauge: Double,
        now: TimeInterval,
        isDark: () -> Bool
    ) -> [DimCommand] {
        if let pending {
            if abs(gauge - Self.pinnedGauge) <= Self.epsilon {
                self.pending = nil
                previousGauge = gauge
                return []
            }

            if gauge > Self.pinnedGauge + Self.epsilon {
                self.pending = nil
            } else if now < pending.deadline {
                guard pending.retries < 3 else { return [] }
                self.pending = (pending.deadline, pending.retries + 1)
                return [.setGauge(Self.pinnedGauge)]
            } else {
                self.pending = nil
            }
        }

        var commands: [DimCommand] = []
        switch state {
        case .normal:
            if let previousGauge,
               previousGauge > Self.epsilon,
               gauge <= Self.epsilon,
               isDark() {
                state = .dim(stage: 0)
                commands = [
                    .setGauge(Self.pinnedGauge),
                    .showOverlay(alpha: Self.stageAlphas[0])
                ]
            }
        case .dim(let stage):
            if gauge > Self.pinnedGauge + Self.epsilon {
                state = .normal
                commands = [.hideOverlay]
            } else if gauge < Self.pinnedGauge - Self.epsilon {
                if !isDark() {
                    state = .normal
                    commands = [.hideOverlay]
                } else if stage < Self.stageAlphas.count - 1 {
                    let nextStage = stage + 1
                    state = .dim(stage: nextStage)
                    commands = [
                        .setGauge(Self.pinnedGauge),
                        .showOverlay(alpha: Self.stageAlphas[nextStage])
                    ]
                } else {
                    state = .off
                    commands = [.hideOverlay]
                }
            }
        case .off:
            if gauge > Self.epsilon {
                state = .normal
            }
        }

        if commands.contains(where: {
            if case .setGauge = $0 { return true }
            return false
        }) {
            pending = (now + Self.settleInterval, 0)
            previousGauge = Self.pinnedGauge
        } else {
            previousGauge = gauge
        }
        return commands
    }

    mutating func reset() -> [DimCommand] {
        state = .normal
        previousGauge = nil
        pending = nil
        return [.hideOverlay]
    }
}
