import SwiftUI

/// Dropped files in a row; actions apply to the selected file.
struct ShelfPage: View {
    @Environment(ShelfStore.self) private var shelf
    @Environment(NotchState.self) private var state

    var body: some View {
        if shelf.items.isEmpty {
            DropZone(isTargeted: state.isDropTargeted || state.isReceivingDrag)
        } else {
            HStack(spacing: 14) {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(shelf.items) { item in
                            ShelfTile(item: item, isSelected: shelf.selectedItem?.id == item.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.never)
                .overlay {
                    if state.isDropTargeted {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                }
                if let item = shelf.selectedItem {
                    ShelfActions(item: item)
                        .frame(width: 168)
                }
            }
        }
    }
}

private struct DropZone: View {
    let isTargeted: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(.white.opacity(isTargeted ? 0.8 : 0.28), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(isTargeted ? 0.08 : 0))
            )
            .overlay {
                Label("Déposez des fichiers ici", systemImage: "tray.and.arrow.down")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isTargeted ? .primary : .secondary)
                    .scaleEffect(isTargeted ? 1.03 : 1)
            }
            .animation(.easeOut(duration: 0.15), value: isTargeted)
    }
}

private struct ShelfTile: View {
    let item: ShelfItem
    let isSelected: Bool
    @Environment(ShelfStore.self) private var shelf

    var body: some View {
        let exists = shelf.exists(item)
        VStack(spacing: 5) {
            Group {
                if let thumbnail = shelf.thumbnails[item.id] {
                    Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable()
                }
            }
            .frame(width: 48, height: 48)
            .opacity(exists ? 1 : 0.35)
            Text(exists ? item.name : "Introuvable")
                .font(.system(size: 11))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 70)
        }
        .padding(.top, 8)
        .frame(width: 78, height: 84, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(isSelected ? 0.12 : 0))
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTapGesture(count: 2) { shelf.open(item) }
        .simultaneousGesture(TapGesture().onEnded { shelf.selection = item.id })
        .onDrag { NSItemProvider(object: item.url as NSURL) }
        .contextMenu {
            Button("Ouvrir") { shelf.open(item) }
            Button("Aperçu") { shelf.preview(item) }
            Button("Copier") { shelf.copy(item) }
            Button("AirDrop") { shelf.airDrop(item) }
            Divider()
            Button("Retirer") { shelf.remove(item) }
        }
        .help(item.url.path)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ShelfActions: View {
    let item: ShelfItem
    @Environment(ShelfStore.self) private var shelf

    var body: some View {
        let exists = shelf.exists(item)
        VStack(alignment: .leading, spacing: 10) {
            Text(item.name)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(2)
                .truncationMode(.middle)
            HStack(spacing: 0) {
                Group {
                    IconButton(symbol: "arrow.up.forward.app", label: "Ouvrir") { shelf.open(item) }
                    IconButton(symbol: "eye", label: "Aperçu") { shelf.preview(item) }
                    IconButton(symbol: "doc.on.doc", label: "Copier") { shelf.copy(item) }
                    IconButton(symbol: AirDropSymbol.name, label: "AirDrop") { shelf.airDrop(item) }
                        .disabled(!shelf.canAirDrop(item))
                }
                .disabled(!exists)
                IconButton(symbol: "xmark", label: "Retirer") { shelf.remove(item) }
            }
            .padding(.horizontal, -6)
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }
}
