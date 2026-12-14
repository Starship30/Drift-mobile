import SwiftUI
import UIKit

enum ImageCropStyle {
    case wallpaper
    case avatar

    var title: String {
        switch self {
        case .wallpaper: return "裁剪背景图"
        case .avatar: return "裁剪头像"
        }
    }
}

/// iOS Photos-style cropper: pinch to zoom + drag to pan (never accidentally tilts),
/// paired with a 90° rotate button and a precision straighten angle slider (-45° ... +45°).
struct WallpaperCropSheet: View {
    let sourceImage: UIImage
    let liquidGlassEnabled: Bool
    var style: ImageCropStyle = .wallpaper
    let onSave: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var quarterTurns: Int = 0 // multiples of 90°
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var previewFrameSize: CGSize = CGSize(width: 300, height: 435)
    private let haptic = UISelectionFeedbackGenerator()

    private var totalRotation: Angle {
        .degrees(Double(quarterTurns) * 90.0)
    }

    private var isModified: Bool {
        scale != 1.0 || quarterTurns != 0 || offset != .zero
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Interactive Dark Crop Canvas (Apple Photos style)
                GeometryReader { geo in
                    let maxW = max(140, geo.size.width - 40)
                    let maxH = max(140, geo.size.height - 32)
                    let cropW: CGFloat = style == .avatar
                        ? min(maxW, maxH, 300)
                        : min(maxW, maxH / 1.45)
                    let cropH: CGFloat = style == .avatar ? cropW : cropW * 1.45

                    ZStack {
                        Color.black

                        cropPreview(width: cropW, height: cropH)
                            .onAppear {
                                previewFrameSize = CGSize(width: cropW, height: cropH)
                            }
                            .onChange(of: geo.size) { _ in
                                previewFrameSize = CGSize(width: cropW, height: cropH)
                            }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Bottom iOS Photos-style Controls Bar (90° Rotate + Reset + Cancel/Done)
                VStack(spacing: 14) {
                    HStack(spacing: 24) {
                        Button {
                            haptic.selectionChanged()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                quarterTurns -= 1
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "rotate.left")
                                    .font(.system(size: 16, weight: .medium))
                                Text("左转 90°")
                                    .font(.system(size: 13, weight: .medium))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)

                        Button {
                            haptic.selectionChanged()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                quarterTurns += 1
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "rotate.right")
                                    .font(.system(size: 16, weight: .medium))
                                Text("右转 90°")
                                    .font(.system(size: 13, weight: .medium))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }

                    // Bottom Action Row: 取消 / 重置 / 完成
                    HStack {
                        Button("取消") {
                            dismiss()
                        }
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(minWidth: 56, alignment: .leading)

                        Spacer()

                        if isModified {
                            Button("重置") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                    scale = 1.0
                                    lastScale = 1.0
                                    quarterTurns = 0
                                    offset = .zero
                                    lastOffset = .zero
                                }
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.yellow)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.yellow.opacity(0.16)))
                        }

                        Spacer()

                        Button("完成") {
                            let cropped = renderCroppedImage()
                            onSave(cropped)
                            dismiss()
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.yellow)
                        .frame(minWidth: 56, alignment: .trailing)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 18)
                .background(Color(white: 0.09))
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle(style.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color(white: 0.09), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func cropPreview(width: CGFloat, height: CGFloat) -> some View {
        let baseImage = Image(uiImage: sourceImage)
            .resizable()
            .scaledToFill()
            .scaleEffect(scale)
            .rotationEffect(totalRotation)
            .offset(offset)
            .frame(width: width, height: height)
            .clipped()

        let gesture = SimultaneousGesture(
            MagnificationGesture()
                .onChanged { value in
                    scale = min(max(lastScale * value, 0.8), 5.0)
                }
                .onEnded { _ in
                    lastScale = scale
                },
            DragGesture()
                .onChanged { value in
                    offset = CGSize(
                        width: lastOffset.width + value.translation.width,
                        height: lastOffset.height + value.translation.height
                    )
                }
                .onEnded { _ in
                    lastOffset = offset
                }
        )

        if style == .avatar {
            baseImage
                .clipShape(Circle())
                .overlay(ruleOfThirdsGrid(width: width, height: height).clipShape(Circle()))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
                .contentShape(Circle())
                .gesture(gesture)
        } else {
            baseImage
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    ruleOfThirdsGrid(width: width, height: height)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5)
                )
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .gesture(gesture)
        }
    }

    private func ruleOfThirdsGrid(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            HStack {
                Spacer()
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 0.5)
                Spacer()
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 0.5)
                Spacer()
            }
            VStack {
                Spacer()
                Rectangle().fill(Color.white.opacity(0.25)).frame(height: 0.5)
                Spacer()
                Rectangle().fill(Color.white.opacity(0.25)).frame(height: 0.5)
                Spacer()
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    private func renderCroppedImage() -> UIImage {
        let outputSize: CGSize = style == .avatar
            ? CGSize(width: 512, height: 512)
            : CGSize(width: 900, height: 1305)
        let refW = max(1, previewFrameSize.width)
        let refH = max(1, previewFrameSize.height)
        let offsetScaleX = outputSize.width / refW
        let offsetScaleY = outputSize.height / refH

        let renderer = UIGraphicsImageRenderer(size: outputSize)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let imgSize = sourceImage.size
            let fillScale = max(
                outputSize.width / max(imgSize.width, 1),
                outputSize.height / max(imgSize.height, 1)
            )
            let drawW = imgSize.width * fillScale * scale
            let drawH = imgSize.height * fillScale * scale

            cg.translateBy(
                x: outputSize.width / 2.0 + offset.width * offsetScaleX,
                y: outputSize.height / 2.0 + offset.height * offsetScaleY
            )
            cg.rotate(by: CGFloat(totalRotation.radians))
            sourceImage.draw(in: CGRect(x: -drawW / 2.0, y: -drawH / 2.0, width: drawW, height: drawH))
        }
    }
}
