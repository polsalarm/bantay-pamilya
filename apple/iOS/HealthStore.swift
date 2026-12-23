import Foundation
import HealthKit

/// Reads blood pressure, heart rate, steps and sleep from Apple Health, and (debug) seeds synthetic samples.
/// The simulator's Health app starts empty; the hackathon allows synthetic data only.
@MainActor
final class HealthStore: ObservableObject {
    struct Week { var bp: [BPReading] = []; var hr: [Reading] = []; var sleep: [Reading] = []; var steps: [Reading] = [] }

    @Published var week: Week?
    @Published var status: String?
    @Published var busy = false
    @Published var connected = UserDefaults.standard.bool(forKey: "hk.connected")

    private let store = HKHealthStore()
    private let sys = HKQuantityType(.bloodPressureSystolic)
    private let dia = HKQuantityType(.bloodPressureDiastolic)
    private let hr = HKQuantityType(.heartRate)
    private let steps = HKQuantityType(.stepCount)
    private let sleep = HKCategoryType(.sleepAnalysis)
    private let bp = HKCorrelationType(.bloodPressure)
    static let demoKey = "BantayPamilyaDemo"

    var available: Bool { HKHealthStore.isHealthDataAvailable() }

    func connect() async {
        guard available else { status = "Apple Health isn't available on this device."; return }
        do {
            let types: Set<HKSampleType> = [sys, dia, hr, steps, sleep]
            try await store.requestAuthorization(toShare: types, read: types)
            connected = true
            UserDefaults.standard.set(true, forKey: "hk.connected")
            await load()
        } catch { status = "Couldn't connect to Apple Health: \(error.localizedDescription)" }
    }

    // MARK: read

    func load() async {
        guard available, connected else { return }
        busy = true; defer { busy = false }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let start = cal.date(byAdding: .day, value: -6, to: today)!
        let range = HKQuery.predicateForSamples(withStart: start, end: .now)
        var w = Week()
        do {
            // Blood pressure: the first reading each day (morning).
            let corr = try await HKSampleQueryDescriptor(predicates: [.correlation(type: bp, predicate: range)],
                                                          sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
            var seen = Set<Date>()
            for c in corr {
                let day = cal.startOfDay(for: c.startDate)
                guard !seen.contains(day),
                      let s = (c.objects(for: sys).first as? HKQuantitySample)?.quantity.doubleValue(for: .millimeterOfMercury()),
                      let d = (c.objects(for: dia).first as? HKQuantitySample)?.quantity.doubleValue(for: .millimeterOfMercury()) else { continue }
                seen.insert(day)
                w.bp.append(BPReading(date: c.startDate, sys: Int(s.rounded()), dia: Int(d.rounded())))
            }
            w.hr = try await daily(hr, options: .discreteAverage, unit: .count().unitDivided(by: .minute()), start: start) { $0.averageQuantity() }
            w.steps = try await daily(steps, options: .cumulativeSum, unit: .count(), start: start) { $0.sumQuantity() }

            // Sleep: hours asleep for the night that ends on each day.
            let asleep: Set<Int> = [HKCategoryValueSleepAnalysis.asleepCore, .asleepDeep, .asleepREM, .asleepUnspecified].map(\.rawValue).reduce(into: []) { $0.insert($1) }
            let nights = try await HKSampleQueryDescriptor(predicates: [.categorySample(type: sleep, predicate: HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-12 * 3600), end: .now))],
                                                           sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
            var hours: [Date: Double] = [:]
            for n in nights where asleep.contains(n.value) {
                hours[cal.startOfDay(for: n.endDate), default: 0] += n.endDate.timeIntervalSince(n.startDate) / 3600
            }
            w.sleep = hours.keys.sorted().filter { $0 >= start }.map { Reading(date: $0.addingTimeInterval(6 * 3600), value: (hours[$0]! * 10).rounded() / 10) }
            week = w
            status = nil
        } catch {
            status = "Couldn't read Apple Health: \(error.localizedDescription)"
        }
    }

    private func daily(_ type: HKQuantityType, options: HKStatisticsOptions, unit: HKUnit, start: Date, value: @escaping (HKStatistics) -> HKQuantity?) async throws -> [Reading] {
        let q = HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: .now)),
                                                      options: options, anchorDate: start, intervalComponents: DateComponents(day: 1))
        let coll = try await q.result(for: store)
        var out: [Reading] = []
        coll.enumerateStatistics(from: start, to: .now) { s, _ in
            if let v = value(s)?.doubleValue(for: unit) { out.append(Reading(date: s.startDate.addingTimeInterval(21 * 3600), value: v.rounded())) }
        }
        return out
    }

    // MARK: debug: seed synthetic samples

    func seedDemo() async {
        guard available else { return }
        if !connected { await connect() }
        busy = true; defer { busy = false }
        let meta: [String: Any] = [Self.demoKey: true]
        let mine = HKQuery.predicateForObjects(withMetadataKey: Self.demoKey)
        for t in [sys, dia, hr, steps, sleep] as [HKObjectType] { _ = try? await store.deleteObjects(of: t, predicate: mine) }

        // A fictional, gently worsening week: short sleep and fewer steps, BP creeping up.
        let bpWeek = [(128, 82), (131, 84), (126, 80), (135, 86), (129, 83), (138, 88), (144, 92)]
        let hrWeek = [68.0, 70, 67, 74, 69, 72, 77]
        let sleepWeek = [7.0, 6.4, 6.8, 5.2, 6.9, 6.1, 4.9]
        let stepsWeek = [5200.0, 6100, 4800, 5600, 4300, 3900, 2600]
        let cal = Calendar.current
        let now = Date.now
        var samples: [HKObject] = []
        let mmHg = HKUnit.millimeterOfMercury(), bpm = HKUnit.count().unitDivided(by: .minute())

        for i in 0..<7 {
            let day = cal.date(byAdding: .day, value: i - 6, to: cal.startOfDay(for: now))!
            func at(_ h: Double) -> Date { day.addingTimeInterval(h * 3600) }
            let isToday = i == 6

            let t = isToday ? min(at(7.5), now.addingTimeInterval(-15 * 60)) : at(7.5)
            let s = HKQuantitySample(type: sys, quantity: .init(unit: mmHg, doubleValue: Double(bpWeek[i].0)), start: t, end: t, metadata: meta)
            let d = HKQuantitySample(type: dia, quantity: .init(unit: mmHg, doubleValue: Double(bpWeek[i].1)), start: t, end: t, metadata: meta)
            samples.append(HKCorrelation(type: bp, start: t, end: t, objects: [s, d], metadata: meta))

            for (k, h) in [8.0, 11, 14, 17, 20].enumerated() where at(h) < now {
                let v = hrWeek[i] + Double([-3, 1, 4, 0, -2][k])
                samples.append(HKQuantitySample(type: hr, quantity: .init(unit: bpm, doubleValue: v), start: at(h), end: at(h), metadata: meta))
            }
            for (k, h) in [8.0, 12, 15, 18].enumerated() {
                let end = min(at(h + 2), now)
                guard end > at(h) else { continue }
                let share = [0.3, 0.25, 0.2, 0.25][k]
                samples.append(HKQuantitySample(type: steps, quantity: .init(unit: .count(), doubleValue: (stepsWeek[i] * share).rounded()), start: at(h), end: end, metadata: meta))
            }
            // The night before this day: in bed 22:30, asleep 22:45 for sleepWeek[i] hours.
            let asleepStart = at(-1.25)
            samples.append(HKCategorySample(type: sleep, value: HKCategoryValueSleepAnalysis.inBed.rawValue, start: at(-1.5), end: asleepStart.addingTimeInterval(sleepWeek[i] * 3600 + 600), metadata: meta))
            samples.append(HKCategorySample(type: sleep, value: HKCategoryValueSleepAnalysis.asleepCore.rawValue, start: asleepStart, end: asleepStart.addingTimeInterval(sleepWeek[i] * 3600), metadata: meta))
        }
        do {
            try await store.save(samples)
            status = "Added 7 days of synthetic Health samples."
        } catch {
            status = "Couldn't write samples: \(error.localizedDescription)"
        }
        await load()
    }

    // MARK: share with the family

    func upload(member: String) async throws {
        guard let w = week else { throw APIError(message: "Connect Apple Health first.") }
        let iso = ISO8601DateFormatter()
        try await API.uploadVitals(member: member, [
            "bp": w.bp.map { ["date": iso.string(from: $0.date), "sys": $0.sys, "dia": $0.dia] },
            "hr": w.hr.map { ["date": iso.string(from: $0.date), "value": $0.value] },
            "sleep": w.sleep.map { ["date": iso.string(from: $0.date), "value": $0.value] },
            "steps": w.steps.map { ["date": iso.string(from: $0.date), "value": $0.value] },
        ])
    }
}
