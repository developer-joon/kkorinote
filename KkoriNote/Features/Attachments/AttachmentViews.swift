import CoreData
import KkoriDomain
import KkoriPersistence
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// 기록 상세의 첨부 섹션 (FR-ATT-01~09).
struct AttachmentSection: View {
    @ObservedObject var entry: CDEntry
    @Environment(AppEnvironment.self) private var env
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var takingPhoto = false
    @State private var scanning = false
    @State private var importingFile = false
    @State private var viewing: CDAttachment?
    @State private var errorMessage: String?

    var body: some View {
        let attachments = entry.liveAttachments
        Section("첨부") {
            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(attachments) { attachment in
                            Button { viewing = attachment } label: { AttachmentThumbnail(attachment: attachment) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            if env.canWrite(entry) {
                Menu {
                    Button("사진 보관함", systemImage: "photo.on.rectangle") { guarded { pickingPhotos = true } }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("사진 촬영", systemImage: "camera") { guarded { takingPhoto = true } }
                    }
                    if VNDocumentCameraViewController.isSupported {
                        Button("문서 스캔", systemImage: "doc.viewfinder") { guarded { scanning = true } }
                    }
                    Button("파일 (PDF)", systemImage: "doc") { guarded { importingFile = true } }
                } label: {
                    Label("첨부 추가", systemImage: "paperclip")
                }
            }
        }
        .photosPicker(isPresented: $pickingPhotos, selection: $photoItems, maxSelectionCount: 10, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { await addImage(data) }
                }
                photoItems = []
            }
        }
        .fullScreenCover(isPresented: $takingPhoto) {
            CameraPicker { data in Task { await addImage(data) } }.ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $scanning) {
            DocumentScanner { pdf in addDocument(pdf, contentType: .pdf, type: .labResult) }.ignoresSafeArea()
        }
        .fileImporter(isPresented: $importingFile, allowedContentTypes: [.pdf]) { result in
            guard let url = try? result.get() else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) { addDocument(data, contentType: .pdf, type: .other, title: url.deletingPathExtension().lastPathComponent) }
        }
        .sheet(item: $viewing) { AttachmentViewer(attachment: $0) }
        .alert("첨부하지 못했어요", isPresented: .constant(errorMessage != nil)) {
            Button("확인") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    /// 기기 저장공간을 먼저 확인한다 (FR-ATT-06).
    private func guarded(_ action: () -> Void) {
        guard Self.hasEnoughSpace() else {
            errorMessage = String(localized: "기기 저장공간이 부족해요. 공간을 확보한 뒤 다시 시도해 주세요.")
            return
        }
        action()
    }

    static func hasEnoughSpace() -> Bool {
        guard let free = try? URL.homeDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage else { return true }
        return free >= 500_000_000
    }

    /// 저장용(설정에 따라 원본 화질 또는 2048px)과 썸네일(300px). 읽을 수 없는 이미지면 nil.
    static func prepareImage(_ data: Data, keepOriginal: Bool) async -> (stored: Data, thumbnail: Data?)? {
        let stored = await Task.detached { keepOriginal ? ImageProcessing.downscaled(data, maxPixel: 8192, quality: 0.95) : ImageProcessing.downscaled(data, maxPixel: 2048) }.value
        let thumbnail = await Task.detached { ImageProcessing.downscaled(data, maxPixel: 300) }.value
        return stored.map { ($0, thumbnail) }
    }

    private func addImage(_ data: Data) async {
        guard let prepared = await Self.prepareImage(data, keepOriginal: env.settings.keepOriginalPhotos) else {
            errorMessage = String(localized: "이미지를 읽을 수 없어요.")
            return
        }
        do {
            try env.attachments.add(to: entry, data: prepared.stored, thumbnail: prepared.thumbnail, contentType: UTType.heic.identifier, documentType: .photo, title: nil)
        } catch {
            errorMessage = String(localized: "잠시 후 다시 시도해 주세요.")
        }
    }

    private func addDocument(_ data: Data, contentType: UTType, type: DocumentType, title: String? = nil) {
        let thumbnail = PDFDocument(data: data)?.page(at: 0)?.thumbnail(of: CGSize(width: 300, height: 300), for: .mediaBox).heicData()
        do {
            try env.attachments.add(to: entry, data: data, thumbnail: thumbnail, contentType: contentType.identifier, documentType: type, title: title)
        } catch {
            errorMessage = String(localized: "잠시 후 다시 시도해 주세요.")
        }
    }
}

struct AttachmentThumbnail: View {
    @ObservedObject var attachment: CDAttachment
    var size: CGFloat = 88

    var body: some View {
        Group {
            if let data = attachment.thumbnail ?? attachment.data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "doc.fill").font(.title).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(.tertiarySystemFill))
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: Radius.chip))
        .accessibilityLabel(attachment.title ?? attachment.documentType.title)
    }
}

/// 첨부 보기·공유·삭제. 공유 전 미리보기가 곧 이 화면이며, 사진은 저장 시 위치정보가 제거돼 있다 (FR-ATT-08).
struct AttachmentViewer: View {
    @ObservedObject var attachment: CDAttachment
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var shareURL: URL?
    @State private var editingInfo = false

    var body: some View {
        NavigationStack {
            content
                .sheet(isPresented: $editingInfo) { AttachmentInfoEditor(attachment: attachment) }
                .navigationTitle(attachment.title ?? attachment.documentType.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) {
                        if let shareURL {
                            ShareLink(item: shareURL)
                        }
                    }
                    if env.canWrite(attachment) {
                        ToolbarItem(placement: .bottomBar) {
                            Button("정보", systemImage: "info.circle") { editingInfo = true }
                        }
                        ToolbarItem(placement: .bottomBar) {
                            Button("삭제", role: .destructive) {
                                try? env.attachments.softDelete(attachment)
                                dismiss()
                            }
                        }
                    }
                }
                .onAppear { shareURL = TemporaryFiles.write(attachment) }
                .onDisappear { if let shareURL { try? FileManager.default.removeItem(at: shareURL) } }
        }
    }

    @ViewBuilder
    private var content: some View {
        if attachment.contentType == UTType.pdf.identifier, let data = attachment.data {
            PDFKitView(data: data)
        } else if let data = attachment.data, let image = UIImage(data: data) {
            ScrollView([.horizontal, .vertical]) {
                Image(uiImage: image).resizable().scaledToFit().containerRelativeFrame(.horizontal)
            }
        } else {
            ContentUnavailableView("아직 내려받는 중이에요", systemImage: "icloud.and.arrow.down",
                                   description: Text("iCloud에서 첨부를 가져오면 표시돼요."))
        }
    }
}

/// 공유용 임시 파일. 화면을 닫으면 지우고, 남은 파일은 앱 실행 시 24시간 기준으로 정리한다 (FR-RPT-08).
enum TemporaryFiles {
    static var directory: URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "Share", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func write(_ attachment: CDAttachment) -> URL? {
        guard let data = attachment.data else { return nil }
        let ext = UTType(attachment.contentType ?? "")?.preferredFilenameExtension ?? "dat"
        let name = (attachment.title ?? attachment.documentType.title).replacingOccurrences(of: "/", with: "-")
        return write(data, name: "\(name).\(ext)")
    }

    static func write(_ data: Data, name: String) -> URL? {
        let url = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let file = url.appending(path: name)
        do {
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            return file
        } catch {
            return nil
        }
    }

    static func purge(olderThan age: TimeInterval = 86_400) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey]) else { return }
        for item in items {
            let created = (try? item.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            if Date().timeIntervalSince(created) > age { try? fm.removeItem(at: item) }
        }
    }
}

struct PDFKitView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let data = image.heicData() { parent.onImage(data) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// VisionKit 문서 스캔 → 여러 페이지를 PDF 하나로.
struct DocumentScanner: UIViewControllerRepresentable {
    let onPDF: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScanner
        init(_ parent: DocumentScanner) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let document = PDFDocument()
            for index in 0..<scan.pageCount {
                if let page = PDFPage(image: scan.imageOfPage(at: index)) { document.insert(page, at: document.pageCount) }
            }
            if let data = document.dataRepresentation() { parent.onPDF(data) }
            parent.dismiss()
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.dismiss() }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { parent.dismiss() }
    }
}

extension DocumentType {
    var title: String {
        switch self {
        case .photo: String(localized: "사진")
        case .labResult: String(localized: "검사 결과")
        case .prescription: String(localized: "처방전")
        case .vaccineCertificate: String(localized: "접종 증명서")
        case .receipt: String(localized: "영수증")
        case .other: String(localized: "문서")
        }
    }
}

/// 문서 정보: 종류·날짜·제목 (FR-ATT-03).
struct AttachmentInfoEditor: View {
    @ObservedObject var attachment: CDAttachment
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var type: DocumentType = .photo
    @State private var title = ""
    @State private var hasDate = false
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Picker("종류", selection: $type) {
                    ForEach(DocumentType.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                TextField("제목 (선택)", text: $title)
                Toggle("문서 날짜", isOn: $hasDate.animation())
                if hasDate {
                    DatePicker("날짜", selection: $date, displayedComponents: .date)
                }
            }
            .navigationTitle("첨부 정보")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        attachment.documentType = type
                        attachment.title = title.nilIfBlank
                        attachment.documentDate = hasDate ? LocalDate(date, in: .current).isoString : nil
                        attachment.updatedAt = Date()
                        try? env.context.save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                type = attachment.documentType
                title = attachment.title ?? ""
                if let day = attachment.documentDate.flatMap(LocalDate.init(isoString:)) {
                    hasDate = true
                    date = day.startOfDay(in: .current)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
