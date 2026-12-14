import SwiftUI
import WidgetKit

@main
struct DriftScheduleWidgetLauncher {
    static func main() {
        if #available(iOS 17.0, *) {
            DriftScheduleWidgetBundle17.main()
        } else {
            DriftScheduleWidgetBundle16.main()
        }
    }
}

@available(iOS 17.0, *)
struct DriftScheduleWidgetBundle17: WidgetBundle {
    var body: some Widget {
        ScheduleIntentWidget()
        ExamCountdownWidget()
        UtilityWidget()
    }
}

struct DriftScheduleWidgetBundle16: WidgetBundle {
    var body: some Widget {
        ScheduleStaticWidget()
        ExamCountdownWidget()
        UtilityWidget()
    }
}
