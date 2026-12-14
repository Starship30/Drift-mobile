import Foundation

public struct DormRoomOption: Codable, Hashable, Identifiable {
    public var id: String { roomId }
    public let roomId: String
    public let label: String
}

public struct UtilityMeter: Codable, Hashable, Identifiable {
    public var id: String { eqptId.isEmpty ? shortLabel : eqptId }
    public let areaName: String
    public let roomId: String
    public let eqptId: String
    public let categoryName: String
    public let shortLabel: String
    public let eqptName: String
    public let surplus: Double
    public let surplusText: String
    public let unit: String
    public let isWater: Bool

    public var isLowBalance: Bool {
        isLowBalance(electricThreshold: 15.0, waterThreshold: 3.0)
    }

    public var isCriticalBalance: Bool {
        isCriticalBalance(electricThreshold: 15.0, waterThreshold: 3.0)
    }

    public func isLowBalance(electricThreshold: Double, waterThreshold: Double) -> Bool {
        isWater ? surplus < waterThreshold : surplus < electricThreshold
    }

    public func isCriticalBalance(electricThreshold: Double, waterThreshold: Double) -> Bool {
        let threshold = isWater ? waterThreshold : electricThreshold
        return surplus < (threshold * 0.5)
    }
}

public struct NetFeeInfo: Codable, Hashable {
    public let leftMoney: Double
    public let leftMoneyText: String
    public let planName: String
    public let expireDate: String
    public let usedFlowGbText: String
    public let onlineCount: Int
    public let maxOnlineCount: Int

    public func daysUntilExpire(from today: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard expireDate.count >= 10 else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        guard let exp = f.date(from: String(expireDate.prefix(10))) else { return nil }
        let start = calendar.startOfDay(for: today)
        let target = calendar.startOfDay(for: exp)
        return calendar.dateComponents([.day], from: start, to: target).day
    }

    public var isExpiringSoon: Bool {
        if let days = daysUntilExpire() {
            return days <= 3
        }
        return false
    }
}

public struct UtilitySnapshot: Codable {
    public let roomLabel: String
    public let meters: [UtilityMeter]
    public let netFee: NetFeeInfo?
    public let availableRooms: [DormRoomOption]
    public let updatedAtMillis: Int64

    public var hasData: Bool {
        !meters.isEmpty || netFee != nil
    }

    public init(
        roomLabel: String = "",
        meters: [UtilityMeter] = [],
        netFee: NetFeeInfo? = nil,
        availableRooms: [DormRoomOption] = [],
        updatedAtMillis: Int64 = 0
    ) {
        self.roomLabel = roomLabel
        self.meters = meters
        self.netFee = netFee
        self.availableRooms = availableRooms
        self.updatedAtMillis = updatedAtMillis
    }
}
