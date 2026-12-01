import Foundation
import AVFoundation
import UIKit

/// 把一张卡片图编码成 3 秒循环视频（6 帧 @2fps，H.264）。
/// 为什么绕这一圈：AVSampleBufferDisplayLayer 的自定义播放源在 iOS 16 上入队成功
/// （status=1、err=nil）但画中画始终不上屏；AVPlayer 视频源是系统一等公民，
/// 画中画走的是成熟的播放器管线，稳定性高得多。
enum YushangPiPVideoWriter {

    static let yushangSize = CGSize(width: 640, height: 360)
    private static let yushangQueue = DispatchQueue(label: "yushang.pip.video")

    static func yushangWrite(image: UIImage, to url: URL, completion: @escaping (Bool) -> Void) {
        yushangQueue.async {
            let ok = yushangWriteSync(image: image, to: url)
            DispatchQueue.main.async { completion(ok) }
        }
    }

    private static func yushangWriteSync(image: UIImage, to url: URL) -> Bool {
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }

        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(yushangSize.width),
            AVVideoHeightKey: Int(yushangSize.height)
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(yushangSize.width),
            kCVPixelBufferHeightKey as String: Int(yushangSize.height),
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
                                                           sourcePixelBufferAttributes: attrs)
        guard writer.canAdd(input) else { return false }
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool, let cg = image.cgImage else {
            writer.cancelWriting()
            return false
        }

        var index = 0
        let total = 6
        let sema = DispatchSemaphore(value: 0)
        input.requestMediaDataWhenReady(on: yushangQueue) {
            while input.isReadyForMoreMediaData {
                if index >= total {
                    input.markAsFinished()
                    writer.finishWriting { sema.signal() }
                    return
                }
                guard let buffer = yushangBuffer(pool: pool, cgImage: cg) else {
                    writer.cancelWriting()
                    sema.signal()
                    return
                }
                let pts = CMTime(value: Int64(index) * 500, timescale: 1000)
                adaptor.append(buffer, withPresentationTime: pts)
                index += 1
            }
        }
        let wait = sema.wait(timeout: .now() + 10)
        return wait == .success && writer.status == .completed
    }

    private static func yushangBuffer(pool: CVPixelBufferPool, cgImage: CGImage) -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb) == kCVReturnSuccess,
              let buffer = pb else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                                  width: Int(yushangSize.width),
                                  height: Int(yushangSize.height),
                                  bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            return nil
        }
        ctx.translateBy(x: 0, y: yushangSize.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(cgImage, in: CGRect(origin: .zero, size: yushangSize))
        return buffer
    }
}
