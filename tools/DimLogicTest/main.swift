import Foundation

struct Simulation {
    var machine = DimMachine()
    var gauge: Double
    var alpha: Double?
    var now: TimeInterval = 0
    var setCommands: [Double] = []
    var reflectBrightnessWrites = true

    mutating func poll(isDark: Bool) -> [DimCommand] {
        let commands = machine.handle(gauge: gauge, now: now, isDark: { isDark })
        apply(commands)
        return commands
    }

    mutating func key(
        _ transform: (Double) -> Double,
        isDark: Bool
    ) -> (Double, Double?, [DimCommand]) {
        gauge = transform(gauge)
        let commands = poll(isDark: isDark)
        now += 0.1
        _ = poll(isDark: isDark)
        now += 1
        return (gauge, alpha, commands)
    }

    mutating func apply(_ commands: [DimCommand]) {
        for command in commands {
            switch command {
            case .setGauge(let value):
                if reflectBrightnessWrites {
                    gauge = value
                }
                setCommands.append(value)
            case .showOverlay(let value):
                alpha = value
            case .hideOverlay:
                alpha = nil
            }
        }
    }
}

func fail(_ message: String) -> Never {
    fputs("FAIL: \(message)\n", stderr)
    exit(1)
}

func expect(
    _ actual: (Double, Double?),
    _ gauge: Double,
    _ alpha: Double?,
    _ context: String
) {
    guard abs(actual.0 - gauge) <= 0.000001,
          actual.1 == alpha else {
        fail("\(context): expected (\(gauge), \(String(describing: alpha))), got (\(actual.0), \(String(describing: actual.1)))")
    }
}

func expectCommands(
    _ actual: [DimCommand],
    _ expected: [DimCommand],
    _ context: String
) {
    guard actual == expected else {
        fail("\(context): expected \(expected), got \(actual)")
    }
}

func lower(_ gauge: Double) -> Double {
    gauge <= 1 ? 0 : gauge - 1
}

func floorRaise(_ gauge: Double) -> Double {
    floor(gauge) + 1
}

func plusOne(_ gauge: Double) -> Double {
    gauge + 1
}

func enterStage(_ stage: Int, using sim: inout Simulation, isDark: Bool = true) {
    for _ in 0...(stage + 1) {
        _ = sim.key(lower, isDark: isDark)
    }
}

var descent = Simulation(gauge: 2)
let descentExpected: [(Double, Double?)] = [
    (1, nil),
    (0.25, 0.4),
    (0.25, 0.6),
    (0.25, 0.8),
    (0, nil),
    (0, nil)
]
for (index, expected) in descentExpected.enumerated() {
    let result = descent.key(lower, isDark: true)
    expect((result.0, result.1), expected.0, expected.1, "dark descent \(index + 1)")
}

var ascent = Simulation(gauge: 0)
for expectedGauge in [1.0, 2.0, 3.0] {
    let beforeSets = ascent.setCommands.count
    let result = ascent.key(floorRaise, isDark: true)
    expect((result.0, result.1), expectedGauge, nil, "dark ascent to \(expectedGauge)")
    guard result.2.allSatisfy({
        if case .setGauge = $0 { return false }
        return true
    }) else {
        fail("dark ascent must not set brightness")
    }
    guard ascent.setCommands.count == beforeSets else {
        fail("dark ascent must not set brightness during settling polls")
    }
}

for stage in 0...2 {
    for (name, raise) in [("floor", floorRaise), ("plus-one", plusOne)] {
        var simulation = Simulation(gauge: 2)
        enterStage(stage, using: &simulation)
        let beforeSets = simulation.setCommands.count
        let result = simulation.key(raise, isDark: true)
        let expectedGauge = raise(0.25)
        expect((result.0, result.1), expectedGauge, nil, "stage \(stage) \(name) ascent")
        expectCommands(result.2, [.hideOverlay], "stage \(stage) \(name) ascent commands")
        guard simulation.setCommands.count == beforeSets else {
            fail("stage \(stage) \(name) ascent must not set brightness")
        }
    }
}

var intermediate = Simulation(gauge: 2)
enterStage(0, using: &intermediate)
intermediate.gauge = 0.1
let intermediateCommands = intermediate.poll(isDark: true)
expect((intermediate.gauge, intermediate.alpha), 0.25, 0.6, "intermediate dim value")
expectCommands(
    intermediateCommands,
    [.setGauge(0.25), .showOverlay(alpha: 0.6)],
    "intermediate dim commands"
)

var retry = Simulation(gauge: 1)
_ = retry.poll(isDark: true)
retry.gauge = 0
let firstDim = retry.poll(isDark: true)
expect((retry.gauge, retry.alpha), 0.25, 0.4, "initial pin")
expectCommands(
    firstDim,
    [.setGauge(0.25), .showOverlay(alpha: 0.4)],
    "initial pin commands"
)
retry.gauge = 0
retry.now += 0.1
let retryCommands = retry.poll(isDark: true)
expect((retry.gauge, retry.alpha), 0.25, 0.4, "pin retry")
expectCommands(retryCommands, [.setGauge(0.25)], "pin retry commands")

var delayedPin = Simulation(gauge: 1, reflectBrightnessWrites: false)
_ = delayedPin.poll(isDark: true)
delayedPin.gauge = 0
let delayedInitial = delayedPin.poll(isDark: true)
expect((delayedPin.gauge, delayedPin.alpha), 0, 0.4, "unconfirmed initial pin")
expectCommands(
    delayedInitial,
    [.setGauge(0.25), .showOverlay(alpha: 0.4)],
    "unconfirmed initial pin commands"
)
for poll in 1...4 {
    delayedPin.now += 0.1
    let commands = delayedPin.poll(isDark: true)
    guard delayedPin.machine.state == .dim(stage: 0),
          delayedPin.alpha == 0.4 else {
        fail("unconfirmed pin advanced stage at delayed poll \(poll)")
    }
    expectCommands(commands, [.setGauge(0.25)], "unconfirmed pin retry \(poll)")
}
delayedPin.now += 0.2
let timedOutPin = delayedPin.poll(isDark: true)
expect((delayedPin.gauge, delayedPin.alpha), 0, nil, "unconfirmed pin timeout")
guard delayedPin.machine.state == .off else {
    fail("unconfirmed pin did not turn off at timeout")
}
expectCommands(timedOutPin, [.hideOverlay], "unconfirmed pin timeout commands")

var heldFromDim = Simulation(gauge: 2)
enterStage(0, using: &heldFromDim)
heldFromDim.reflectBrightnessWrites = false
heldFromDim.gauge = 0
let heldFromDimStart = heldFromDim.poll(isDark: true)
expectCommands(
    heldFromDimStart,
    [.setGauge(0.25), .showOverlay(alpha: 0.6)],
    "hold from dim(0) start commands"
)
var heldFromDimOff = false
for _ in 1...20 {
    heldFromDim.now += 0.1
    let commands = heldFromDim.poll(isDark: true)
    if heldFromDim.machine.state == .off {
        heldFromDimOff = true
    }
    if heldFromDimOff {
        guard commands.allSatisfy({
            if case .setGauge = $0 { return false }
            return true
        }) else {
            fail("hold from dim(0) set brightness after turning off")
        }
    }
}
expect((heldFromDim.gauge, heldFromDim.alpha), 0, nil, "hold from dim(0)")
guard heldFromDim.machine.state == .off,
      heldFromDim.setCommands.filter({ $0 == 0.25 }).count <= 7 else {
    fail("hold from dim(0) did not time out within the retry limit")
}

var heldFromNormal = Simulation(gauge: 1, reflectBrightnessWrites: false)
_ = heldFromNormal.poll(isDark: true)
heldFromNormal.gauge = 0
_ = heldFromNormal.poll(isDark: true)
var heldFromNormalOff = false
for _ in 1...20 {
    heldFromNormal.now += 0.1
    let commands = heldFromNormal.poll(isDark: true)
    if heldFromNormal.machine.state == .off {
        heldFromNormalOff = true
    }
    if heldFromNormalOff {
        guard commands.allSatisfy({
            if case .setGauge = $0 { return false }
            return true
        }) else {
            fail("hold from normal set brightness after turning off")
        }
    }
}
expect((heldFromNormal.gauge, heldFromNormal.alpha), 0, nil, "hold from normal")
guard heldFromNormal.machine.state == .off,
      heldFromNormal.setCommands.filter({ $0 == 0.25 }).count <= 7 else {
    fail("hold from normal did not time out within the retry limit")
}

var shortOverride = Simulation(gauge: 2)
enterStage(0, using: &shortOverride)
shortOverride.reflectBrightnessWrites = false
shortOverride.gauge = 0
let shortOverrideStart = shortOverride.poll(isDark: true)
expectCommands(
    shortOverrideStart,
    [.setGauge(0.25), .showOverlay(alpha: 0.6)],
    "short override start commands"
)
for _ in 1...3 {
    shortOverride.now += 0.1
    _ = shortOverride.poll(isDark: true)
}
shortOverride.gauge = 0.25
shortOverride.now += 0.1
_ = shortOverride.poll(isDark: true)
expect((shortOverride.gauge, shortOverride.alpha), 0.25, 0.6, "short override confirmed")
guard shortOverride.machine.state == .dim(stage: 1) else {
    fail("short override advanced or turned off after confirmation")
}
shortOverride.now += 1
_ = shortOverride.poll(isDark: true)
guard shortOverride.machine.state != .off else {
    fail("short override turned off after pin confirmation")
}

var raiseAfterHold = Simulation(gauge: 1, reflectBrightnessWrites: false)
_ = raiseAfterHold.poll(isDark: true)
raiseAfterHold.gauge = 0
_ = raiseAfterHold.poll(isDark: true)
for _ in 1...5 {
    raiseAfterHold.now += 0.1
    _ = raiseAfterHold.poll(isDark: true)
}
guard raiseAfterHold.machine.state == .off else {
    fail("hold did not turn off before upper key")
}
let setsBeforeRaiseAfterHold = raiseAfterHold.setCommands.count
raiseAfterHold.gauge = 1
raiseAfterHold.now += 0.1
let raiseAfterHoldCommands = raiseAfterHold.poll(isDark: true)
expect((raiseAfterHold.gauge, raiseAfterHold.alpha), 1, nil, "upper key after hold")
expectCommands(raiseAfterHoldCommands, [], "upper key after hold commands")
guard raiseAfterHold.machine.state == .normal,
      raiseAfterHold.setCommands.count == setsBeforeRaiseAfterHold else {
    fail("upper key after hold must restore normal without setting brightness")
}

var interrupted = Simulation(gauge: 1)
_ = interrupted.poll(isDark: true)
interrupted.gauge = 0
_ = interrupted.poll(isDark: true)
interrupted.gauge = 1
interrupted.now += 0.1
let interruptedCommands = interrupted.poll(isDark: true)
expect((interrupted.gauge, interrupted.alpha), 1, nil, "pin interrupted by upper key")
expectCommands(interruptedCommands, [.hideOverlay], "pin interrupted commands")
guard interrupted.setCommands.count == 1 else {
    fail("upper key after pin must not resend brightness")
}

var brightZero = Simulation(gauge: 1)
_ = brightZero.poll(isDark: true)
brightZero.gauge = 0
let brightZeroCommands = brightZero.poll(isDark: false)
expect((brightZero.gauge, brightZero.alpha), 0, nil, "bright 1 to 0")
expectCommands(brightZeroCommands, [], "bright 1 to 0 commands")

var brightDim = Simulation(gauge: 2)
enterStage(1, using: &brightDim)
brightDim.gauge = 0
let brightDimCommands = brightDim.poll(isDark: false)
expect((brightDim.gauge, brightDim.alpha), 0.25, 0.8, "bright lower from dim(1)")
expectCommands(
    brightDimCommands,
    [.setGauge(0.25), .showOverlay(alpha: 0.8)],
    "bright lower commands"
)

print("DimLogic tests passed")
