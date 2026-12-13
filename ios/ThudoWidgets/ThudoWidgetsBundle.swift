import SwiftUI
import WidgetKit

@main
struct ThudoWidgetsBundle: WidgetBundle {
    var body: some Widget {
        ThudoScheduleWidget()
        ThudoTodoWidget()
        ThudoCampusStatusWidget()
        ThudoOverviewWidget()
        ThudoExamWidget()
        ThudoTermProgressWidget()
        ThudoLaundryWidget()
        ThudoTunetWidget()
        ThudoLearnUpdatesWidget()
        ThudoQuickLaunchWidget()
    }
}
