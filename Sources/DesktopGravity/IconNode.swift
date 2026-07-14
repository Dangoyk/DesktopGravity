import SpriteKit
import AppKit
import CoreImage

final class IconNode: SKNode {
    private(set) var fileURL: URL
    private let sprite: SKSpriteNode
    private let label: SKLabelNode

    init(info: DesktopIconInfo) {
        self.fileURL = info.url

        // Fit within a 64pt box while preserving the source's real aspect ratio, instead
        // of forcing everything into a square (which stretched/squished portrait or
        // widescreen thumbnails like screen recordings out of shape).
        let maxDimension: CGFloat = 64
        let sourceSize = info.icon.size
        let aspect = (sourceSize.width > 0 && sourceSize.height > 0) ? sourceSize.width / sourceSize.height : 1
        let spriteSize: CGSize = aspect >= 1
            ? CGSize(width: maxDimension, height: maxDimension / aspect)
            : CGSize(width: maxDimension * aspect, height: maxDimension)

        let pixelScale: CGFloat = 2
        let cgImage = Self.rasterize(info.icon, pixelSize: CGSize(width: spriteSize.width * pixelScale, height: spriteSize.height * pixelScale))
        sprite = SKSpriteNode(texture: SKTexture(cgImage: cgImage), size: spriteSize)

        label = SKLabelNode(text: Self.truncate(info.name))
        label.fontSize = 9
        label.fontName = "Helvetica"
        label.fontColor = .white
        label.position = CGPoint(x: 0, y: -spriteSize.height / 2 - 10)
        label.verticalAlignmentMode = .top
        label.horizontalAlignmentMode = .center

        super.init()

        // Shadow is traced from the icon's own alpha channel (blurred silhouette) so a
        // rectangular screenshot casts a rectangular shadow while a rounded app icon like
        // CurseForge casts a rounded one -- instead of one fixed shape for every icon.
        if let shadowTexture = Self.shadowTexture(from: cgImage) {
            let shadow = SKSpriteNode(texture: shadowTexture, size: CGSize(width: spriteSize.width + 12, height: spriteSize.height + 12))
            shadow.position = CGPoint(x: 1.5, y: -2.5)
            shadow.zPosition = -1
            addChild(shadow)
        }

        position = info.position
        addChild(sprite)
        addChild(label)

        let bodySize = CGSize(width: max(spriteSize.width, 32), height: spriteSize.height + 20)
        let body = SKPhysicsBody(rectangleOf: bodySize, center: CGPoint(x: 0, y: -10))
        body.restitution = 0.25
        body.friction = 0.6
        body.angularDamping = 0.8
        body.linearDamping = 0.15
        body.allowsRotation = true
        body.mass = 1
        physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateName(_ name: String, newURL: URL) {
        fileURL = newURL
        label.text = Self.truncate(name)
    }

    /// Long filenames render far wider than the icon's physics body, so neighboring
    /// labels visually overlap once icons pile up even though the bodies themselves
    /// don't collide. Truncating keeps labels roughly within the icon's own width.
    private static func truncate(_ name: String, maxLength: Int = 16) -> String {
        guard name.count > maxLength else { return name }
        return name.prefix(maxLength) + "…"
    }

    /// NSWorkspace/QuickLook icons are multi-representation images that SKTexture(image:)
    /// often fails to rasterize into a real bitmap, producing a blank/missing texture.
    /// Drawing into an explicit NSBitmapImageRep guarantees a real CGImage backing. The
    /// destination canvas matches the source's own aspect ratio (computed by the caller),
    /// so non-square thumbnails (portrait recordings, widescreen video frames) get scaled
    /// uniformly instead of stretched to fill a forced square.
    private static func rasterize(_ icon: NSImage, pixelSize: CGSize) -> CGImage {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(pixelSize.width.rounded(.up)),
            pixelsHigh: Int(pixelSize.height.rounded(.up)),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let cgContextImage = {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            icon.draw(in: NSRect(origin: .zero, size: pixelSize), from: .zero, operation: .copy, fraction: 1.0)
            NSGraphicsContext.restoreGraphicsState()
            return rep.cgImage
        }() else {
            // Fall back to whatever CGImage the source NSImage can produce directly.
            var rect = NSRect(origin: .zero, size: pixelSize)
            return icon.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
        }
        return cgContextImage
    }

    /// Builds a soft, dark, blurred silhouette from the icon's own alpha channel so the
    /// shadow matches the icon's real shape instead of a one-size-fits-all rounded rect.
    private static func shadowTexture(from cgImage: CGImage) -> SKTexture? {
        let ciImage = CIImage(cgImage: cgImage)

        guard let colorMatrix = CIFilter(name: "CIColorMatrix") else { return nil }
        colorMatrix.setValue(ciImage, forKey: kCIInputImageKey)
        colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputRVector")
        colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputGVector")
        colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBVector")
        colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0.5), forKey: "inputAVector")
        colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
        guard let silhouette = colorMatrix.outputImage else { return nil }

        guard let blur = CIFilter(name: "CIGaussianBlur") else { return nil }
        blur.setValue(silhouette, forKey: kCIInputImageKey)
        blur.setValue(3.0, forKey: kCIInputRadiusKey)
        guard let blurred = blur.outputImage else { return nil }

        let padding: CGFloat = 12
        let extent = CGRect(
            x: -padding,
            y: -padding,
            width: CGFloat(cgImage.width) + padding * 2,
            height: CGFloat(cgImage.height) + padding * 2
        )
        let context = CIContext()
        guard let outputCG = context.createCGImage(blurred, from: extent) else { return nil }
        return SKTexture(cgImage: outputCG)
    }
}
