import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 자유 메모 → 기록 후보 (FR-AI-04). 후보는 사용자가 하나씩 확인한 것만 저장한다.
struct NoteStructuringView: View {
    let pet: CDPet
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var running = false
    @State private var requestID = UUID()
    @State private var candidates: [Draft] = []
    @State private var failure: AIService.AIError?
    @State private var showingConsent = false
    @State private var showingPaywall = false
    @State private var safetyNotice = false

    struct Draft: Identifiable {
        let id = UUID()
        var include = true
        var kind: EntryKind
        var date: Date
        var summary: String
        var payload: EntryPayload
    }

    var body: some View {
        NavigationStack {
            Form {
                if env.entitlement != .pro {
                    Section {
                        Text("AI 기능은 꼬리노트 Pro에서 쓸 수 있어요.")
                        Button("Pro 알아보기") { showingPaywall = true }
                    }
                }
                Section {
                    TextField("예: 아침 8시 사료 다 먹고 9시에 40분 산책. 오후에 한 번 토함.", text: $note, axis: .vertical)
                        .lineLimit(4...10)
                } header: {
                    Text("\(pet.displayName)의 하루 메모")
                } footer: {
                    Text("메모의 이름은 가린 뒤 AI로 보내고, 만든 기록 후보는 저장 전에 하나씩 확인할 수 있어요.")
                }
                if candidates.isEmpty {
                    Section {
                        Button {
                            Task { await run() }
                        } label: {
                            HStack { Spacer(); if running { ProgressView() } else { Label("기록 후보 만들기 (1회)", systemImage: "sparkles") }; Spacer() }
                        }
                        .disabled(running || note.nilIfBlank == nil || env.entitlement != .pro)
                    }
                } else {
                    if safetyNotice {
                        Section {
                            Label("응급일 수 있는 내용이 있어요. 걱정되면 바로 동물병원에 문의하세요.", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                        }
                    }
                    Section {
                        ForEach($candidates) { $draft in
                            VStack(alignment: .leading, spacing: Spacing.xs) {
                                Toggle(isOn: $draft.include) {
                                    Label(draft.kind.title, systemImage: draft.kind.symbolName).font(.subheadline.weight(.semibold))
                                }
                                DatePicker("시각", selection: $draft.date)
                                TextField("내용", text: $draft.summary, axis: .vertical)
                            }
                        }
                    } header: {
                        Label("AI가 만든 후보 · 확인 후 저장", systemImage: "sparkles")
                    }
                    Section {
                        Button("선택한 \(candidates.filter(\.include).count)개 저장") { save() }
                            .disabled(!candidates.contains(where: \.include))
                    }
                }
                if let failure {
                    Section { Text(failure.message).foregroundStyle(.secondary) }
                }
                Section { MedicalDisclaimer() }
            }
            .navigationTitle("메모로 한 번에 기록")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .sheet(isPresented: $showingConsent) { AIConsentView() }
            .sheet(isPresented: $showingPaywall) { NavigationStack { PaywallView(reason: .ai) } }
        }
    }

    private func run() async {
        guard env.ai.hasConsent else {
            showingConsent = true
            return
        }
        running = true
        failure = nil
        defer { running = false }
        let names = Array(Set([env.settings.authorName].compactMap { $0 }))
        let pseudonymizer = Pseudonymizer(petNames: [pet.displayName], peopleNames: names)
        let today = LocalDate(Date(), in: .current).isoString
        let context = AIService.Context(species: pet.species.title, ageText: nil, weightText: nil, periodStart: today, periodEnd: today, records: [], gaps: nil)
        do {
            let response = try await env.ai.run(feature: .structureNote, tier: .standard, context: context, note: pseudonymizer.redact(note),
                                                locale: Locale.current.language.languageCode?.identifier ?? "ko",
                                                transactionID: env.purchases.latestTransactionID, requestID: requestID)
            safetyNotice = response.safetyNotice
            candidates = (response.candidates ?? []).compactMap(draft(from:))
            if candidates.isEmpty { failure = .refused }
        } catch {
            failure = error
        }
    }

    /// AI 후보를 앱 기록으로 바꾼다. 알 수 없는 유형은 메모로 남긴다.
    private func draft(from candidate: AIService.Candidate) -> Draft? {
        let date = Self.date(candidate.date, candidate.time) ?? Date()
        let kind = EntryKind(rawValue: candidate.kind) ?? .note
        let payload: EntryPayload
        switch kind {
        case .weight where candidate.value > 0:
            payload = .weight(.init(value: candidate.value, unit: WeightUnit(rawValue: candidate.unit.lowercased()) ?? env.settings.weightUnit))
        case .measurement where candidate.value != 0:
            payload = .measurement(.init(name: candidate.summary, value: candidate.value, unit: candidate.unit))
        case .symptom:
            payload = .symptom(.init(signs: [.other], otherDescription: candidate.summary))
        case .vaccination:
            payload = .vaccination(.init(name: candidate.summary))
        case .vetVisit:
            payload = .vetVisit(.init(type: .other, diagnosis: nil, treatment: candidate.summary))
        default:
            payload = kind.defaultPayload(last: nil) ?? .note(.init(title: candidate.summary))
        }
        return Draft(kind: payload.kind, date: date, summary: candidate.summary, payload: payload)
    }

    private func save() {
        guard let petID = pet.id else { return }
        for draft in candidates where draft.include {
            _ = try? env.entries.create(
                EntryDraft(petID: petID, payload: draft.payload, occurredAt: draft.date, note: draft.summary.nilIfBlank),
                author: env.settings.authorName)
        }
        dismiss()
    }

    static func date(_ day: String, _ time: String) -> Date? {
        let date = LocalDate(isoString: day) ?? LocalDate(Date(), in: .current)
        let parts = time.split(separator: ":").compactMap { Int($0) }
        let start = date.startOfDay(in: .current)
        guard parts.count == 2 else { return day.isEmpty && time.isEmpty ? nil : start.addingTimeInterval(12 * 3600) }
        return Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: start)
    }
}
