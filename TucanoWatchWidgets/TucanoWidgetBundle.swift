import SwiftUI
import WidgetKit

@main
struct TucanoWidgetBundle: WidgetBundle {
    var body: some Widget {
        PendingWidget()
        RepliesWidget()
    }
}
