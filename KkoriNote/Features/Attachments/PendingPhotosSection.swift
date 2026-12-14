import PhotosUI
import SwiftUI

/// 아직 저장 전인 기록에 붙일 사진. 기록이 저장된 뒤에야 첨부로 저장된다.
struct PendingPhoto: Identifiable {
    let id = UUID()
    let stored: Data
    let thumbnail: Data?
}

/// 새 기록 작성 화면의 "사진" 섹션. 고른 사진은 메모리에만 두고, 취소하면 버린다.
struct PendingPhotosSection: View {
    @Binding var photos: [PendingPhoto]
    /// 아직 처리 중인 사진 수. 0보다 크면 작성 화면이 저장을 막는다(처리 중 사진이 조용히 빠지지 않게).
    @Binding var loadingCount: Int
    let keepOriginal: Bool
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var takingPhoto = false
    @State private var errorMessage: String?

    static let maxCount = 10

    var body: some View {
        Section("사진") {
            if !photos.isEmpty || loadingCount > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(photos) { photo in
                            thumbnail(photo)
                        }
                        ForEach(0..<loadingCount, id: \.self) { _ in
                            ProgressView()
                                .frame(width: 72, height: 72)
                                .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: Radius.chip))
                        }
                    }
                }
            }
            if photos.count + loadingCount < Self.maxCount {
                Menu {
                    Button("사진 보관함", systemImage: "photo.on.rectangle") { guarded { pickingPhotos = true } }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("사진 촬영", systemImage: "camera") { guarded { takingPhoto = true } }
                    }
                } label: {
                    Label("사진 추가", systemImage: "photo.badge.plus")
                }
            }
        }
        .photosPicker(isPresented: $pickingPhotos, selection: $pickerItems, maxSelectionCount: max(1, Self.maxCount - photos.count - loadingCount), matching: .images)
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            loadingCount += items.count
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { await add(data) }
                    loadingCount -= 1
                }
                pickerItems = []
            }
        }
        .fullScreenCover(isPresented: $takingPhoto) {
            CameraPicker { data in
                loadingCount += 1
                Task {
                    await add(data)
                    loadingCount -= 1
                }
            }.ignoresSafeArea()
        }
        .alert("첨부하지 못했어요", isPresented: .constant(errorMessage != nil)) {
            Button("확인") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func thumbnail(_ photo: PendingPhoto) -> some View {
        Group {
            if let data = photo.thumbnail ?? Optional(photo.stored), let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color(.tertiarySystemFill)
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(.rect(cornerRadius: Radius.chip))
        .overlay(alignment: .topTrailing) {
            Button {
                photos.removeAll { $0.id == photo.id }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.6))
                    .font(.title3)
                    .frame(width: minimumTapTarget, height: minimumTapTarget, alignment: .topTrailing)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("사진 빼기")
        }
    }

    private func guarded(_ action: () -> Void) {
        guard AttachmentSection.hasEnoughSpace() else {
            errorMessage = String(localized: "기기 저장공간이 부족해요. 공간을 확보한 뒤 다시 시도해 주세요.")
            return
        }
        action()
    }

    private func add(_ data: Data) async {
        guard photos.count < Self.maxCount else { return }
        guard let prepared = await AttachmentSection.prepareImage(data, keepOriginal: keepOriginal) else {
            errorMessage = String(localized: "이미지를 읽을 수 없어요.")
            return
        }
        photos.append(PendingPhoto(stored: prepared.stored, thumbnail: prepared.thumbnail))
    }
}
