import CoreData
import KkoriPersistence
import SwiftUI

/// 더보기 (S-60).
struct MoreView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink(value: MoreRoute.pets) { Label("반려동물", systemImage: "pawprint.fill") }
                    NavigationLink(value: MoreRoute.reports) { Label("리포트", systemImage: "doc.richtext.fill") }
                }
                Section {
                    NavigationLink(value: MoreRoute.pro) { Label("꼬리노트 Pro", systemImage: "star.fill") }
                }
                Section {
                    NavigationLink(value: MoreRoute.settings) { Label("설정", systemImage: "gearshape.fill") }
                }
            }
            .navigationTitle("더보기")
            .navigationDestination(for: MoreRoute.self) { route in
                switch route {
                case .pets: PetListView()
                case .reports: ReportsView()
                case .pro: PaywallView(reason: .settings, showsClose: false)
                case .settings: SettingsView()
                }
            }
            .navigationDestination(for: CDPet.self) { PetProfileView(pet: $0) }
        }
    }
}

enum MoreRoute: Hashable {
    case pets, reports, pro, settings
}
