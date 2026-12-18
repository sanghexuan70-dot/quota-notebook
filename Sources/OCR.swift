import AppKit
import Vision
import ImageIO

struct WordBox: Sendable {
    let text: String
    let rect: CGRect
    let confidence: Float
}

enum Screenshot {
    @MainActor static func readImage() throws -> Data {try image(from:.general)}

    static func words(_ data: Data) throws -> [WordBox] {
        guard data.count <= 90_000_000,
              let source=CGImageSourceCreateWithData(data as CFData,nil),
              let info=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=info[kCGImagePropertyPixelWidth] as? Int,
              let h=info[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0, w <= 10000, h <= 10000, w*h <= 32_000_000,
              let image=CGImageSourceCreateImageAtIndex(source,0,nil) else {
            throw Issue.input("图片过大或无法读取。请只截取一组额度。")
        }
        let orientation=CGImagePropertyOrientation(rawValue:info[kCGImagePropertyOrientation] as? UInt32 ?? 1) ?? .up
        let request=VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans","en-US"]
        request.usesLanguageCorrection=false
        do { try VNImageRequestHandler(cgImage:image,orientation:orientation,options:[:]).perform([request]) }
        catch { throw Issue.input("系统文字识别未完成，请重新截图。") }
        let words=(request.results ?? []).compactMap{ box -> WordBox? in
            guard let first=box.topCandidates(1).first else {return nil}
            let r=box.boundingBox
            return WordBox(text:first.string,rect:CGRect(x:r.minX,y:1-r.maxY,width:r.width,height:r.height),confidence:first.confidence)
        }
        guard !words.isEmpty else {throw Issue.input("没有识别到文字，请截取清晰的额度区域。")}
        return words
    }
    static func lines(_ words:[WordBox]) -> [[WordBox]] {
        var result=[[WordBox]]()
        for item in words.sorted(by:{$0.rect.midY < $1.rect.midY}) {
            if let last=result.last?.first, abs(last.rect.midY-item.rect.midY)<0.57*max(last.rect.height,item.rect.height) {
                result[result.count-1].append(item)
            } else {result.append([item])}
        }
        return result.map{$0.sorted(by:{$0.rect.minX < $1.rect.minX})}
    }
}
