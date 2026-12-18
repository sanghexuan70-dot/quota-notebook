import AppKit
@main struct Fixtures {
 static func main() throws {
 let cases=[
 ["Gemini", "5-hour limit     82% remaining","Resets in 2h 15m","Weekly limit    63% remaining","Resets in 3d 12h"],
 ["Gemini Pro", "5 小时额度     剩余 68%","2 小时 15 分钟后重置","每周额度       剩余 35%","3 天 8 小时后重置"],
 ["Claude & GPT", "5h limit      22% used     Resets in 1h 45m", "Weekly      64% used     Resets in 6d 3h"],
 ["Gemini","5h        15% left","Resets in 1h 20m","Weekly        78% left","Resets in 5d 1h","Other group","5h   25% left","Weekly   55% left"],
 ["5-hour limit    30% remaining","Weekly limit   35% remaining"]
 ]
 for (i,lines) in cases.enumerated() {
 let w=930,h=lines.count*74+40
 let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)!
 let dark=(i%2==0)
 (dark ? NSColor(white:0.12,alpha:1):.white).setFill();NSRect(x:0,y:0,width:w,height:h).fill()
 for (j,line) in lines.enumerated(){
 (line as NSString).draw(at:NSPoint(x:30,y:h-74*(j+1)),withAttributes:[.font:NSFont.systemFont(ofSize:34,weight:.medium),.foregroundColor:dark ? NSColor.white : NSColor.black])
 }
 NSGraphicsContext.restoreGraphicsState()
 try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/tests/fixture\(i).png"))
 }
 }
}
