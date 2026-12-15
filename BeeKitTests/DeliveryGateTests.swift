import XCTest

@testable import BeeKit

/// Counts how many callers are inside the gate at once, and how many got in at all.
private actor Occupancy {
  private(set) var inside = 0
  private(set) var most = 0
  private(set) var arrivals = 0

  func arrive() {
    inside += 1
    most = max(most, inside)
    arrivals += 1
  }
  func depart() { inside -= 1 }
}

final class DeliveryGateTests: XCTestCase {
  // Replicata: many callers ask for the gate while one holds it. Expectata: nobody gets in until it is released, then
  // all of them do, never more than one at a time.
  func testCallersGoThroughOneAtATime() async {
    let gate = DeliveryGate()
    let occupancy = Occupancy()

    await gate.enter()
    var tasks: [Task<Void, Never>] = []
    for _ in 0..<20 {
      let task = Task {
        await gate.enter()
        await occupancy.arrive()
        try? await Task.sleep(nanoseconds: 2_000_000)
        await occupancy.depart()
        await gate.leave()
      }
      tasks.append(task)
    }
    try? await Task.sleep(nanoseconds: 100_000_000)
    let arrivalsWhileHeld = await occupancy.arrivals
    XCTAssertEqual(arrivalsWhileHeld, 0, "nobody gets in while the gate is held")

    await gate.leave()
    for task in tasks { await task.value }

    let most = await occupancy.most
    let arrivals = await occupancy.arrivals
    XCTAssertEqual(most, 1)
    XCTAssertEqual(arrivals, 20)
  }

  // Replicata: enter and leave with nobody waiting, twice. Expectata: the second enter does not block.
  func testGateReopensAfterLeave() async {
    let gate = DeliveryGate()
    await gate.enter()
    await gate.leave()
    await gate.enter()
    await gate.leave()
  }
}
