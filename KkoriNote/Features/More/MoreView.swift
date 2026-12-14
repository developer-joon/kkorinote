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
                if PurchaseService.isOffered {
                    Section {
                        NavigationLink(value: MoreRoute.removeAds) { Label("광고 제거", systemImage: "rectangle.slash") }
                    }
                }
                Section {
                    NavigationLink(value: MoreRoute.settings) { Label("설정", systemImage: "gearshape.fill") }
                }
            }
            .diaryListBackground()
            .navigationTitle("더보기")
            .navigationDestination(for: MoreRoute.self) { route in
                switch route {
                case .pets: PetListView()
                case .reports: ReportsView()
                case .removeAds: RemoveAdsView()
                case .settings: SettingsView()
                }
            }
            .navigationDestination(for: CDPet.self) { PetProfileView(pet: $0) }
        }
    }
}

enum MoreRoute: Hashable {
    case pets, reports, removeAds, settings
}
