import SwiftUI
import FarmaciaKit

// MARK: - Full-Screen Product Image Viewer
// Pinch or double-tap to zoom, drag to pan (the system's scroll view, as in Fotos). Swipe down to close.

struct ProductImageViewer: View {
    let imageUrl: String
    let productName: String
    /// Set for people who may change the photo. The viewer closes itself; start the camera or library once it has.
    var onChangePhoto: ((PhotoSource) -> Void)?
    @Environment(\.dismiss) private var dismiss

    @State private var image: UIImage?
    @State private var hasFailed = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image {
                    ZoomableImage(image: image, label: productName) { dismiss() }
                        .ignoresSafeArea()
                } else if hasFailed {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.largeTitle)
                        Text("Error al cargar imagen")
                    }
                    .foregroundStyle(.gray)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .task(id: imageUrl) { await load() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(productName)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar", systemImage: "xmark") { dismiss() }
                        .tint(.white)
                }
                if let onChangePhoto {
                    ToolbarItem(placement: .bottomBar) {
                        Menu {
                            PhotoSourceButtons {
                                onChangePhoto($0)
                                dismiss()
                            }
                        } label: {
                            // Not a Label: the bar would drop its words.
                            HStack(spacing: DS.Space.s3) {
                                Image(systemName: "camera")
                                Text("Cambiar foto")
                            }
                            .padding(.horizontal, DS.Space.s3)
                        }
                        .tint(.white)
                    }
                }
            }
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            // Light status bar and bar items over the black bar.
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        // Dark for this screen only. `.preferredColorScheme(.dark)` asks the
        // whole window to switch, so the screen underneath flashed dark while
        // the cover slid up.
        .environment(\.colorScheme, .dark)
    }

    /// Decoded once, off the main thread, and no larger than the zoom can show.
    private func load() async {
        guard let url = URL(string: imageUrl), let (data, _) = try? await URLSession.shared.data(from: url) else {
            hasFailed = !Task.isCancelled
            return
        }
        image = await Task.detached { ProductImageLoader.downsample(data: data, to: CGSize(width: 2400, height: 2400)) }.value
        hasFailed = image == nil
    }
}

/// "Tomar Foto" and "Elegir de la Biblioteca", for a Menu.
struct PhotoSourceButtons: View {
    let pick: (PhotoSource) -> Void

    var body: some View {
        if CameraPicker.isAvailable {
            Button("Tomar Foto", systemImage: "camera") { pick(.camera) }
        }
        Button("Elegir de la Biblioteca", systemImage: "photo.on.rectangle") { pick(.library) }
    }
}

// MARK: - Zoom

private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let label: String
    let onSwipeDown: () -> Void

    func makeUIView(context: Context) -> ZoomView { ZoomView(image: image, label: label) }
    func updateUIView(_ view: ZoomView, context: Context) { view.onSwipeDown = onSwipeDown }
}

private final class ZoomView: UIScrollView, UIScrollViewDelegate {
    var onSwipeDown: () -> Void = {}
    private let photo: UIImageView
    private let swipe = UIPanGestureRecognizer()
    private var fittedSize = CGSize.zero

    init(image: UIImage, label: String) {
        photo = UIImageView(image: image)
        super.init(frame: .zero)
        delegate = self
        maximumZoomScale = 5
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        photo.isAccessibilityElement = true
        photo.accessibilityLabel = label
        addSubview(photo)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        swipe.maximumNumberOfTouches = 1 // two fingers are a pinch
        swipe.addTarget(self, action: #selector(dragToClose))
        addGestureRecognizer(swipe)
        panGestureRecognizer.require(toFail: swipe)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != fittedSize, let size = photo.image?.size, size.width > 0, size.height > 0 else { return }
        fittedSize = bounds.size
        zoomScale = 1
        let fit = min(bounds.width / size.width, bounds.height / size.height)
        photo.frame = CGRect(x: 0, y: 0, width: size.width * fit, height: size.height * fit)
        contentSize = photo.frame.size
        center()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { photo }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { center() }

    /// A side smaller than the screen stays in the middle.
    private func center() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }

    @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
        if zoomScale > 1 { return setZoomScale(1, animated: true) }
        let point = tap.location(in: photo)
        let size = CGSize(width: bounds.width / 3, height: bounds.height / 3)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
             animated: true)
    }

    /// Closing by swipe is only for the whole photo and a downward drag; otherwise the drag pans.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === swipe else { return super.gestureRecognizerShouldBegin(recognizer) }
        let speed = swipe.velocity(in: self)
        return zoomScale <= 1 && speed.y > abs(speed.x)
    }

    @objc private func dragToClose(_ pan: UIPanGestureRecognizer) {
        let down = max(0, pan.translation(in: superview).y)
        switch pan.state {
        case .changed:
            transform = CGAffineTransform(translationX: 0, y: down)
        case .ended where down > 150 || pan.velocity(in: superview).y > 1000:
            onSwipeDown()
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.25) { self.transform = .identity }
        default: break
        }
    }
}
