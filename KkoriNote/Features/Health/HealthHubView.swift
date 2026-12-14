import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 건강 허브 (S-30).
struct HealthHubView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink(value: HealthRoute.medications) { Label("약·영양제", systemImage: "pills.fill") }
                    NavigationLink(value: HealthRoute.vaccinations) { Label("예방접종", systemImage: "syringe.fill") }
                    NavigationLink(value: HealthRoute.weight) { Label("체중", systemImage: "scalemass.fill") }
                    NavigationLink(value: HealthRoute.measurements) { Label("기타 측정", systemImage: "chart.xyaxis.line") }
                    NavigationLink(value: HealthRoute.schedule) { Label("병원·일정", systemImage: "calendar") }
                    NavigationLink(value: HealthRoute.visits) { Label("병원 방문 기록", systemImage: "cross.case.fill") }
                    NavigationLink(value: HealthRoute.symptoms) { Label("증상·관찰", systemImage: "eye.fill") }
                    NavigationLink(value: HealthRoute.providers) { Label("동물병원", systemImage: "building.2.fill") }
                }
                Section { MedicalDisclaimer() }
            }
            .diaryListBackground()
            .navigationTitle("건강")
            .safeAreaInset(edge: .top) { PetSwitcher().padding(.vertical, Spacing.s).background(.bar, ignoresSafeAreaEdges: []) }
            .navigationDestination(for: HealthRoute.self) { route in
                switch route {
                case .medications: MedicationListView(petID: env.settings.selectedPetID)
                case .vaccinations: KindHistoryView(kind: .vaccination, petID: env.settings.selectedPetID)
                case .weight: WeightChartView(petID: env.settings.selectedPetID)
                case .measurements: MeasurementChartView(petID: env.settings.selectedPetID)
                case .schedule: ScheduleCalendarView(petID: env.settings.selectedPetID)
                case .symptoms: KindHistoryView(kind: .symptom, petID: env.settings.selectedPetID)
                case .providers: ProviderListView(petID: env.settings.selectedPetID)
                case .visits: KindHistoryView(kind: .vetVisit, petID: env.settings.selectedPetID)
                }
            }
            .navigationDestination(for: CDEntry.self) { EntryDetailView(entry: $0) }
        }
    }
}

enum HealthRoute: Hashable {
    case medications, vaccinations, weight, measurements, visits, schedule, symptoms, providers
}

/// 한 유형의 기록 목록과 추가 버튼.
struct KindHistoryView: View {
    let kind: EntryKind
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @State private var adding = false

    var body: some View {
        TimelineList(petID: petID, search: "", kinds: [kind])
            .navigationTitle(kind.title)
            .toolbar {
                Button("추가", systemImage: "plus") { adding = true }
            }
            .sheet(isPresented: $adding) {
                EntryEditorView(mode: .create(petID: petID, kind: kind))
            }
    }
}
