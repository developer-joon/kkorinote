import Charts
import KkoriDomain
import KkoriPersistence
import SwiftUI
import UIKit

/// 병원 제출용 PDF (FR-RPT-03~07). A4, 시스템 폰트(한글 포함) 임베드, 페이지 번호.
/// 각 항목에 원본 기록 시각을 쓰고, 수정된 기록·그래프 제외 값·AI 생성 내용을 표시한다.
@MainActor
struct VetReportRenderer {
    let data: ReportData
    let options: ReportOptions
    let weightUnit: WeightUnit
    let generatedAt: Date
    let authorName: String?

    private let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    private let margin: CGFloat = 48
    private var contentWidth: CGFloat { page.width - margin * 2 }

    func render() -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: {
            let format = UIGraphicsPDFRendererFormat()
            format.documentInfo = [
                kCGPDFContextTitle as String: String(localized: "\(data.pet.displayName) 건강 기록 리포트"),
                kCGPDFContextCreator as String: "KkoriNote",
            ]
            return format
        }())
        return renderer.pdfData { context in
            var layout = Layout(context: context, page: page, margin: margin)
            layout.newPage()
            drawCover(&layout)
            for section in ReportOptions.Section.allCases where options.sections.contains(section) {
                draw(section, &layout)
            }
            if let questions = options.aiQuestions?.nilIfBlank {
                layout.heading(String(localized: "수의사에게 물어볼 질문 (AI 생성)"))
                layout.paragraph(questions, style: .body)
                layout.paragraph(String(localized: "AI가 보호자의 기록을 바탕으로 만든 초안이며 수의사의 의견이 아닙니다."), style: .caption)
            }
            layout.spacer(16)
            layout.paragraph(String(localized: "꼬리노트는 기록 도구이며 진단이나 치료를 대신하지 않습니다. 이 리포트의 내용은 보호자가 기록한 것입니다."), style: .caption)
            layout.finish()
        }
    }

    // MARK: - Sections

    private func drawCover(_ layout: inout Layout) {
        let pet = data.pet
        layout.paragraph(String(localized: "\(pet.displayName) 건강 기록 리포트"), style: .title)
        let period = "\(data.interval.start.formatted(date: .long, time: .omitted)) ~ \(data.interval.end.addingTimeInterval(-1).formatted(date: .long, time: .omitted))"
        var lines = [
            String(localized: "기간: \(period)"),
            String(localized: "생성: \(generatedAt.formatted(date: .long, time: .shortened)) · 꼬리노트"),
        ]
        if options.includeAuthorNames, let authorName { lines.append(String(localized: "작성: \(authorName)")) }
        layout.paragraph(lines.joined(separator: "\n"), style: .caption)
        layout.spacer(8)

        var info: [(String, String)] = [
            (String(localized: "종류"), [pet.speciesOther ?? pet.species.title, pet.breed].compactMap { $0 }.joined(separator: " · ")),
            (String(localized: "성별"), "\(pet.sex.title) · \(String(localized: "중성화")) \(pet.neuter.title)"),
        ]
        if let birth = pet.birthLocalDate {
            info.append((String(localized: "나이"), "\(PetAge.text(birth: birth, estimated: pet.birthDateEstimated)) (\(birth.isoString))"))
        }
        if let latest = data.weights.filter({ !$0.excluded }).max(by: { $0.date < $1.date }) {
            info.append((String(localized: "최근 체중"), "\(weightUnit.format(WeightUnit.kg.convert(latest.kilograms, to: weightUnit))) (\(latest.date.formatted(date: .abbreviated, time: .omitted)))"))
        }
        if let provider = pet.primaryProvider {
            info.append((String(localized: "주치의"), [provider.name, provider.phone].compactMap { $0 }.joined(separator: " · ")))
        }
        if options.includeIdentifiers {
            if let value = pet.registrationNumber { info.append((String(localized: "동물등록번호"), value)) }
            if let value = pet.microchipNumber { info.append((String(localized: "마이크로칩"), value)) }
            if let value = pet.insuranceInfo { info.append((String(localized: "보험"), value)) }
        }
        layout.table(info)
    }

    private func draw(_ section: ReportOptions.Section, _ layout: inout Layout) {
        switch section {
        case .healthNotes:
            let pet = data.pet
            guard !pet.allergyList.isEmpty || !pet.conditionList.isEmpty || !pet.cautionList.isEmpty else { return }
            layout.heading(section.title)
            var rows: [(String, String)] = []
            if !pet.allergyList.isEmpty { rows.append((String(localized: "알레르기"), pet.allergyList.joined(separator: ", "))) }
            if !pet.conditionList.isEmpty { rows.append((String(localized: "지병"), pet.conditionList.joined(separator: ", "))) }
            if !pet.cautionList.isEmpty { rows.append((String(localized: "주의사항"), pet.cautionList.joined(separator: ", "))) }
            layout.table(rows)
        case .medications:
            guard !data.medications.isEmpty else { return }
            layout.heading(section.title)
            layout.table(data.medications.map { medication in
                (medication.name ?? "", "\(medication.doseDescription) · \(medication.route.title) · \(medication.currentSchedule()?.decodedRule?.summary ?? "")")
            })
        case .doseHistory:
            guard !data.doseStats.isEmpty else { return }
            layout.heading(section.title)
            layout.table(data.doseStats.map { stat in
                (stat.name, String(localized: "예정 \(stat.total)회 · 완료 \(stat.done) · 건너뜀 \(stat.skipped) · 기록 없음 \(stat.missed)"))
            })
        case .vaccinations:
            guard !data.vaccinations.isEmpty else { return }
            layout.heading(section.title)
            layout.table(data.vaccinations.map { entry in
                guard case .vaccination(let v) = entry.decodedPayload else { return ("", "") }
                var value = v.name
                if let due = v.nextDue { value += " · " + String(localized: "다음 예정 \(due.isoString)") }
                return (timestamp(entry), value + edited(entry))
            })
        case .weight:
            guard !data.weightEntries.isEmpty else { return }
            layout.heading(section.title)
            if options.includeWeightChart, let image = weightChartImage() {
                layout.image(image, height: 180)
            }
            if let change = WeightTrend.change(data.weights) {
                let delta = WeightUnit.kg.convert(change.kilograms, to: weightUnit)
                layout.paragraph(String(localized: "기간 중 변화: \(delta > 0 ? "+" : "")\(weightUnit.format(delta)) (\(change.percent.formatted(.number.precision(.fractionLength(1))))%)"), style: .body)
            }
            layout.table(data.weightEntries.map { entry in
                guard case .weight(let w) = entry.decodedPayload else { return ("", "") }
                var value = weightUnit.format(w.unit.convert(w.value, to: weightUnit)) + " · " + w.method.title
                if w.excludedFromChart { value += " " + String(localized: "(보호자가 그래프에서 제외)") }
                return (timestamp(entry), value + edited(entry))
            })
        case .symptoms:
            guard !data.symptoms.isEmpty else { return }
            layout.heading(section.title)
            layout.table(data.symptoms.map { entry in
                var value = entry.decodedPayload?.summary(weightUnit: weightUnit) ?? ""
                if case .symptom(let s) = entry.decodedPayload {
                    if let severity = s.severity { value += " · " + String(localized: "보호자 체감 \(severity)/3") }
                    if let minutes = s.durationMinutes { value += " · " + String(localized: "\(minutes)분") }
                }
                return (timestamp(entry), value + note(entry) + edited(entry))
            })
        case .visits:
            guard !data.visits.isEmpty else { return }
            layout.heading(section.title)
            layout.table(data.visits.map { entry in
                guard case .vetVisit(let v) = entry.decodedPayload else { return ("", "") }
                var parts = [v.type.title]
                if let diagnosis = v.diagnosis { parts.append(String(localized: "들은 내용: \(diagnosis)")) }
                if let treatment = v.treatment { parts.append(String(localized: "처치: \(treatment)")) }
                return (timestamp(entry), parts.joined(separator: " · ") + note(entry) + edited(entry))
            })
        }
    }

    private func timestamp(_ entry: CDEntry) -> String {
        (entry.occurredAt ?? Date()).formatted(date: .numeric, time: .shortened)
    }

    private func edited(_ entry: CDEntry) -> String {
        entry.revision > 0 ? " " + String(localized: "(수정됨)") : ""
    }

    private func note(_ entry: CDEntry) -> String {
        guard options.includeNotes, let note = entry.note else { return "" }
        return "\n" + note
    }

    private func weightChartImage() -> UIImage? {
        let points = data.weights.filter { !$0.excluded }.sorted { $0.date < $1.date }
        guard points.count >= 2 else { return nil }
        let unit = weightUnit
        let chart = Chart(points, id: \.date) { point in
            LineMark(x: .value("날짜", point.date), y: .value("체중", WeightUnit.kg.convert(point.kilograms, to: unit)))
            PointMark(x: .value("날짜", point.date), y: .value("체중", WeightUnit.kg.convert(point.kilograms, to: unit)))
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(unit.symbol)
        .foregroundStyle(.black)
        .frame(width: contentWidth, height: 180)
        .padding(4)
        .background(.white)
        .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: chart)
        renderer.scale = 2
        return renderer.uiImage
    }
}

/// 간단한 세로 흐름 레이아웃. 페이지를 넘기면 머리말·페이지 번호를 그린다.
private struct Layout {
    enum Style { case title, heading, body, caption }

    let context: UIGraphicsPDFRendererContext
    let page: CGRect
    let margin: CGFloat
    var y: CGFloat = 0
    var pageNumber = 0

    init(context: UIGraphicsPDFRendererContext, page: CGRect, margin: CGFloat) {
        self.context = context
        self.page = page
        self.margin = margin
    }

    var width: CGFloat { page.width - margin * 2 }
    var bottom: CGFloat { page.height - margin }

    mutating func newPage() {
        if pageNumber > 0 { drawFooter() }
        context.beginPage()
        pageNumber += 1
        y = margin
    }

    mutating func finish() { drawFooter() }

    private func drawFooter() {
        let text = NSAttributedString(string: "\(pageNumber)", attributes: attributes(.caption))
        let size = text.size()
        text.draw(at: CGPoint(x: (page.width - size.width) / 2, y: page.height - margin / 2 - size.height / 2))
    }

    mutating func ensure(_ height: CGFloat) {
        if y + height > bottom { newPage() }
    }

    mutating func spacer(_ height: CGFloat) { y += height }

    mutating func heading(_ text: String) {
        spacer(14)
        ensure(60)
        paragraph(text, style: .heading)
        let line = UIBezierPath()
        line.move(to: CGPoint(x: margin, y: y))
        line.addLine(to: CGPoint(x: margin + width, y: y))
        UIColor.gray.setStroke()
        line.lineWidth = 0.5
        line.stroke()
        spacer(6)
    }

    mutating func paragraph(_ text: String, style: Style) {
        let string = NSAttributedString(string: text, attributes: attributes(style))
        let height = ceil(string.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil).height)
        ensure(height)
        string.draw(with: CGRect(x: margin, y: y, width: width, height: height), options: [.usesLineFragmentOrigin], context: nil)
        y += height + 4
    }

    mutating func table(_ rows: [(String, String)]) {
        let labelWidth: CGFloat = 120
        for (label, value) in rows {
            let left = NSAttributedString(string: label, attributes: attributes(.caption))
            let right = NSAttributedString(string: value, attributes: attributes(.body))
            let leftHeight = left.boundingRect(with: CGSize(width: labelWidth - 8, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil).height
            let rightHeight = right.boundingRect(with: CGSize(width: width - labelWidth, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil).height
            let height = ceil(max(leftHeight, rightHeight))
            ensure(height + 6)
            left.draw(with: CGRect(x: margin, y: y, width: labelWidth - 8, height: height), options: [.usesLineFragmentOrigin], context: nil)
            right.draw(with: CGRect(x: margin + labelWidth, y: y, width: width - labelWidth, height: height), options: [.usesLineFragmentOrigin], context: nil)
            y += height + 6
        }
    }

    mutating func image(_ image: UIImage, height: CGFloat) {
        ensure(height + 8)
        let aspect = image.size.width / max(image.size.height, 1)
        let drawWidth = min(width, height * aspect)
        image.draw(in: CGRect(x: margin, y: y, width: drawWidth, height: height))
        y += height + 8
    }

    private func attributes(_ style: Style) -> [NSAttributedString.Key: Any] {
        let font: UIFont
        let color: UIColor
        switch style {
        case .title: font = .systemFont(ofSize: 22, weight: .bold); color = .black
        case .heading: font = .systemFont(ofSize: 14, weight: .semibold); color = .black
        case .body: font = .systemFont(ofSize: 10.5); color = .black
        case .caption: font = .systemFont(ofSize: 9); color = .darkGray
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 2
        return [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
    }
}
