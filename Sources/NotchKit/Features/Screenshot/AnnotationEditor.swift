import AppKit
import SwiftUI

/// Quick markup for a capture: the pen is ready as soon as the window opens,
/// circle what matters, then Copier. Inspired by the iPhone instant markup and
/// the CleanShot annotate window, kept to the one tool asked for.
struct AnnotationEditor: View {
    @Bindable var model: AnnotationModel
    let onCopy: () -> Void
    let onSave: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Toolbar(model: model)
            AnnotationCanvas(model: model)
                .padding(.horizontal, 20)
            BottomBar(model: model, onCopy: onCopy, onSave: onSave)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .background {
            // Échap closes even when no control has the focus.
            Button("Fermer", action: onClose).keyboardShortcut(.cancelAction).hidden()
        }
    }
}

private struct Toolbar: View {
    @Bindable var model: AnnotationModel

    var body: some View {
        HStack(spacing: 18) {
            // The pen is the only tool: an indicator in the current colour, not a fake selector.
            Image(systemName: "pencil.tip")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(nsColor: model.color.nsColor))
                .accessibilityLabel("Stylo")
            HStack(spacing: 8) {
                ForEach(AnnotationColor.allCases) { color in
                    ColorDot(color: color, isSelected: model.color == color) { model.color = color }
                }
            }
            HStack(spacing: 4) {
                ForEach(AnnotationWidth.allCases) { width in
                    WidthButton(width: width, color: model.color, isSelected: model.width == width) { model.width = width }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 34)
        .padding(.bottom, 12)
    }
}

private struct ColorDot: View {
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(nsColor: color.nsColor))
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(.black.opacity(0.15), lineWidth: 1))
                .padding(3)
                .overlay(Circle().strokeBorder(isSelected ? Color.primary : .clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(color.name)
        .accessibilityLabel("Couleur \(color.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct WidthButton: View {
    let width: AnnotationWidth
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(Color(nsColor: color.nsColor))
                .frame(width: 18, height: width.rawValue)
                .frame(width: 30, height: 26)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Trait \(width.name.lowercased())")
        .accessibilityLabel("Trait \(width.name.lowercased())")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The capture fitted in the window, with live strokes on top.
private struct AnnotationCanvas: View {
    @Bindable var model: AnnotationModel
    private static let space = "annotation"

    var body: some View {
        GeometryReader { proxy in
            let rect = Self.fittedRect(for: model.image.size, in: proxy.size)
            ZStack(alignment: .topLeading) {
                Image(nsImage: model.image)
                    .resizable()
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                Canvas { context, _ in
                    for stroke in model.strokes + (model.current.map { [$0] } ?? []) {
                        context.stroke(
                            stroke.path(in: rect),
                            with: .color(Color(nsColor: stroke.color.nsColor)),
                            style: StrokeStyle(lineWidth: stroke.width * rect.width, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
                .allowsHitTesting(false)
                // Pen area: exactly the image, so the crosshair never promises drawing in the margins.
                Color.clear
                    .frame(width: rect.width, height: rect.height)
                    .contentShape(Rectangle())
                    .pointerStyle(.rectSelection)
                    .gesture(drawing(in: rect))
                    .offset(x: rect.minX, y: rect.minY)
            }
            .coordinateSpace(.named(Self.space))
        }
        .accessibilityLabel("Capture à annoter")
    }

    /// Locations are read in the canvas space; a stroke may run past the edge once started.
    private func drawing(in rect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { gesture in
                let point = CGPoint(x: (gesture.location.x - rect.minX) / rect.width,
                                    y: (gesture.location.y - rect.minY) / rect.height)
                model.draw(to: point, displayWidth: rect.width)
            }
            .onEnded { _ in model.endStroke() }
    }

    static func fittedRect(for imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (container.width - size.width) / 2, y: (container.height - size.height) / 2,
                      width: size.width, height: size.height)
    }
}

private struct BottomBar: View {
    @Bindable var model: AnnotationModel
    let onCopy: () -> Void
    let onSave: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.hasChanges)
                .help("Annuler le dernier trait (⌘Z)")
                .accessibilityLabel("Annuler le dernier trait")
            Button("Tout effacer") { model.clear() }
                .disabled(!model.hasChanges)
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
            }
            Spacer()
            Button("Enregistrer", action: onSave)
                .keyboardShortcut("s", modifiers: .command)
            Button(action: onCopy) {
                Label("Copier", systemImage: "doc.on.doc").padding(.horizontal, 6)
            }
            .keyboardShortcut("c", modifiers: .command)
            .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }
}
