import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

struct EntryRow: View {
    @ObservedObject var entry: CDEntry
    var showsPet: Bool
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            Image(systemName: entry.kind?.symbolName ?? "note.text")
                .font(.body)
                .foregroundStyle(entry.kind?.tint ?? .accentColor)
                .frame(width: 32, height: 32)
                .background(entry.kind?.tintBackground ?? Color.accentColor.opacity(0.12), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.kind?.title ?? "").font(.subheadline.weight(.semibold))
                    if showsPet, let name = entry.pet?.name {
                        Text(name).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(entry.occurredAt ?? Date(), format: .dateTime.hour().minute())
                        .font(.caption).foregroundStyle(.secondary)
                }
                let summary = entry.decodedPayload?.summary(weightUnit: env.settings.weightUnit) ?? ""
                if !summary.isEmpty {
                    Text(summary).font(.body)
                }
                if let note = entry.note {
                    Text(note).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: Spacing.s) {
                    if let author = entry.authorName {
                        Label(author, systemImage: "person.crop.circle").labelStyle(.titleAndIcon)
                    }
                    if !entry.liveAttachments.isEmpty {
                        Label("\(entry.liveAttachments.count)", systemImage: "paperclip")
                    }
                    if entry.revision > 0 {
                        Text("수정됨")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}
