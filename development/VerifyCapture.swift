import AVFoundation
import Foundation

// Offline macOS CI only. Verify the actual video track, not just the file size.
let movie = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
guard let track = movie.tracks(withMediaType: .video).first else {
    throw CocoaError(.fileReadCorruptFile)
}
let reader = try AVAssetReader(asset: movie)
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
])
output.alwaysCopiesSampleData = false
guard reader.canAdd(output) else { throw CocoaError(.fileReadCorruptFile) }
reader.add(output)
guard reader.startReading() else { throw CocoaError(.fileReadCorruptFile) }
var samples = 0
var minTime = Double.infinity
var maxTime = -Double.infinity
while let sample = output.copyNextSampleBuffer() {
    let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
    guard time.isFinite, CMSampleBufferGetImageBuffer(sample) != nil else {
        throw CocoaError(.fileReadCorruptFile)
    }
    minTime = min(minTime,time)
    maxTime = max(maxTime,time)
    samples += 1
}
guard reader.status == .completed, samples > 1, maxTime - minTime >= 5 else {
    throw CocoaError(.fileReadCorruptFile)
}
print("Decoded",samples,"simulator frames spanning",maxTime - minTime,"seconds. Motion quality needs visual review.")
