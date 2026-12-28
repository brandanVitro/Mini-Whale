import Foundation

@main
enum ChargeTest {
    static func main() {
        let limits = ChargeLimit.supported
        func response(_ value: Int, mode: Int, available: [Int]? = nil) -> Data {
            try! JSONSerialization.data(withJSONObject: ["values": available ?? limits, "limit": value, "mode":mode])
        }
        for limit in limits {
            let data = response(limit, mode: limit == 100 ? 0 : 1)
            precondition(ChargeLimit.verified(data, requested: limit)?.limit == limit)
            precondition(ChargeLimit.verified(data, requested: nil)?.values == limits)
        }
        precondition(ChargeLimit.verified(response(70, mode: 1, available: [70,80,100]), requested: nil) == nil)
        precondition(ChargeLimit.verified(response(85, mode: 1), requested: 80) == nil)
        precondition(ChargeLimit.verified(response(80, mode: 3), requested: 80) == nil)
        precondition(ChargeLimit.verified(response(80, mode: 3), requested: nil)?.mode == 3)
        precondition(ChargeLimit.verified(response(80, mode: 1, available: [80,100]), requested: 80)?.limit == 80)
        precondition(ChargeLimit.verified(Data(), requested:nil) == nil)
        print("Charge choices, override handling and readback tests passed")
    }
}
