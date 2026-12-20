import XCTest
@testable import VitalCockpit

final class ProfileCacheTests: XCTestCase {
    func testWarmSwitchesReuseCalculationsAndEditsInvalidateOnlyTheirProfile() async throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Synthetic cache tests run only in the simulator.")
        #else
        await MainActor.run {
            let model = AppModel()
            let original = model.activeProfileID
            let a = model.addProfile(name: "Cache fixture A")
            model.addLab(LabEntry(id: "a", date: "2026-03-01", key: "ldl", value: 100))
            XCTAssertEqual(model.latestLabs["ldl"]?.value, 100)
            XCTAssertEqual(model.periodMetrics.first { $0.id.hasPrefix("lab/ldl/") }?.samples.first?.value, 100)
            let b = model.addProfile(name: "Cache fixture B")
            XCTAssertTrue(model.latestLabs.isEmpty)
            XCTAssertFalse(model.periodMetrics.contains { $0.id.hasPrefix("lab/") })
            model.addLab(LabEntry(id: "b", date: "2026-03-01", key: "ldl", value: 200))
            _ = model.latestLabs; _ = model.periodMetrics
            let bodyBuilds = model.performanceCache.bodyBuildCount
            let metricBuilds = model.performanceCache.metricBuildCount
            let start = Date()
            for _ in 0..<20 {
                model.switchProfile(to: a.id)
                XCTAssertEqual(model.latestLabs["ldl"]?.value, 100)
                XCTAssertEqual(model.periodMetrics.first { $0.id.hasPrefix("lab/ldl/") }?.samples.first?.value, 100)
                model.switchProfile(to: b.id)
                XCTAssertEqual(model.latestLabs["ldl"]?.value, 200)
                XCTAssertEqual(model.periodMetrics.first { $0.id.hasPrefix("lab/ldl/") }?.samples.first?.value, 200)
            }
            print("WARM_PROFILE_SWITCHES_40_MS", Int(Date().timeIntervalSince(start) * 1000))
            XCTAssertEqual(model.performanceCache.bodyBuildCount, bodyBuilds)
            XCTAssertEqual(model.performanceCache.metricBuildCount, metricBuilds)
            model.switchProfile(to: a.id)
            model.addLab(LabEntry(id: "a", date: "2026-03-01", key: "ldl", value: 125))
            XCTAssertEqual(model.latestLabs["ldl"]?.value, 125)
            XCTAssertEqual(model.periodMetrics.first { $0.id.hasPrefix("lab/ldl/") }?.samples.first?.value, 125)
            XCTAssertEqual(model.performanceCache.bodyBuildCount, bodyBuilds + 1)
            XCTAssertEqual(model.performanceCache.metricBuildCount, metricBuilds + 1)
            let food = NutritionMath.presets[0].entry(grams: 100, date: "2026-03-01", time: Date())
            model.addFood(food)
            XCTAssertEqual(model.periodMetrics.first { $0.id == "kcal" }?.samples.first?.value, food.kcal)
            model.switchProfile(to: b.id)
            XCTAssertTrue(model.foodEntries(on: "2026-03-01").isEmpty)
            XCTAssertFalse(model.periodMetrics.contains { $0.id == "kcal" })
            XCTAssertEqual(model.latestLabs["ldl"]?.value, 200)
            model.switchProfile(to: original)
            model.deleteProfile(id: a.id); model.deleteProfile(id: b.id)
            model.profileStore.flushPendingSaves()
        }
        #endif
    }
}
