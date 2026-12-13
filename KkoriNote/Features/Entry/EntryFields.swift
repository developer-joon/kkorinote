import KkoriDomain
import SwiftUI

/// 유형별 입력 필드 (FEATURE_SPEC §3.1).
struct EntryFields: View {
    let kind: EntryKind
    @Binding var form: EntryForm

    var body: some View {
        switch kind {
        case .meal: meal
        case .water: water
        case .walk: walk
        case .potty: potty
        case .weight: weight
        case .measurement: measurement
        case .symptom: symptom
        case .grooming: grooming
        case .heat: heat
        case .note: noteFields
        case .vaccination: vaccination
        case .vetVisit: vetVisit
        case .dose: EmptyView()
        }
    }

    private var meal: some View {
        Section {
            Picker("종류", selection: $form.food) {
                ForEach(EntryPayload.FoodType.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            HStack {
                TextField("양 (선택)", value: $form.mealAmount, format: .number)
                    .keyboardType(.decimalPad)
                Picker("단위", selection: $form.mealUnit) {
                    ForEach(["g", String(localized: "컵"), String(localized: "개")], id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
            }
            Picker("먹은 정도", selection: $form.eaten) {
                Text("선택 안 함").tag(EntryPayload.EatenPortion?.none)
                ForEach(EntryPayload.EatenPortion.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
            }
        }
    }

    private var water: some View {
        Section {
            LabeledContent("양 (ml)") {
                TextField("선택", value: $form.waterML, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private var walk: some View {
        Section {
            Picker("종류", selection: $form.activity) {
                ForEach(EntryPayload.Activity.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            LabeledContent("시간 (분)") {
                TextField("선택", value: $form.durationMinutes, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("거리 (km)") {
                TextField("선택", value: $form.distanceKm, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private var potty: some View {
        Section {
            Picker("종류", selection: $form.pottyType) {
                ForEach(EntryPayload.PottyType.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("상태", selection: $form.pottyCondition) {
                ForEach(EntryPayload.PottyCondition.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            TextField("색 (선택)", text: $form.pottyColor)
        }
    }

    private var weight: some View {
        Section {
            HStack {
                TextField("체중", value: $form.weightValue, format: .number)
                    .keyboardType(.decimalPad)
                Picker("단위", selection: $form.weightUnit) {
                    ForEach(WeightUnit.allCases, id: \.self) { Text($0.symbol).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
            }
            Picker("측정 장소", selection: $form.weighMethod) {
                ForEach(EntryPayload.WeighMethod.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Toggle("그래프에서 제외", isOn: $form.excludedFromChart)
        } footer: {
            Text("잘못 입력한 값은 삭제하지 않고 그래프에서만 제외할 수 있어요.")
        }
    }

    private var measurement: some View {
        Section {
            Picker("항목", selection: $form.measurementIsTemperature) {
                Text("체온").tag(true)
                Text("직접 입력").tag(false)
            }
            .pickerStyle(.segmented)
            .onChange(of: form.measurementIsTemperature) { _, isTemperature in
                form.measurementUnit = isTemperature ? "°C" : ""
            }
            if !form.measurementIsTemperature {
                TextField("항목 이름", text: $form.measurementName)
            }
            HStack {
                TextField("값", value: $form.measurementValue, format: .number)
                    .keyboardType(.decimalPad)
                if form.measurementIsTemperature {
                    Picker("단위", selection: $form.measurementUnit) {
                        Text("°C").tag("°C")
                        Text("°F").tag("°F")
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 120)
                } else {
                    TextField("단위", text: $form.measurementUnit).frame(maxWidth: 80)
                }
            }
        }
    }

    private var symptom: some View {
        Section {
            MultiChoice(options: EntryPayload.SymptomSign.allCases, selection: $form.signs, title: \.title)
            if form.signs.contains(.other) {
                TextField("어떤 증상인가요?", text: $form.otherSign)
            }
            Picker("보호자가 느낀 정도", selection: $form.severity) {
                Text("약함").tag(1)
                Text("보통").tag(2)
                Text("심함").tag(3)
            }
            .pickerStyle(.segmented)
            LabeledContent("지속 시간 (분)") {
                TextField("선택", value: $form.symptomDurationMinutes, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
        } footer: {
            Text("증상이 심하거나 갑자기 나빠지면 바로 동물병원에 문의하세요.")
        }
    }

    private var grooming: some View {
        Section {
            MultiChoice(options: EntryPayload.GroomingItem.allCases, selection: $form.groomingItems, title: \.title)
        }
    }

    private var heat: some View {
        Section {
            Picker("단계", selection: $form.heatPhase) {
                ForEach(EntryPayload.HeatPhase.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private var noteFields: some View {
        Section {
            TextField("제목 (선택)", text: $form.noteTitle)
        }
    }

    private var vaccination: some View {
        Section {
            TextField("접종 이름", text: $form.vaccineName)
            Toggle("다음 예정일", isOn: $form.hasNextDue.animation())
            if form.hasNextDue {
                DatePicker("예정일", selection: $form.nextDue, displayedComponents: .date)
            }
            TextField("로트 번호 (선택)", text: $form.lotNumber)
        } footer: {
            Text("다음 접종일은 수의사 안내에 따라 입력해 주세요.")
        }
    }

    private var vetVisit: some View {
        Section {
            Picker("종류", selection: $form.visitType) {
                ForEach(EntryPayload.VisitType.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            TextField("들은 진단 내용 (선택)", text: $form.diagnosis, axis: .vertical)
            TextField("처치·처방 (선택)", text: $form.treatment, axis: .vertical)
            LabeledContent("비용") {
                TextField("선택", value: $form.cost, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

/// 여러 개 선택 칩. 선택 상태를 체크 표시로도 보여준다(색만으로 구분하지 않음).
struct MultiChoice<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Set<Option>
    let title: KeyPath<Option, String>

    var body: some View {
        FlowLayout(spacing: Spacing.s) {
            ForEach(options, id: \.self) { option in
                let isOn = selection.contains(option)
                Button {
                    if isOn { selection.remove(option) } else { selection.insert(option) }
                } label: {
                    // Form 행 안의 Label은 제목이 그려지지 않아(아이콘만 보임) 직접 배치한다.
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Color.accentColor)
                        Text(option[keyPath: title])
                            .foregroundStyle(.primary)
                    }
                    .font(.subheadline)
                    .fixedSize()
                    .padding(.horizontal, Spacing.m)
                    .frame(minHeight: minimumTapTarget)
                    .background(isOn ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill), in: .capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.vertical, Spacing.xs)
    }
}

/// 줄바꿈되는 가로 배치.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
